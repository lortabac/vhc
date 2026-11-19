-- | GHC's bindings and expressions to the mirror (spec 6.1, Binders,
-- Expressions, Literals).
module VHC.Export.Expr
  ( convertBinds
  , binderRules
  , convertRule
  , convertSpecReq
  ) where

import Control.Monad (when)

import GHC.Core
  ( Alt (..)
  , AltCon (..)
  , Bind (..)
  , CoreBind
  , CoreExpr
  , CoreRule (..)
  , Expr (..)
  , Unfolding (..)
  , UnfoldingGuidance (..)
  , collectArgs
  , collectBinders
  , isCompulsoryUnfolding
  , isOrphan
  )
import GHC.Core.DataCon (DataCon, dataConName, dataConTyCon, dataConWorkId)
import GHC.Core.FVs (exprFreeVars)
import GHC.Core.Predicate (scopedSort)
import GHC.Core.Subst (Subst, extendCvSubst, extendTvSubst, mkEmptySubst, substExpr)
import GHC.Core.TyCo.FVs (tyCoVarsOfCo, tyCoVarsOfType)
import GHC.Core.TyCon (isUnboxedSumTyCon, isUnboxedTupleTyCon)
import GHC.Core.Utils (stripTicksE)
import GHC.Data.FastString (unpackFS)
import GHC.Types.Basic
  ( Activation (..)
  , FunctionOrData (..)
  , InlinePragma (..)
  , InlineSpec (..)
  , RuleMatchInfo (..)
  , UnfoldingSource (..)
  )
import GHC.Types.Id
  ( idCoreRules
  , idHasRules
  , idInlinePragma
  , idType
  , isClassOpId
  , isFCallId_maybe
  , isJoinId
  , realIdUnfolding
  )
import GHC.Types.Id.Info (IdDetails (..))
import GHC.Types.Literal (LitNumType (..), Literal (..))
import GHC.Types.Name (nameModule_maybe)
import GHC.Types.Var (Var, idDetails, isCoVar, isTyVar, varName)
import GHC.Types.Var.Env (mkInScopeSet)
import GHC.Types.Var.Set (VarSet, unionVarSet)

import VHC.Export.Conv
  ( CapiTable
  , Conv
  , Env (envCapi, envTop)
  , Result
  , bind
  , collect
  , convError
  , countJoin
  , freshKey
  , liftEither
  , lookupLocal
  , referId
  , runConv
  , topEnv
  )
import qualified VHC.Export.Core as Core
import VHC.Export.Foreign (convertFCall)
import VHC.Export.Names (TopNames, externalName, isDropped, lookupTop, varOcc)
import VHC.Export.Rep (repOfType)
import VHC.Export.Sexp (decimal)
import VHC.Export.Store (ImpSpec (..))
import VHC.Export.Type (codePoint, convertCo, convertTyCoBndr, convertType, referConTyCon)

{- Note [Local serials in the plugin]

Locals are l names numbered per entry in print order (D161, spec 6.1
Names). The conversion does not number them: it gives each binding
occurrence a fresh key and puts it in scope, and each occurrence of a
variable takes the key of its innermost binder in scope. Then the
printer gives the serials (VHC.Export.Serial, Note [Print order] in
VHC.Export.Print). So shadowing can't capture a name, a rec can name a
later binder, and no Unique is ever printed: keys are not printed
either.

Scopes, as Lint's: lambda binders left to right, each type in the
scope of the earlier ones; a nonrec let binder over the body only; a
rec's binders over every right-hand side and the body; a case binder
over the alternatives; alt binders left to right over the right-hand
side.
-}

