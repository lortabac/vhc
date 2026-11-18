-- | GHC's type constructors to the type declarations and axioms of
-- the mirror (spec 6.1, Type declarations).
module VHC.Export.Decl
  ( convertTyCons
  ) where

import Control.Monad (foldM_, unless, when)
import Data.List (findIndex, zipWith5)
import Data.Maybe (catMaybes, isJust)
import Data.Set (Set)
import qualified Data.Set as Set

import GHC.Core.Class (Class, classATs, classSCTheta)
import GHC.Core.Coercion.Axiom
  ( CoAxBranch (..)
  , CoAxiom
  , coAxiomBranches
  , coAxiomName
  , coAxiomRole
  , coAxiomTyCon
  , fromBranches
  )
import GHC.Core.DataCon
  ( DataCon
  , HsImplBang (..)
  , HsSrcBang (..)
  , classDataCon
  , dataConExTyCoVars
  , dataConFieldLabels
  , dataConImplBangs
  , dataConName
  , dataConOrigArgTys
  , dataConOrigResTy
  , dataConRepArgTys
  , dataConRepStrictness
  , dataConSrcBangs
  , dataConTag
  , dataConTheta
  , dataConUnivTyVars
  , dataConWorkId
  , dataConWrapId_maybe
  , isMarkedStrict
  )
import GHC.Core.TyCo.Compare (eqTypes)
import GHC.Core.TyCo.Rep (Scaled (..), mkTyVarTys)
import GHC.Core.TyCo.Subst
  ( extendTvSubstList
  , mkEmptySubst
  , substScaledTy
  , substTy
  , substVarBndrs
  )
import GHC.Core.TyCon
  ( AlgTyConRhs (..)
  , FamTyConFlav (..)
  , TyCon
  , TyConBndrVis (..)
  , algTyConRhs
  , famTyConFlav_maybe
  , isAlgTyCon
  , isClassTyCon
  , isFamInstTyCon
  , isPrimTyCon
  , isTypeSynonymTyCon
  , isUnaryClassTyCon
  , isUnboxedSumTyCon
  , isUnboxedTupleTyCon
  , newTyConCo
  , tyConBinders
  , tyConClass_maybe
  , tyConName
  , tyConResKind
  )
import GHC.Core.Type (unrestricted)
import GHC.Data.FastString (unpackFS)
import GHC.Types.FieldLabel (flLabel)
import GHC.Types.Name (nameOccName)
import GHC.Types.Var (Var, VarBndr (..), binderVars, varName)
import GHC.Types.Var.Env (mkInScopeSet)
import GHC.Types.Var.Set (mkVarSet)
import Language.Haskell.Syntax.Basic
  ( FieldLabelString (..)
  , SrcStrictness (..)
  , SrcUnpackedness (..)
  )

import VHC.Export.Conv (Conv, Env, convError, liftEither, runConv, topEnv)
import qualified VHC.Export.Core as Core
import VHC.Export.Names (emptyTopNames, externalName, occString)
import VHC.Export.Rep (repOfType)
import VHC.Export.Sexp (decimal)
import VHC.Export.Type
  ( convertMult
  , convertRole
  , convertTyCoBndr
  , convertType
  , convertVis
  )

{- Note [Universal binders]

The spec says a constructor's universals are its declaration's TCB
binders. In GHC they are not always the same Vars: for GA :: b -> G b
GHC keeps the constructor's own b as the universal (mkGADTVars,
GHC/Tc/TyCl.hs), and G's binder is a. GHC's interface code renames
them by position (ifaceConDecl, GHC/Iface/Decl.hs). We do the same with
a GHC Subst: universal i becomes TCB binder i. The Subst is applied to
the theta, the field and result types, the worker's arguments and the
kinds of the ex binders (substVarBndrs). An ex binder keeps its occ,
even one that is also a TCB binder's: its serial tells the two apart.
Binding the universals to the TCB keys in the Env would not do: a
reference prints the occ of its own Var, so b would print against a
binder named a.
-}

