-- | GHC's bindings and expressions to the mirror (spec 6.1, Binders,
-- Expressions, Literals).
module VHC.Export.Expr
  ( convertBinds
  ) where

import Control.Monad (when)

import GHC.Core
  ( Alt (..)
  , AltCon (..)
  , Bind (..)
  , CoreBind
  , CoreExpr
  , Expr (..)
  , collectArgs
  , collectBinders
  , isStableUnfolding
  )
import GHC.Core.DataCon (dataConName)
import GHC.Core.FVs (exprFreeVars)
import GHC.Core.Subst (Subst, extendCvSubst, extendTvSubst, mkEmptySubst, substExpr)
import GHC.Core.TyCo.FVs (tyCoVarsOfCo, tyCoVarsOfType)
import GHC.Core.Utils (stripTicksE)
import GHC.Data.FastString (unpackFS)
import GHC.Types.Basic
  ( Activation (..)
  , FunctionOrData (..)
  , InlinePragma (..)
  , InlineSpec (..)
  , RuleMatchInfo (..)
  )
import GHC.Types.Id
  ( idHasRules
  , idInlinePragma
  , idType
  , isFCallId
  , isJoinId
  , realIdUnfolding
  )
import GHC.Types.Literal (LitNumType (..), Literal (..))
import GHC.Types.Name (nameModule_maybe)
import GHC.Types.Var (Var, isCoVar, isTyVar, varName)
import GHC.Types.Var.Env (mkInScopeSet)
import GHC.Types.Var.Set (VarSet, unionVarSet)

import VHC.Export.Conv
  ( Conv
  , Env (envTop)
  , bind
  , convError
  , countJoin
  , freshKey
  , liftEither
  , lookupLocal
  , runConv
  , topEnv
  )
import qualified VHC.Export.Core as Core
import VHC.Export.Names (TopNames, externalName, lookupTop, varOcc)
import VHC.Export.Rep (repOfType)
import VHC.Export.Sexp (decimal)
import VHC.Export.Type (codePoint, convertCo, convertTyCoBndr, convertType)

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