{- Note [INFO]

INFO comes from idInlinePragma and realIdUnfolding (spec 6.1,
Binders). Not idUnfolding: it hides the unfolding of a loop breaker.

PRAGMA mirrors the InlinePragma field by field: inl_inline, inl_act,
inl_sat, inl_rule. inl_src is not exported. PRAGMA is #f when it is
exactly (pragma nopragma always #f funlike), as the reader wants. Not
GHC's isDefaultInlinePragma: it ignores inl_sat.

UNFOLDING:
- a CoreUnfolding with a stable source (StableUser, StableSystem,
  Compulsory) is (unfolding SRC TOP GUIDANCE EXPR). TOP is GHC's
  uf_is_top as it is: an INLINABLE top-level binder has #f, a local
  INLINE has #t. uf_cache is not exported.
- a DFunUnfolding is (dfun BNDRs NAME ARGs). The args include the
  type args.
- everything else is nounf: NoUnfolding, BootUnfolding, OtherCon and
  VanillaSrc.
- the compulsory unfolding of a RepPolyId is nounf (Note [RepPolyId
  unfoldings]).

INFO is #f when both are: no pragma and nounf.

A template and the dfun args are converted in the scope where the
binder is bound: the env idBndr gets. For a rec that is the
whole group, else the scope outside the binder. They go through
dropTicks first. Their binders go through idBndr too, so nested INFO
works and their join binders are counted.
-}

{- Note [RepPolyId unfoldings]

GHC 9.14.1 binds one RepPolyId: unsafeCoerce# in
GHC.Internal.Unsafe.Coerce. The source says unsafeCoerce# = error
"...". The desugarer (patchMagicDefns, mkUnsafeCoercePrimPair,
HsToCore.hs:686-787) keeps that stub as the right-hand side and puts
the real definition in a compulsory unfolding. Its template binds
v :: a with a :: TYPE r1, and REP can't say a rep variable. So we
export the binding with its stub and pragma, and nounf (spec 6.1,
Binders, D175).

GHC's importers get unsafeCoerce# inlined, because the occurrence
carries the compulsory unfolding (simple_app, SimpleOpt.hs:368-374).
In the boot export no other module's Core has a var, extid or extdecl
of it, only (export nsvar ...). A reference that is left calls the
stub, as in GHC. M2 never lowers a reference to unsafeCoerce# (none
exists); spec 8.3's identity is for our desugarer's inlining (spec 14
item 21).

The test is on IdDetails plus compulsory, not on the name. Every
other binder with no known rep is still a plugin error (D162).
-}

{- Note [Rules]

Each rule is its own entry, so its keys start at 0 (spec 6.1, Rules).
ru_bndrs are bound left to right over the args and the right-hand
side. Args and right-hand side go through dropTicks.

HEAD: for a rule on a top-level binder of this module, the binder's
name from topNames, so an Internal binder gets its suffixed occ. For
an mg_rules rule, externalName of ru_fn: those heads are not local
binders of this module.

AUTO is ru_auto: #f from the desugarer. ORPHAN is isOrphan ru_orphan.
ru_rough, ru_origin and ru_local are not exported. A BuiltinRule is a
plugin error, except the "Class op" rule of a class-op selector
(mkDictSelId), which is not exported: class-op selection is a
built-in of the simplifier-lite. binderRules drops it.

A rule on a local binder is a plugin error too (spec 6.1, Rules; spec
14): a rule entry's HEAD must be an e name. GHC puts such a rule on
the local binder for a SPECIALISE on a where or let function. idBndr
checks every local binder, so template and rule binders too.
-}

{- Note [Ticks and type lets]

Ticks are removed from the whole right-hand side before it is
converted (D162, spec 6.1 Expressions). So app and lam flatten across
a removed tick: \x -> <tick> \y -> e prints (lam (x y) e). None of
GHC's ticks changes what a program computes. SCC and HPC ticks need
-prof or -fhpc (the driver rejects them, D94). Breakpoints are GHCi
only. Source notes (-g, accepted and ignored) are debug info.
Unfolding templates, dfun args, rule args and rule right-hand sides
go through dropTicks too.

A type or coercion let (let a = Type ty, let c = Coercion co) is
substituted in GHC's Core, with GHC's Subst, before its body is
converted. The let binder gets no key, so numbering is as if the let
was never there. Each copy of the substituted type is converted on its
own, and each forall in it gets a fresh key, so each printed copy has
its own serials.

We use GHC's Subst, not our own substitution on the exported types.
So the result goes through GHC's smart constructors (mkAppTy,
mkCastTy, the multiplicity check on arrows). It prints as GHC's own
substituted type would. substExpr does not capture: it renames a body
binder that clashes with the in-scope set. That set is the free vars
of the body and of the type.

Desugared Core has no such lets: simpleOptPgm substitutes them before
our pass. So this code is defensive. substExpr also substitutes in the
IdInfo of local binders. That is sound: exprFreeVars includes the free
vars of let binders' unfoldings and rules, so they are in the in-scope
set.
-}