{- Note [Class fields]

GHC builds a class's dictionary constructor with the superclasses as
its theta and the methods as its fields (buildClass,
GHC/Tc/TyCl/Build.hs). Its bangs, though, cover both: one lazy bang
per superclass and per method. The spec wants the superclasses as the
first NSC fields and no theta: a unary class with one superclass has
one field. So for a class the theta moves to the front of the fields,
unrestricted (as the worker takes them), and the bangs then line up.
The REPARGs are GHC's as they are: the superclasses, then the methods.
-}

-- | The declarations, in mg_tcs order, and then their axioms, in the
-- same order (spec 6.1, Files). Synonyms and data-instance tycons give
-- nothing. Two constructors with one e name are an error.
convertTyCons :: [TyCon] -> Either String ([Core.Decl], [Core.Decl])
convertTyCons tcs = do
  rs <- traverse convertTyCon tcs
  let decls = catMaybes (map fst rs)
  foldM_ distinctCon Set.empty (concatMap conNames decls)
  pure (decls, concatMap snd rs)

-- | The e names of a declaration's constructors.
conNames :: Core.Decl -> [Core.Name]
conNames d = case d of
  Core.Data _ _ _ cons -> map name cons
  Core.Newtype _ _ _ con _ -> [name con]
  Core.Class _ _ _ _ con _ -> [name con]
  _ -> []
  where
    name (Core.Con n _ _ _ _ _ _ _ _) = n

-- | An e name as (unit, module, occ).
type Key3 = (String, String, String)

-- | Adds a constructor's name to the set. A type data constructor is
-- in the type namespace, so it can have the name of a data
-- constructor of the module: both would print as one e name.
distinctCon :: Set Key3 -> Core.Name -> Either String (Set Key3)
distinctCon seen (Core.E u m occ)
  | Set.member (u, m, occ) seen = Left ("two constructors named " ++ occ)
  | otherwise = Right (Set.insert (u, m, occ) seen)
distinctCon _ (Core.L occ _) =
  Left ("internal: a constructor with a local name: " ++ occ)

