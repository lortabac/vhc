-- | GHC's type constructors to the type declarations and axioms of
-- the mirror (spec 6.1, Type declarations).
module VHC.Export.Decl
  ( convertTyCons
  , convertExtTyCon
  , declName
  ) where

import Control.Monad (foldM_, unless, when)
import Data.Foldable (traverse_)
import Data.List (findIndex, zipWith5)
import Data.Maybe (isJust)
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
import GHC.Core.FamInstEnv (FamFlavor (..), FamInst (..))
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
  , isAbstractTyCon
  , isAlgTyCon
  , isClassTyCon
  , isFamInstTyCon
  , isPrimTyCon
  , isPromotedDataCon
  , isTcTyCon
  , isTypeSynonymTyCon
  , isUnaryClassTyCon
  , isUnboxedSumTyCon
  , isUnboxedTupleTyCon
  , newTyConCo
  , tyConBinders
  , tyConFamilyCoercion_maybe
  , tyConClass_maybe
  , tyConName
  , tyConResKind
  )
import GHC.Core.Type (unrestricted)
import GHC.Data.FastString (unpackFS)
import GHC.Types.FieldLabel (flLabel)
import GHC.Types.Name.Set (elemNameSet, mkNameSet)
import GHC.Types.SourceText (SourceText (NoSourceText))
import GHC.Types.Var (Var, VarBndr (..), binderVars, varName)
import GHC.Types.Var.Env (mkInScopeSet)
import GHC.Types.Var.Set (mkVarSet)
import Language.Haskell.Syntax.Basic
  ( FieldLabelString (..)
  , SrcStrictness (..)
  , SrcUnpackedness (..)
  )

import VHC.Export.Conv
  ( Conv
  , Env
  , Refs
  , Result (..)
  , convError
  , liftEither
  , referTyCon
  , runConv
  , topEnv
  )
import qualified VHC.Export.Core as Core
import VHC.Export.Names (Key3, emptyTopNames, externalName, nameOcc)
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

The wired-in classes (~, ~~, Coercible and the constraint tuples) are
built by pcDataConConstraint (GHC/Builtin/Types.hs). Their bangs cover
the methods only, and they have none. So their superclass fields get
the bangs buildClass would give: lazy, with no source bang. They show
up in the externals of many modules, and in GHC.Internal.Types's own
declarations.
-}