{- Note [Coercion expressions]

A Coercion is printed as (coarg CO) wherever it is, not only as an
argument (D172). It does occur outside one: the superclass selectors
of ~, ~~ and Coercible (mkDictSelRhs) are

  \ @k @a @b d -> case d of Eq# co -> co

and that last co is Coercion (CoVarCo co) (varToCoreExpr of a CoVar).
Its rep is zero, as a cobndr case binder's. Lint (A3) says where a
coarg may be: as an argument, a lam or let body, or an alt's rhs. So
a coercion in a wrong place is a Lint diag, not a plugin error that
stops the module. User code can't produce this (~# can't be named):
the boot export is the test.
-}

{- Note [Join points demoted]

Desugared Core has join points. The desugarer ends with the simple
optimiser (simpleOptPgm), and its joinPointBinding_maybe
(GHC/Core/SimpleOpt.hs) turns a tail-called let into a join point.
It marks rec groups too (joinPointBindings_maybe), and nullary lets.
Our Core has no join construct (D91, spec 7.3). So a join binder
prints as an ordinary nonrec or rec binder, and a jump as an ordinary
app or var. There is nothing to do but count them: idBndr counts each
join binder, for the verbose option. Unfolding templates can have join
binders too: they are demoted and counted the same way. Lowering finds
join points again.

A demoted let is always valid Core. joinPointBinding_maybe only marks
lets that are already there, so demotion gives back a let GHC had.
The eta-expansion in joinPointBinding_maybe only makes the lambdas
explicit. So we never make an unlifted let that Core forbids:
- A nullary join point of unlifted type comes from an unlifted let in
  the source. The desugarer keeps such a let only when its rhs is ok
  for speculation (needsCaseBinding), else it makes a case. So the
  demoted let is a valid unlifted let (spec 6.1, Lint 1).
- The desugarer's failure points take a (# #) argument (mkFailurePair,
  GHC/HsToCore/Utils.hs), so they are functions, never nullary.
-}