-- | One tycon: its declaration, if it has one, and its axioms.
convertTyCon :: TyCon -> Either String (Maybe Core.Decl, [Core.Decl])
convertTyCon tc
  | isTypeSynonymTyCon tc = pure (Nothing, [])
  -- Printed from mg_fam_insts, which VHC.Export.Module refuses for
  -- now.
  | isFamInstTyCon tc = pure (Nothing, [])
  | isUnboxedTupleTyCon tc || isUnboxedSumTyCon tc || isPrimTyCon tc =
      decl (prim <$> header)
  | Just cls <- tyConClass_maybe tc = decl (convertClass env tc cls)
  | Just flav <- famTyConFlav_maybe tc = case flav of
      DataFamilyTyCon _ -> decl (family <$> header)
      OpenSynFamilyTyCon -> decl (family <$> header)
      ClosedSynFamilyTyCon (Just ax) -> do
        d <- decl (family <$> header)
        a <- convertAxiom ax
        pure (fst d, [a])
      ClosedSynFamilyTyCon Nothing -> failTc "a closed family with no equations"
      AbstractClosedSynFamilyTyCon -> failTc "an abstract closed family"
      BuiltInSynFamTyCon _ -> failTc "a built-in type family"
  | isAlgTyCon tc = case algTyConRhs tc of
      DataTyCon {data_cons = cons, is_type_data = typeData} -> do
        when typeData $
          case filter (isJust . dataConWrapId_maybe) cons of
            (dc : _) ->
              Left (occ ++ ": internal: a type data constructor with a wrapper: "
                      ++ conOcc dc)
            [] -> pure ()
        decl (convertData env tc cons)
      TupleTyCon {data_con = dc} -> decl (convertData env tc [dc])
      NewTyCon {data_con = dc} -> do
        let ax = newTyConCo tc
        axName <- inTc (externalName (coAxiomName ax))
        d <- decl $ do
          (env', n, tcbs, k) <- header
          con <- convertCon env' tc dc
          pure (Core.Newtype n tcbs k con axName)
        a <- convertAxiom ax
        pure (fst d, [a])
      SumTyCon {} -> internal "an unboxed sum that is not an unboxed sum tycon"
      UnaryClassTyCon {} -> internal "a unary class tycon with no class"
      AbstractTyCon -> failTc "an abstract type constructor"
  | otherwise = failTc "a type constructor of an unsupported form"
  where
    occ = occString (nameOccName (tyConName tc))
    env = topEnv emptyTopNames occ
    header = declHeader env tc
    prim (_, n, tcbs, k) = Core.Prim n tcbs k
    family (_, n, tcbs, k) = Core.Family n tcbs k
    decl c = do
      (d, _) <- runConv c
      pure (Just d, [])
    inTc = either (\m -> Left (occ ++ ": " ++ m)) Right
    failTc what = Left (occ ++ ": " ++ what ++ " is not exported yet")
    internal what = Left (occ ++ ": internal: " ++ what)

-- | NAME, TCBs and KIND of a declaration, and the env with the TCB
-- binders in scope.
declHeader :: Env -> TyCon -> Conv (Env, Core.Name, [Core.Tcb], Core.Type)
declHeader env tc = do
  n <- liftEither env (externalName (tyConName tc))
  (env', tcbs) <- tcbsOf env (tyConBinders tc)
  k <- convertType env' (tyConResKind tc)
  pure (env', n, tcbs, k)
  where
    tcbsOf e [] = pure (e, [])
    tcbsOf e (Bndr v vis : rest) = do
      (e1, b) <- convertTyCoBndr e v
      (e2, bs) <- tcbsOf e1 rest
      pure (e2, Core.Tcb b (tcVis vis) : bs)
    tcVis AnonTCB = Core.TcAnon
    tcVis (NamedTCB f) = Core.TcNamed (convertVis f)

-- | A data type or a boxed tuple: its constructors in tag order.
convertData :: Env -> TyCon -> [DataCon] -> Conv Core.Decl
convertData env tc cons = do
  (env', n, tcbs, k) <- declHeader env tc
  Core.Data n tcbs k <$> traverse (convertCon env' tc) cons

-- | A class: the dictionary type. Associated types are not exported
-- yet.
convertClass :: Env -> TyCon -> Class -> Conv Core.Decl
convertClass env tc cls
  | not (null (classATs cls)) =
      convError env "a class with associated types is not exported yet"
  | otherwise = do
      (env', n, tcbs, k) <- declHeader env tc
      con <- convertCon env' tc (classDataCon cls)
      pure (Core.Class n tcbs k (length (classSCTheta cls)) con (isUnaryClassTyCon tc))

-- | A constructor, in the env of its declaration's TCB binders
-- (Note [Universal binders]). A class's superclasses are fields
-- (Note [Class fields]).
convertCon :: Env -> TyCon -> DataCon -> Conv Core.Con
convertCon env tc dc = do
  unless (length univs == length tcvs) $
    failCon "internal: universals and TCB binders differ in number"
  let s0 =
        extendTvSubstList
          (mkEmptySubst (mkInScopeSet (mkVarSet tcvs)))
          (zip univs (mkTyVarTys tcvs))
      (s, exs) = substVarBndrs s0 (dataConExTyCoVars dc)
  n <- liftEither env (externalName (dataConName dc))
  (env', ex) <- bndrs env exs
  let theta0 = map (substTy s) (dataConTheta dc)
      orig = map (substScaledTy s) (dataConOrigArgTys dc)
      (thetaTys, args)
        | isClassTyCon tc = ([], map unrestricted theta0 ++ orig)
        | otherwise = (theta0, orig)
  theta <- traverse (convertType env') thetaTys
  let srcs = dataConSrcBangs dc
      impls = dataConImplBangs dc
      labels = dataConFieldLabels dc
  unless (length srcs == length args && length impls == length args) $
    failCon "internal: bangs and fields differ in number"
  unless (null labels || length labels == length args) $
    failCon "internal: labels and fields differ in number"
  let labels' = if null labels then map (const Nothing) args else map label labels
  fields <- sequence (zipWith5 (field env') [1 :: Int ..] args srcs impls labels')
  res <- convertType env' (substTy s (dataConOrigResTy dc))
  worker <- liftEither env (externalName (varName (dataConWorkId dc)))
  let repTys = map (substScaledTy s) (dataConRepArgTys dc)
      marks = dataConRepStrictness dc
  -- A guard: the counts differ only for an all-lazy con with coercion
  -- vars among its ex binders (dcRepArity counts them), which source
  -- Haskell can't write.
  unless (length marks == length repTys) $
    failCon "internal: strictness marks and worker arguments differ in number"
  repargs <- sequence (zipWith3 (repArg env') [1 :: Int ..] repTys marks)
  wrapper <- traverse (liftEither env . externalName . varName) (dataConWrapId_maybe dc)
  pure (Core.Con n (dataConTag dc) ex theta fields res worker repargs wrapper)
  where
    univs = dataConUnivTyVars dc
    tcvs = binderVars (tyConBinders tc)
    con = conOcc dc
    failCon :: String -> Conv a
    failCon msg = convError env (con ++ ": " ++ msg)
    label fl = Just (unpackFS (field_label (flLabel fl)))
    field e i (Scaled w t) src impl lbl = do
      m <- convertMult e w
      t' <- convertType e t
      rep <- repOf ("field " ++ decimal (toInteger i)) t
      pure (Core.Field m t' rep (srcBang src) (implBang impl) lbl)
    repArg e i (Scaled _ t) mark = do
      t' <- convertType e t
      rep <- repOf ("worker argument " ++ decimal (toInteger i)) t
      pure (Core.RepArg t' rep (isMarkedStrict mark))
    repOf what t = either (\msg -> failCon (what ++ ": " ++ msg)) pure (repOfType t)

-- | Binders left to right, each in the scope of the earlier ones.
bndrs :: Env -> [Var] -> Conv (Env, [Core.Bndr])
bndrs env [] = pure (env, [])
bndrs env (v : vs) = do
  (env1, b) <- convertTyCoBndr env v
  (env2, bs) <- bndrs env1 vs
  pure (env2, b : bs)

-- | SRCBANG.
srcBang :: HsSrcBang -> Core.SrcBang
srcBang (HsSrcBang _ u s) = Core.SrcBang (unp u) (str s)
  where
    unp NoSrcUnpack = Core.UnpNone
    unp SrcUnpack = Core.Unpack
    unp SrcNoUnpack = Core.NoUnpack
    str NoSrcStrict = Core.StrNone
    str SrcLazy = Core.StrLazy
    str SrcStrict = Core.StrStrict

-- | IMPLBANG. HsStrict True means -O0 would have unpacked it. It is
-- still strict. The coercion of HsUnpack is not exported.
implBang :: HsImplBang -> Core.ImplBang
implBang HsLazy = Core.ILazy
implBang (HsStrict _) = Core.IStrict
implBang (HsUnpack _) = Core.IUnpacked

-- | The occ of a constructor, for messages.
conOcc :: DataCon -> String
conOcc = occString . nameOccName . dataConName

-- | An axiom of a newtype or a closed family. It is its own entry, so
-- binder keys start at 0. An incompatible branch is given by its index, found by its lhs
-- as GHC's interface code does (coAxBranchToIfaceBranch).
convertAxiom :: CoAxiom br -> Either String Core.Decl
convertAxiom ax = do
  n <- externalName (coAxiomName ax)
  tc <- externalName (tyConName (coAxiomTyCon ax))
  let role = convertRole (coAxiomRole ax)
  (d, _) <- runConv (Core.Axiom n role tc <$> traverse branch brs)
  pure d
  where
    env = topEnv emptyTopNames (occString (nameOccName (coAxiomName ax)))
    brs = fromBranches (coAxiomBranches ax)
    lhss = map cab_lhs brs
    branch b = do
      (env1, tvs) <- bndrs env (cab_tvs b)
      (env2, etas) <- bndrs env1 (cab_eta_tvs b)
      (env3, cvs) <- bndrs env2 (cab_cvs b)
      lhs <- traverse (convertType env3) (cab_lhs b)
      rhs <- convertType env3 (cab_rhs b)
      incomps <- traverse incomp (cab_incomps b)
      pure (Core.Branch tvs etas cvs lhs rhs incomps)
    incomp b = case findIndex (eqTypes (cab_lhs b)) lhss of
      Just i -> pure i
      Nothing -> convError env "internal: an incompatible branch that is not a branch"