{- Note [Families and data instances]

What GHC 9.14.1 gives the plugin, and what we print:

- An associated family is not in mg_tcs: addTyConsToGblEnv adds it as
  an implicit thing, which does not extend tcg_tcs (GHC/Tc/Utils/Env.hs
  487-494, GHC/Tc/TyCl/Utils.hs 761-769). GHC's interface nests it in
  the class. We print classATs, in their order, right after the class.
- A data or newtype instance's rep tycon (R:...) is in mg_tcs
  (addFamInsts, GHC/Tc/TyCl/Instance.hs 445-458) and its FamInst is in
  mg_fam_insts, with DataFamilyInst rep_tc. The mg_tcs pass skips it;
  we print it after that pass, in mg_fam_insts order. That is the order
  GHC typechecks the instances in; no uniques.
- The FamInst's axiom (D:R:...0, about the family) is the rep tycon's
  tyConFamilyCoercion_maybe. We print it once, with the other
  mg_fam_insts axioms.
- A newtype instance has two axioms: its own N:R:... (about the rep
  tycon, the newtype's axiom) and the D:R:... one. The N:R: one goes
  with the declarations' axioms.
- An empty closed family has no axiom: ClosedSynFamilyTyCon Nothing
  (GHC/Tc/TyCl.hs 3408-3409). We print the family and no axiom.
- A built-in family (BuiltInSynFamTyCon: the TypeNats/TypeLits
  arithmetic, MultMul) is wired in, so tcTyClDecl takes GHC's tycon
  (GHC/Tc/TyCl.hs 2935). It has no axiom: GHC does the reductions
  itself. We print `family` and no axiom.
- An abstract closed family is only allowed in hs-boot and hsig files
  (GHC/Tc/TyCl.hs 4946), which the plugin skips. So among the module's
  own tycons it is an internal error. Another module's, seen through
  an hs-boot file, is an extdecl `abstract` (Note [Abstract tycons]).
- An associated type default (ATI _ (Just _)) is not printed. An
  instance that uses it gets its own FamInst (tcATDefault,
  GHC/Tc/TyCl/Class.hs 488-515), in the instance's module.
-}

{- Note [Abstract tycons]

A module that imports an hs-boot file with {-# SOURCE #-} sees the
boot's tycons (an hsig file works the same). Three of them have no
body there: a `data T`, a class with no superclasses, methods or
associated types (GHC/Tc/TyCl.hs 3057), and a closed family with no
equations (`where ..`). GHC gives them no constructors and no equations: isAbstractTyCon
for the first two (AbstractTyCon rhs; classDataCon would panic), and
AbstractClosedSynFamilyTyCon for the family. In the externals each is
`(abstract NAME (TCB …) KIND)`, from declHeader, with no axiom (D170).
Its TCB kinds and KIND join the closure, as for any extdecl. The
module's own tycons are never abstract: the plugin skips hs-boot
files, so an abstract tycon among the module's own is an internal
error.
-}

-- | The declarations and then their axioms (spec 6.1, Files). The
-- declarations: mg_tcs in order, each class followed by its
-- associated families, then the data-instance tycons in mg_fam_insts
-- order. The axioms: those of the declarations, in the same order,
-- then one per FamInst. Synonyms give nothing. A tycon printed twice
-- and two constructors with one e name are errors. Also returns what
-- they all refer to.
convertTyCons :: [TyCon] -> [FamInst] -> Either String ([Core.Decl], [Core.Decl], Refs)
convertTyCons tcs fis = do
  let reps = [rc | FamInst {fi_flavor = DataFamilyInst rc} <- fis]
      repSet = mkNameSet (map tyConName reps)
      tcSet = mkNameSet (map tyConName tcs)
  case filter (not . inSet repSet) (filter isFamInstTyCon tcs) of
    (tc : _) ->
      internal tc "a data-instance type constructor with no family instance"
    [] -> pure ()
  case filter (not . inSet tcSet) reps of
    (rc : _) ->
      internal rc "a family instance whose type constructor is not among the module's"
    [] -> pure ()
  traverse_ sameAxiom fis
  own <- concat <$> traverse convertTyCon tcs
  repDs <- traverse convertRep reps
  let ds = own ++ repDs
      decls = [d | (d, _, _) <- ds]
  foldM_ (distinctDecl "a type constructor") Set.empty decls
  foldM_ distinctCon Set.empty (concatMap conNames decls)
  instAxs <- traverse (convertAxiom . fi_axiom) fis
  let axioms = concat [as | (_, as, _) <- ds] ++ map fst instAxs
      refs = foldMap (\(_, _, r) -> r) ds <> foldMap snd instAxs
  foldM_ (distinctDecl "an axiom") Set.empty axioms
  pure (decls, axioms, refs)
  where
    inSet set tc = elemNameSet (tyConName tc) set
    internal tc what = Left (tcOcc tc ++ ": internal: " ++ what)
    convertRep rc
      | isAlgTyCon rc && isFamInstTyCon rc = convertAlg rc
      | otherwise = internal rc "a data instance that is not a data type"
    -- A guard: a data instance's FamInst axiom is its rep tycon's.
    sameAxiom fi = case fi_flavor fi of
      DataFamilyInst rc
        | fmap coAxiomName (tyConFamilyCoercion_maybe rc)
            /= Just (coAxiomName (fi_axiom fi)) ->
            internal rc "a data instance whose axiom is not its family instance's"
      _ -> pure ()

-- | The occ of a tycon, for messages.
tcOcc :: TyCon -> String
tcOcc = nameOcc . tyConName

-- | The e names of a declaration's constructors.
conNames :: Core.Decl -> [Core.Name]
conNames d = case d of
  Core.Data _ _ _ cons -> map name cons
  Core.Newtype _ _ _ con _ -> [name con]
  Core.Class _ _ _ _ con _ -> [name con]
  _ -> []
  where
    name (Core.Con n _ _ _ _ _ _ _ _) = n

-- | Adds a declaration's NAME to the set. A tycon reached twice (by
-- mg_tcs, classATs and mg_fam_insts) or an axiom printed twice is an
-- internal error. what says which ("a type constructor").
distinctDecl :: String -> Set Key3 -> Core.Decl -> Either String (Set Key3)
distinctDecl what seen d = case declName d of
  Core.E u m occ
    | Set.member (u, m, occ) seen ->
        Left (occ ++ ": internal: " ++ what ++ " printed twice")
    | otherwise -> Right (Set.insert (u, m, occ) seen)
  Core.L occ _ -> Left (occ ++ ": internal: " ++ what ++ " with a local name")

-- | The NAME of a declaration.
declName :: Core.Decl -> Core.Name
declName d = case d of
  Core.Data n _ _ _ -> n
  Core.Newtype n _ _ _ _ -> n
  Core.Class n _ _ _ _ _ -> n
  Core.Family n _ _ -> n
  Core.Prim n _ _ -> n
  Core.Abstract n _ _ -> n
  Core.Axiom n _ _ _ -> n

-- | Adds a constructor's name to the set. A type data constructor is
-- in the type namespace, so it can have the name of a data
-- constructor of the module: both would print as one e name.
distinctCon :: Set Key3 -> Core.Name -> Either String (Set Key3)
distinctCon seen (Core.E u m occ)
  | Set.member (u, m, occ) seen = Left ("two constructors named " ++ occ)
  | otherwise = Right (Set.insert (u, m, occ) seen)
distinctCon _ (Core.L occ _) =
  Left ("internal: a constructor with a local name: " ++ occ)

-- | A declaration, its axioms, and what they refer to.
type Out = (Core.Decl, [Core.Decl], Refs)

-- | One tycon of mg_tcs: its declarations, each with its axioms. A
-- class comes with its associated families. Synonyms and data-instance
-- tycons give none (Note [Families and data instances]).
convertTyCon :: TyCon -> Either String [Out]
convertTyCon tc
  | isTypeSynonymTyCon tc = pure []
  | isFamInstTyCon tc = pure []
  | isAbstract tc =
      Left
        (tcOcc tc ++ ": internal: an abstract type constructor outside an hs-boot file")
  | otherwise = do
      d <- convertOne tc
      ats <- case tyConClass_maybe tc of
        Just cls -> concat <$> traverse convertTyCon (classATs cls)
        Nothing -> pure []
      pure (d : ats)

-- | The declaration of a tycon of another module, for the externals
-- (Note [Externals] in VHC.Export.Extern). A class comes without its
-- associated families. An hs-boot tycon is an abstract (Note [Abstract
-- tycons]). A synonym, a promoted constructor and a TcTyCon are never
-- printed, so they are internal errors.
convertExtTyCon :: TyCon -> Either String Out
convertExtTyCon tc
  | isTypeSynonymTyCon tc = internal "a type synonym"
  | isPromotedDataCon tc = internal "a promoted constructor"
  | isTcTyCon tc = internal "a TcTyCon"
  | otherwise = convertOne tc
  where
    internal what = Left (tcOcc tc ++ ": internal: " ++ what ++ " in the externals")

-- | Is it a tycon with no body to see (from an hs-boot file): a data
-- type, a class or a closed family (Note [Abstract tycons])?
isAbstract :: TyCon -> Bool
isAbstract tc
  | isAbstractTyCon tc = True
  | otherwise = case famTyConFlav_maybe tc of
      Just AbstractClosedSynFamilyTyCon -> True
      _ -> False

-- | One tycon that is not a synonym, with its axioms. An abstract one
-- is checked first: classDataCon panics on an abstract class.
convertOne :: TyCon -> Either String Out
convertOne tc
  | isAbstract tc = decl (abstract <$> header)
  | isUnboxedTupleTyCon tc || isUnboxedSumTyCon tc || isPrimTyCon tc =
      decl (prim <$> header)
  | Just cls <- tyConClass_maybe tc = decl (convertClass env tc cls)
  | Just flav <- famTyConFlav_maybe tc = case flav of
      DataFamilyTyCon _ -> decl (family <$> header)
      OpenSynFamilyTyCon -> decl (family <$> header)
      ClosedSynFamilyTyCon (Just ax) -> do
        (d, _, r) <- decl (family <$> header)
        (a, ra) <- convertAxiom ax
        pure (d, [a], r <> ra)
      ClosedSynFamilyTyCon Nothing -> decl (family <$> header)
      BuiltInSynFamTyCon _ -> decl (family <$> header)
      AbstractClosedSynFamilyTyCon ->
        Left (occ ++ ": internal: an abstract closed family after the check")
  | isAlgTyCon tc = convertAlg tc
  | otherwise =
      Left (occ ++ ": internal: a type constructor of an unsupported form")
  where
    occ = tcOcc tc
    env = topEnv emptyTopNames occ
    header = declHeader env tc
    prim (_, n, tcbs, k) = Core.Prim n tcbs k
    family (_, n, tcbs, k) = Core.Family n tcbs k
    abstract (_, n, tcbs, k) = Core.Abstract n tcbs k

-- | A data type, a boxed tuple or a newtype (data-instance tycons
-- too), with its axioms.
convertAlg :: TyCon -> Either String Out
convertAlg tc = case algTyConRhs tc of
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
    (d, _, r) <- decl $ do
      (env', n, tcbs, k) <- declHeader env tc
      con <- convertCon env' tc dc
      pure (Core.Newtype n tcbs k con axName)
    (a, ra) <- convertAxiom ax
    pure (d, [a], r <> ra)
  SumTyCon {} -> internal "an unboxed sum that is not an unboxed sum tycon"
  UnaryClassTyCon {} -> internal "a unary class tycon with no class"
  AbstractTyCon -> internal "an abstract type constructor after the check"
  where
    occ = tcOcc tc
    env = topEnv emptyTopNames occ
    inTc = either (\m -> Left (occ ++ ": " ++ m)) Right
    internal what = Left (occ ++ ": internal: " ++ what)

-- | Runs a declaration's Conv. The declaration has no axioms yet.
decl :: Conv Core.Decl -> Either String Out
decl c = do
  r <- runConv c
  pure (resValue r, [], resRefs r)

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

-- | A class: the dictionary type. Its associated families are printed
-- by convertTyCon.
convertClass :: Env -> TyCon -> Class -> Conv Core.Decl
convertClass env tc cls = do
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
  -- A wired-in class has no bangs for its superclasses (Note [Class
  -- fields]).
  let pad
        | isClassTyCon tc && length (dataConSrcBangs dc) == length orig = length theta0
        | otherwise = 0
      lazySrc = HsSrcBang NoSourceText NoSrcUnpack NoSrcStrict
      srcs = replicate pad lazySrc ++ dataConSrcBangs dc
      impls = replicate pad HsLazy ++ dataConImplBangs dc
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
conOcc = nameOcc . dataConName

-- | An axiom: of a newtype, a closed family or a family instance, and
-- what it refers to: its tycon too. It is its own entry, so binder
-- keys start at 0. An incompatible branch is given by its index,
-- found by its lhs as GHC's interface code does
-- (coAxBranchToIfaceBranch).
convertAxiom :: CoAxiom br -> Either String (Core.Decl, Refs)
convertAxiom ax = do
  n <- externalName (coAxiomName ax)
  tc <- externalName (tyConName (coAxiomTyCon ax))
  let role = convertRole (coAxiomRole ax)
  r <- runConv $ do
    referTyCon tc (coAxiomTyCon ax)
    Core.Axiom n role tc <$> traverse branch brs
  pure (resValue r, resRefs r)
  where
    env = topEnv emptyTopNames (nameOcc (coAxiomName ax))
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