{- Note [Specialisation requests]

A SPECIALISE of an imported function is a spec request, not GHC's
copy (D114, spec 6.1 Rules and specialisation requests). GHC's
desugarer builds the copy from the unfolding in its interface
(dsImpSpecs), an Internal $s binder with a "USPEC" rule in mg_rules.
The rule keeps the dictionaries as rule binders: their values are
gone. So the plugin desugars the pragma itself, in
typeCheckResultAction (initDsTc), as GHC's dsSpec does up to
dsSpec_help:
- old form (SpecPrag f wrap): BNDRs are collectHsWrapBinders of the
  wrapper, the call is the rest of the wrapper applied to f;
- new form (SpecPragE): BNDRs are spe_bndrs (the zonker adds a
  wildcard's type variable there), the call is dsLExpr of spe_call
  with rewrite rules off and unspecables zapped.
In GHC 9.14.1 a pragma with one type is the new form. One with a list
of types is the old form, one SpecPrag per type.

The old form's dictionaries are bound in the module's top-level
evidence (tcg_ev_binds), not in the wrapper. So the bindings of it
that the call needs are put around the call, in dependency order: a
let each, or one letrec for a recursive group. The call is not
simplified: it is evidence lets around an app of the function. After
the lets and casts it must be an app of HEAD.

BNDRs go through scopedSort: spe_bndrs can have a dictionary before
the type variable its type names. BNDRs can also hold evidence the
call does not use (GHC adds the superclasses of an unsolved
constraint). They are exported as they are: the specializer keeps
those free in the call and splits the lets, as dsSpec_help's steps
S1-S5 do. NAME is $s++OCC, made free after every top-level occ is
taken (Names.specCopyNames).

GHC's copy and its rule are left out (VHC.Export.Module). A remaining
reference to the copy is an error in convertVar.
-}

-- | Removes every tick (Note [Ticks and type lets]).
dropTicks :: CoreExpr -> CoreExpr
dropTicks = stripTicksE (const True)

-- | The bindings section: one entry per binding of mg_binds, in order.
-- Only bindings can hold a capi call, so only they get the capi
-- targets.
convertBinds :: TopNames -> CapiTable -> [CoreBind] -> Either String (Result [Core.Bind])
convertBinds top capi binds = collect <$> traverse (convertBind top capi) binds

-- | One top-level binding. Keys start at 0 per entry.
convertBind :: TopNames -> CapiTable -> CoreBind -> Either String (Result Core.Bind)
convertBind top capi (NonRec v rhs) = do
  (n, occ) <- topName top v
  runConv $ do
    let env = (topEnv top occ) {envCapi = capi}
    b <- idBndr env n v
    Core.NonRec b <$> convertExpr env (dropTicks rhs)
convertBind top capi (Rec prs) = do
  names <- traverse (topName top . fst) prs
  runConv $
    Core.Rec <$> sequence
      [ do
          let env = (topEnv top occ) {envCapi = capi}
          b <- idBndr env n v
          Core.Def b <$> convertExpr env (dropTicks rhs)
      | ((v, rhs), (n, occ)) <- zip prs names
      ]

-- | The e name of a top-level binder, and its final occ for messages.
topName :: TopNames -> Var -> Either String (Core.Name, String)
topName top v = case lookupTop top v of
  Just n@(Core.E _ _ occ) -> Right (n, occ)
  _ -> Left ("internal: top-level binder with no name: " ++ varOcc v)

-- | An id binder with the given name, its INFO converted in env
-- (Note [INFO]). Messages name a local binder after the top-level one
-- ("TOP: LOCAL: …"); a top-level binder is named once, by convError.
-- A join binder is counted (Note [Join points demoted]). A rule on a
-- local binder is an error (Note [Rules]).
idBndr :: Env -> Core.Name -> Var -> Conv Core.Bndr
idBndr env n v = do
  when (isJoinId v) countJoin
  t <- convertType env (idType v)
  rep <- either failBndr pure (repOfType (idType v))
  case n of
    Core.L {}
      | idHasRules v ->
          failBndr $
            "a rule on a local binder is not supported"
              ++ " (a SPECIALISE on a where or let function)"
    _ -> pure ()
  info <- convertInfo env v
  pure (Core.Id n t rep info)
  where
    failBndr :: String -> Conv a
    failBndr msg = case n of
      Core.L occ _ -> convError env (occ ++ ": " ++ msg)
      Core.E {} -> convError env msg

-- | A local binder. The returned env has it in scope.
convertBndr :: Env -> Var -> Conv (Env, Core.Bndr)
convertBndr env v
  | isTyVar v || isCoVar v = convertTyCoBndr env v
  | otherwise = do
      k <- freshKey
      b <- idBndr env (Core.L (varOcc v) k) v
      pure (bind v k env, b)

-- | Binders left to right, each in the scope of the earlier ones.
convertBndrs :: Env -> [Var] -> Conv (Env, [Core.Bndr])
convertBndrs env [] = pure (env, [])
convertBndrs env (v : vs) = do
  (env1, b) <- convertBndr env v
  (env2, bs) <- convertBndrs env1 vs
  pure (env2, b : bs)

-- | INFO (Note [INFO]). env is the scope the binder is bound in.
convertInfo :: Env -> Var -> Conv (Maybe Core.Info)
convertInfo env v = do
  unf <-
    if skipsUnfolding v
      then pure Core.NoUnf
      else convertUnfolding env (realIdUnfolding v)
  pure $ case (convertPragma (idInlinePragma v), unf) of
    (Nothing, Core.NoUnf) -> Nothing
    (prag, _) -> Just (Core.Info prag unf)

-- | A RepPolyId's compulsory unfolding is not exported (Note
-- [RepPolyId unfoldings]).
skipsUnfolding :: Var -> Bool
skipsUnfolding v = case idDetails v of
  RepPolyId {} -> isCompulsoryUnfolding (realIdUnfolding v)
  _ -> False

-- | PRAGMA: #f for (pragma nopragma always #f funlike).
convertPragma :: InlinePragma -> Maybe Core.Pragma
convertPragma prag = case (inl_inline prag, inl_act prag, inl_sat prag, inl_rule prag) of
  (NoUserInlinePrag, AlwaysActive, Nothing, FunLike) -> Nothing
  (spec, act, sat, match) ->
    Just (Core.Pragma (convertSpec spec) (convertAct act) sat (convertMatch match))

-- | SPEC of a pragma. inl_src is not exported.
convertSpec :: InlineSpec -> Core.Spec
convertSpec (Inline _) = Core.SInline
convertSpec (Inlinable _) = Core.SInlinable
convertSpec (NoInline _) = Core.SNoInline
convertSpec (Opaque _) = Core.SOpaque
convertSpec NoUserInlinePrag = Core.SNoPragma