{- Note [INFO in S03]

INFO is #f for a binder with no facts. S04.T03 adds the rest. Until
then a binder with a user pragma (INLINE, INLINABLE, NOINLINE,
OPAQUE), a stable unfolding or rules is a plugin error: no silent
drop.

One pragma is printed already: GHC's neverInlinePragma. It has no
user pragma, is never active, has no arity and is funlike. Any binder
with exactly this pragma prints
(info (pragma nopragma never #f funlike) nounf). Typeable's $krep
binders are the known case. Any other pragma is an error.

VanillaSrc unfoldings, arity, occurrence info, one-shot, demand and
CPR are not exported (spec 6.1, Binders): they cause no error.
-}

{- Note [Ticks and type lets]

Ticks are removed from the whole right-hand side before it is
converted (D162, spec 6.1 Expressions). So app and lam flatten across
a removed tick: \x -> <tick> \y -> e prints (lam (x y) e). None of
GHC's ticks changes what a program computes. SCC and HPC ticks need
-prof or -fhpc (the driver rejects them, D94). Breakpoints are GHCi
only. Source notes (-g, accepted and ignored) are debug info.
Unfolding templates and rule right-hand sides, once exported, must go
through dropTicks too.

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
our pass. So this code is defensive. substExpr panics (a GHC panic,
not ours) if a var in a local binder's IdInfo is out of scope; local
stable unfoldings and rules are plugin errors anyway.
-}

{- Note [Join points demoted]

Desugared Core has join points. The desugarer ends with the simple
optimiser (simpleOptPgm), and its joinPointBinding_maybe
(GHC/Core/SimpleOpt.hs) turns a tail-called let into a join point.
It marks rec groups too (joinPointBindings_maybe), and nullary lets.
Our Core has no join construct (D91, spec 7.3). So a join binder
prints as an ordinary nonrec or rec binder, and a jump as an ordinary
app or var. There is nothing to do but count them: idBndr counts each
join binder, for the verbose option. Lowering finds join points again.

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

-- | Removes every tick (Note [Ticks and type lets]).
dropTicks :: CoreExpr -> CoreExpr
dropTicks = stripTicksE (const True)

-- | The bindings section: one entry per binding of mg_binds, in order.
-- Also returns the number of join points demoted in the module.
convertBinds :: TopNames -> [CoreBind] -> Either String ([Core.Bind], Int)
convertBinds top binds = do
  rs <- traverse (convertBind top) binds
  pure (map fst rs, sum (map snd rs))

-- | One top-level binding and its join count. Keys start at 0 per
-- entry.
convertBind :: TopNames -> CoreBind -> Either String (Core.Bind, Int)
convertBind top (NonRec v rhs) = do
  occ <- topOcc top v
  runConv $ do
    let env = topEnv top occ
    b <- topBndr env v
    Core.NonRec b <$> convertExpr env (dropTicks rhs)
convertBind top (Rec prs) = do
  occs <- traverse (topOcc top . fst) prs
  runConv $
    Core.Rec <$> sequence
      [ do
          let env = topEnv top occ
          b <- topBndr env v
          Core.Def b <$> convertExpr env (dropTicks rhs)
      | ((v, rhs), occ) <- zip prs occs
      ]

-- | The final occ of a top-level binder, for messages.
topOcc :: TopNames -> Var -> Either String String
topOcc top v = case lookupTop top v of
  Just (Core.E _ _ occ) -> Right occ
  _ -> Left ("internal: top-level binder with no name: " ++ varOcc v)

-- | A top-level binder: its e name, type, rep and INFO.
topBndr :: Env -> Var -> Conv Core.Bndr
topBndr env v = case lookupTop (envTop env) v of
  Just n -> idBndr env n v
  Nothing -> convError env ("internal: top-level binder with no name: " ++ varOcc v)

-- | An id binder with the given name. Messages name a local binder
-- after the top-level one ("TOP: LOCAL: …"); a top-level binder is
-- named once, by convError. A join binder is counted
-- (Note [Join points demoted]).
idBndr :: Env -> Core.Name -> Var -> Conv Core.Bndr
idBndr env n v = do
  when (isJoinId v) countJoin
  t <- convertType env (idType v)
  rep <- either failBndr pure (repOfType (idType v))
  info <- convertInfo failBndr v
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

-- | INFO (Note [INFO in S03]). The user pragma check comes first: an
-- INLINE also gives a stable unfolding. failBndr names the binder.
convertInfo :: (String -> Conv (Maybe Core.Info)) -> Var -> Conv (Maybe Core.Info)
convertInfo failBndr v
  -- M1/S04.T03 exports pragmas, stable unfoldings and rules.
  | not (noUserPragma (inl_inline prag)) =
      notYet "an INLINE/INLINABLE/NOINLINE/OPAQUE pragma" "is"
  | isStableUnfolding (realIdUnfolding v) = notYet "a stable unfolding" "is"
  | idHasRules v = notYet "RULES" "are"
  | otherwise = case (inl_act prag, inl_sat prag, inl_rule prag) of
      (AlwaysActive, Nothing, FunLike) -> pure Nothing
      (NeverActive, Nothing, FunLike) -> pure (Just (Core.Info (Just never) Core.NoUnf))
      _ -> notYet "a GHC-made inline pragma" "is"
  where
    prag = idInlinePragma v
    noUserPragma NoUserInlinePrag = True
    noUserPragma _ = False
    never = Core.Pragma Core.SNoPragma Core.Never Nothing Core.FunLike
    notYet what verb = failBndr (what ++ " " ++ verb ++ " not exported yet")

-- | An expression. Type and Coercion only appear as arguments.
convertExpr :: Env -> CoreExpr -> Conv Core.Expr
convertExpr env ex = case ex of
  Var v -> Core.Var <$> convertVar env v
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
  Coercion {} -> convError env "a coercion outside an argument position"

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

-- | An argument of an app: a type, a coercion or an expression.
convertArg :: Env -> CoreExpr -> Conv Core.Expr
convertArg env (Type t) = Core.TyArg <$> convertType env t
convertArg env (Coercion co) = Core.CoArg <$> convertCo env co
convertArg env e = convertExpr env e

-- | An alternative: its binders left to right over the right-hand side.
convertAlt :: Env -> Alt Var -> Conv Core.Alt
convertAlt env (Alt con vs rhs) = do
  con' <- case con of
    DataAlt dc -> Core.ACon <$> liftEither env (externalName (dataConName dc))
    LitAlt l -> Core.ALit <$> convertLiteral env l
    DEFAULT -> pure Core.Default
  (env', bs) <- convertBndrs env vs
  Core.Alt con' bs <$> convertExpr env' rhs

-- | A variable occurrence: a local in scope, a top-level binder of
-- this module, or an imported (or implicit) name.
convertVar :: Env -> Var -> Conv Core.Name
convertVar env v
  | isTyVar v = convError env ("internal: type variable as a term: " ++ occ)
  | isCoVar v = convError env ("coercion variable as a term: " ++ occ)
  -- M1/S04.T05: foreign calls.
  | isFCallId v = convError env "foreign calls are not exported yet"
  | Just k <- lookupLocal env v = pure (Core.L occ k)
  | Just n <- lookupTop (envTop env) v = pure n
  | Just _ <- nameModule_maybe (varName v) = liftEither env (externalName (varName v))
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