-- | ACT of a pragma or a rule.
convertAct :: Activation -> Core.Act
convertAct AlwaysActive = Core.Always
convertAct NeverActive = Core.Never
convertAct FinalActive = Core.Final
convertAct (ActiveBefore _ n) = Core.Before n
convertAct (ActiveAfter _ n) = Core.After n

-- | MATCH of a pragma.
convertMatch :: RuleMatchInfo -> Core.Match
convertMatch ConLike = Core.ConLike
convertMatch FunLike = Core.FunLike

-- | UNFOLDING (Note [INFO]). Only stable sources are exported.
convertUnfolding :: Env -> Unfolding -> Conv Core.Unfolding
convertUnfolding env unf = case unf of
  NoUnfolding -> pure Core.NoUnf
  BootUnfolding -> pure Core.NoUnf
  OtherCon _ -> pure Core.NoUnf
  CoreUnfolding {uf_tmpl = e, uf_src = src, uf_is_top = top, uf_guidance = g} ->
    case src of
      VanillaSrc -> pure Core.NoUnf
      StableUserSrc -> stable Core.SrcUser
      StableSystemSrc -> stable Core.SrcSystem
      CompulsorySrc -> stable Core.SrcCompulsory
    where
      stable src' =
        Core.Unfolding src' top (convertGuidance g) <$> convertExpr env (dropTicks e)
  DFunUnfolding {df_bndrs = bs, df_con = dc, df_args = args} -> do
    (env', bs') <- convertBndrs env bs
    n <- liftEither env (externalName (dataConName dc))
    referConTyCon env dc
    Core.DFun bs' n <$> traverse (convertArg env' . dropTicks) args

-- | GUIDANCE of an unfolding.
convertGuidance :: UnfoldingGuidance -> Core.Guidance
convertGuidance g = case g of
  UnfWhen {ug_arity = a, ug_unsat_ok = unsat, ug_boring_ok = boring} ->
    Core.UnfWhen a unsat boring
  UnfIfGoodArgs {ug_args = ds, ug_size = size, ug_res = res} -> Core.UnfIfArgs ds size res
  UnfNever -> Core.UnfNever

-- | The rules of a top-level binder, minus a class-op selector's
-- BuiltinRule (Note [Rules]).
binderRules :: Var -> [CoreRule]
binderRules v = filter keep (idCoreRules v)
  where
    keep BuiltinRule {} = not (isClassOpId v)
    keep Rule {} = True

-- | A rule entry (Note [Rules]). Just v for a rule on top-level binder
-- v, Nothing for one of mg_rules. HEAD is no reference (Note
-- [Externals] in VHC.Export.Extern).
convertRule :: TopNames -> Maybe Var -> CoreRule -> Either String (Result Core.Rule)
convertRule top mv r = case r of
  BuiltinRule {} -> Left (who ++ ": a built-in rule is not exported")
  Rule {} -> do
    hd <- ruleHead
    runConv $ do
      let env = topEnv top who
      (env', bs) <- convertBndrs env (ru_bndrs r)
      args <- traverse (convertArg env' . dropTicks) (ru_args r)
      rhs <- convertExpr env' (dropTicks (ru_rhs r))
      pure $
        Core.Rule name (convertAct (ru_act r)) hd bs args rhs (ru_auto r)
          (isOrphan (ru_orphan r))
  where
    name = unpackFS (ru_name r)
    who = "rule \"" ++ name ++ "\""
    ruleHead = case mv of
      Just v
        | ru_fn r /= varName v -> Left (who ++ ": internal: its head is not its binder")
        | otherwise -> fst <$> topName top v
      Nothing -> externalName (ru_fn r)

-- | A spec request (Note [Specialisation requests]). NAME is the
-- copy's name. Keys start at 0. HEAD is no reference: the call has
-- the function as a var.
convertSpecReq :: TopNames -> Core.Name -> ImpSpec -> Either String (Result Core.SpecReq)
convertSpecReq top name sp
  | Just _ <- lookupTop top fn =
      Left (who ++ ": internal: the function is a binder of this module")
  | not (isAppOf (dropTicks (isCall sp))) =
      Left (who ++ ": the call is not an application of the function")
  | otherwise = do
      hd <- externalName (varName fn)
      runConv $ do
        let env = topEnv top who
        (env', bs) <- convertBndrs env (scopedSort (isBndrs sp))
        call <- convertExpr env' (dropTicks (isCall sp))
        pure (Core.SpecReq hd bs call (convertPragma (isInl sp)) name)
  where
    fn = isFn sp
    who = "spec " ++ varOcc fn
    isAppOf (Let _ body) = isAppOf body
    isAppOf (Cast e _) = isAppOf e
    isAppOf e = case collectArgs e of
      (Var f, _) -> f == fn
      _ -> False

-- | An expression. Type only appears as an argument. A Coercion
-- anywhere is a coarg (Note [Coercion expressions]).
convertExpr :: Env -> CoreExpr -> Conv Core.Expr
convertExpr env ex = case ex of
  Var v
    | Just fc <- isFCallId_maybe v -> convertFCall env fc (idType v)
    | otherwise -> Core.Var <$> convertVar env v
  Lit l -> Core.Lit <$> convertLiteral env l
  App {} -> do
    let (f, args) = collectArgs ex
    Core.App <$> convertExpr env f <*> traverse (convertArg env) args
  Lam {} -> do
    let (vs, body) = collectBinders ex
    (env', bs) <- convertBndrs env vs
    Core.Lam bs <$> convertExpr env' body
  Case s v ty alts -> do
    s' <- convertExpr env s
    (env', b) <- convertBndr env v
    ty' <- convertType env ty
    Core.Case s' b ty' <$> traverse (convertAlt env') alts
  -- Note [Ticks and type lets].
  Let (NonRec v (Type ty)) body
    | isTyVar v ->
        convertExpr env (substInto (\s -> extendTvSubst s v ty) (tyCoVarsOfType ty) body)
  Let (NonRec v (Coercion co)) body
    | isCoVar v ->
        convertExpr env (substInto (\s -> extendCvSubst s v co) (tyCoVarsOfCo co) body)
  Let b body -> do
    (env', b') <- convertLet env b
    Core.Let b' <$> convertExpr env' body
  Cast e co -> Core.Cast <$> convertExpr env e <*> convertCo env co
  Tick {} -> convError env "internal: a tick left after tick removal"
  Type {} -> convError env "a type outside an argument position"
  Coercion co -> Core.CoArg <$> convertCo env co

-- | The binding of a let, and the env of its body. A nonrec rhs is in
-- the outer scope. A rec binds all its binders first, so every rhs
-- sees them all.
convertLet :: Env -> CoreBind -> Conv (Env, Core.Bind)
convertLet env (NonRec v rhs)
  | isTyVar v = convError env ("internal: a type let not bound to a type: " ++ varOcc v)
  | isCoVar v =
      convError env ("internal: a coercion let not bound to a coercion: " ++ varOcc v)
  | otherwise = do
      rhs' <- convertExpr env rhs
      (env', b) <- convertBndr env v
      pure (env', Core.NonRec b rhs')
convertLet env (Rec prs)
  | (v : _) <- filter (\x -> isTyVar x || isCoVar x) (map fst prs) =
      convError env ("internal: a type or coercion variable in a rec: " ++ varOcc v)
  | otherwise = do
      keys <- traverse (const freshKey) prs
      let vks = zip (map fst prs) keys
          env' = foldl (\e (v, k) -> bind v k e) env vks
      defs <- sequence
        [ do
            b <- idBndr env' (Core.L (varOcc v) k) v
            Core.Def b <$> convertExpr env' rhs
        | ((v, k), (_, rhs)) <- zip vks prs
        ]
      pure (env', Core.Rec defs)

-- | Substitutes in body. The in-scope set is fvs plus the body's free
-- vars: substExpr needs all of them.
substInto :: (Subst -> Subst) -> VarSet -> CoreExpr -> CoreExpr
substInto ext fvs body =
  substExpr (ext (mkEmptySubst (mkInScopeSet (fvs `unionVarSet` exprFreeVars body)))) body

-- | An argument of an app: a type or an expression (a coercion is
-- one).
convertArg :: Env -> CoreExpr -> Conv Core.Expr
convertArg env (Type t) = Core.TyArg <$> convertType env t
convertArg env e = convertExpr env e

-- | An alternative: its binders left to right over the right-hand side.
convertAlt :: Env -> Alt Var -> Conv Core.Alt
convertAlt env (Alt con vs rhs) = do
  con' <- case con of
    DataAlt dc -> do
      referAltCon env dc
      Core.ACon <$> liftEither env (externalName (dataConName dc))
    LitAlt l -> Core.ALit <$> convertLiteral env l
    DEFAULT -> pure Core.Default
  (env', bs) <- convertBndrs env vs
  Core.Alt con' bs <$> convertExpr env' rhs

-- | The tycon of an acon's constructor. For an unboxed tuple or sum
-- also its worker: Lint 1 counts the binders by the worker extid's
-- type (Note [Externals] in VHC.Export.Extern).
referAltCon :: Env -> DataCon -> Conv ()
referAltCon env dc = do
  referConTyCon env dc
  let tc = dataConTyCon dc
      w = dataConWorkId dc
  when (isUnboxedTupleTyCon tc || isUnboxedSumTyCon tc) $ do
    n <- liftEither env (externalName (varName w))
    referId n w

-- | A variable occurrence: a local in scope, a top-level binder of
-- this module, or an imported (or implicit) name. The last is
-- recorded, of this module or not.
convertVar :: Env -> Var -> Conv Core.Name
convertVar env v
  | isTyVar v = convError env ("internal: type variable as a term: " ++ occ)
  | isCoVar v = convError env ("coercion variable as a term: " ++ occ)
  | Just k <- lookupLocal env v = pure (Core.L occ k)
  | Just n <- lookupTop (envTop env) v = pure n
  | Just _ <- nameModule_maybe (varName v) = do
      n <- liftEither env (externalName (varName v))
      referId n v
      pure n
  | isDropped (envTop env) v =
      convError env (occ ++ ": GHC's copy for an imported SPECIALISE (not exported)")
  | otherwise = convError env ("local variable with no binder in scope: " ++ occ)
  where
    occ = varOcc v

-- | A literal (spec 6.1, Literals). Float# and Double# keep GHC's
-- exact Rational.
convertLiteral :: Env -> Literal -> Conv Core.Literal
convertLiteral env lit = case lit of
  LitNumber nt n -> case numType nt of
    Just t
      | ntLow t <= n && n <= ntHigh t -> pure (Core.LitNum (ntRep t) (fromInteger n))
      | otherwise -> convError env (ntName t ++ " literal out of range: " ++ decimal n)
    Nothing
      | n >= 0 -> pure (Core.LitBigNat n)
      | otherwise -> convError env ("BigNat literal out of range: " ++ decimal n)
  LitFloat r -> pure (Core.LitNum Core.RFloat r)
  LitDouble r -> pure (Core.LitNum Core.RDouble r)
  LitChar c -> Core.LitChar <$> codePoint env c
  LitString bs -> pure (Core.LitString bs)
  LitNullAddr -> pure Core.LitNullAddr
  LitLabel fs fod -> pure (Core.LitLabel (unpackFS fs) (convertFod fod))
  LitRubbish {} -> convError env "a rubbish literal (never exported)"

-- | The FunctionOrData of a label.
convertFod :: FunctionOrData -> Core.Fod
convertFod IsFunction = Core.IsFunction
convertFod IsData = Core.IsData

-- | A sized number type: its REP, its name for messages, and the
-- reader's range (int and word are 64-bit).
data NumType = NumType
  { ntRep :: Core.Rep
  , ntName :: String
  , ntLow :: Integer
  , ntHigh :: Integer
  }

-- | The NumType of a LitNumType. Nothing for a bignat.
numType :: LitNumType -> Maybe NumType
numType nt = case nt of
  LitNumBigNat -> Nothing
  LitNumInt -> signed Core.RInt "Int#" 64
  LitNumInt8 -> signed Core.RInt8 "Int8#" 8
  LitNumInt16 -> signed Core.RInt16 "Int16#" 16
  LitNumInt32 -> signed Core.RInt32 "Int32#" 32
  LitNumInt64 -> signed Core.RInt64 "Int64#" 64
  LitNumWord -> unsigned Core.RWord "Word#" 64
  LitNumWord8 -> unsigned Core.RWord8 "Word8#" 8
  LitNumWord16 -> unsigned Core.RWord16 "Word16#" 16
  LitNumWord32 -> unsigned Core.RWord32 "Word32#" 32
  LitNumWord64 -> unsigned Core.RWord64 "Word64#" 64
  where
    signed r name bits =
      Just (NumType r name (negate (pow2 (bits - 1))) (pow2 (bits - 1) - 1))
    unsigned r name bits = Just (NumType r name 0 (pow2 bits - 1))
    pow2 :: Int -> Integer
    pow2 bits = 2 ^ bits
