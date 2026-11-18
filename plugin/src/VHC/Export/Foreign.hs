-- | Foreign declarations (spec 6.1, Expressions and Foreign exports):
-- fcall nodes, the capi targets, and the fexport and fwrapper entries.
module VHC.Export.Foreign
  ( capiTargets
  , convertFCall
  , fexportEntries
  , fwrapperEntries
  ) where

import Control.Monad (foldM)
import Data.List (nub)
import qualified Data.Map.Strict as Map

import GHC.Core
  ( Alt (..)
  , Bind (..)
  , CoreBind
  , CoreExpr
  , Expr (..)
  , flattenBinds
  , maybeUnfoldingTemplate
  )
import GHC.Core.Coercion (coercionLKind, coercionRKind)
import GHC.Core.TyCo.Rep (Coercion, Type, mkForAllTys)
import GHC.Core.Type (splitForAllForAllTyBinders, splitFunTy_maybe)
import GHC.Data.FastString (unpackFS)
import GHC.Types.Basic (FunctionOrData (..))
import GHC.Types.ForeignCall
  ( CCallConv (..)
  , CCallSpec (..)
  , CCallTarget (..)
  , ForeignCall (..)
  , Safety (..)
  )
import GHC.Types.Id (isFCallId_maybe, realIdUnfolding)
import GHC.Types.Literal (Literal (..))
import GHC.Types.Name (isExternalName)
import GHC.Types.Name.Env (NameEnv, lookupNameEnv, mkNameEnv)
import GHC.Types.Var (Var, varName)
import Language.Haskell.Syntax.Decls (CImportSpec (..))

import VHC.Export.Conv
  ( Capi (..)
  , CapiTable
  , Conv
  , Env (envCapi)
  , Result
  , collect
  , convError
  , runConv
  , topEnv
  )
import qualified VHC.Export.Core as Core
import VHC.Export.Names (TopNames, lookupTop, varOcc)
import VHC.Export.Sexp (decimal)
import VHC.Export.Store (Ford (..))
import VHC.Export.Type (convertType)

{- Note [Foreign declarations]

Where GHC's desugarer puts a foreign import (GHC/HsToCore/Foreign/C.hs):
- a ccall or capi import with arguments: the FCallId is in a $wccall
  worker, an Internal top-level binder. The import's binding and its
  StableSystem unfolding call the worker.
- one with no argument: the worker is inlined, so the FCallId is in
  the import's binding and its unfolding.
- a prim import: the FCallId is in the import's binding, no worker.
- an &sym import: no FCallId, a label literal.
- a "wrapper" import: a call of createAdjustor (a ccall FCallId) with
  the stub's label literal.

An fcall's TYPE is the FCallId's own type: closed, unboxed,
state-passing. TARGET and HEADER come from the CCallSpec, except for
capi. For capi, GHC replaces the target by the label of a C stub it
writes, ghc_wrapper:N:..., with ISFUN forced to True. N is a counter
shared with the foreign export names, so it moves when an export is
added. So the plugin never prints that label: TARGET and HEADER come
from the declaration in tcg_fords. capiTargets maps GHC's label to the
declaration, through the import that owns the call: the label of a
capi FCallId in the import's binding, in its unfolding template, or in
an Internal top-level binder these name (the worker). Not by C name:
two imports of one C function get two labels. An import that GHC
dropped (not exported, unused) has no binding, and no call either.

fexport: NAME is GHC's $fstable binder (fd_name), which applies the
user's function at the export's type. TYPE is the right-hand side of
fd_e_ext, as dsCFExport uses it: GHC's normaliseFfiType of the
declared type.

fwrapper: STRING is the one function label in the import's binding,
GHC's zEncode(moduleStableString ++ "$" ++ name), so no unique. TYPE is
the argument of the left-hand side of fd_i_ext (ft in
ft -> IO (FunPtr ft)), under its foralls. A wrapper import GHC dropped
has no entry.

Order: tcg_fords's, which is GHC's. For each declaration group, its
exports in source order, then its imports, last first.
-}

-- | GHC's capi labels to their declarations (Note [Foreign
-- declarations]).
capiTargets :: [Ford] -> [CoreBind] -> Either String CapiTable
capiTargets fords binds = foldM add Map.empty capis
  where
    capis =
      [ (i, Capi (unpackFS cname) isFun (fmap unpackFS mh))
      | FordImport {foId = i, foConv = CApiConv, foHeader = mh, foSpec = spec} <- fords
      , CFunction (StaticTarget _ cname _ isFun) <- [spec]
      ]
    pairs = flattenBinds binds
    top = mkNameEnv [(varName v, (v, rhs)) | (v, rhs) <- pairs]
    internal =
      mkNameEnv [(varName v, rhs) | (v, rhs) <- pairs, not (isExternalName (varName v))]
    add table (i, capi) = case lookupNameEnv top (varName i) of
      Nothing -> Right table
      Just (v, rhs) -> case nub (concatMap capiLabels (owned v rhs)) of
        [label]
          | Map.member label table ->
              Left (varOcc i ++ ": internal: its capi call belongs to another import too")
          | otherwise -> Right (Map.insert label capi table)
        labels ->
          Left
            ( varOcc i ++ ": internal: a capi import with "
                ++ decimal (toInteger (length labels))
                ++ " capi calls, not one"
            )
    -- The binding, the unfolding, and the Internal binders they name.
    owned v rhs = own ++ [e | Var w <- concatMap leaves own, Just e <- [inner w]]
      where
        own = rhs : maybe [] pure (maybeUnfoldingTemplate (realIdUnfolding v))
    inner w = lookupNameEnv internal (varName w)
    capiLabels e =
      [ unpackFS label
      | Var w <- leaves e
      , Just (CCall (CCallSpec (StaticTarget _ label _ _) CApiConv _)) <-
          [isFCallId_maybe w]
      ]

-- | The Var and Lit leaves of an expression, in no fixed order. Not
-- exprFreeVars: it skips GlobalIds, and an FCallId is one.
leaves :: CoreExpr -> [CoreExpr]
leaves ex = case ex of
  Var _ -> [ex]
  Lit _ -> [ex]
  App f a -> leaves f ++ leaves a
  Lam _ b -> leaves b
  Let (NonRec _ r) b -> leaves r ++ leaves b
  Let (Rec prs) b -> concatMap (leaves . snd) prs ++ leaves b
  Case s _ _ alts -> leaves s ++ concat [leaves r | Alt _ _ r <- alts]
  Cast e _ -> leaves e
  Tick _ e -> leaves e
  Type _ -> []
  Coercion _ -> []

-- | An fcall: an occurrence of an FCallId of type ty (Note [Foreign
-- declarations]).
convertFCall :: Env -> ForeignCall -> Type -> Conv Core.Expr
convertFCall env (CCall (CCallSpec target cc safety)) ty = do
  conv <- case cc of
    CCallConv -> pure Core.ConvCCall
    StdCallConv -> pure Core.ConvCCall
    CApiConv -> pure Core.ConvCApi
    PrimCallConv -> pure Core.ConvPrim
    JavaScriptCallConv -> convError env "a javascript foreign call is not supported"
  (tgt, header) <- case (cc, target) of
    (CApiConv, StaticTarget _ label _ _) ->
      case Map.lookup (unpackFS label) (envCapi env) of
        Just c -> pure (Core.Static (capiName c) (capiIsFun c), capiHeader c)
        -- Rules and specs get topEnv's empty table: a capi call can't
        -- be there.
        Nothing -> convError env "internal: a capi call that belongs to no foreign import"
    (_, StaticTarget _ label _ isFun) ->
      pure (Core.Static (unpackFS label) isFun, Nothing)
    (_, DynamicTarget) -> pure (Core.Dynamic, Nothing)
  Core.FCall conv (convertSafety safety) tgt header <$> convertType env ty

-- | SAFETY.
convertSafety :: Safety -> Core.Safety
convertSafety PlaySafe = Core.Safe
convertSafety PlayInterruptible = Core.Interruptible
convertSafety PlayRisky = Core.Unsafe

-- | CONV of an fexport or fwrapper: ccall or capi. what says which
-- one, for messages.
declConv :: String -> String -> CCallConv -> Either String Core.CallConv
declConv who what cc = case cc of
  CCallConv -> Right Core.ConvCCall
  StdCallConv -> Right Core.ConvCCall
  CApiConv -> Right Core.ConvCApi
  PrimCallConv -> Left (who ++ ": a prim " ++ what ++ " is not supported")
  JavaScriptCallConv -> Left (who ++ ": a javascript " ++ what ++ " is not supported")

-- | The fexport entries, in tcg_fords order (Note [Foreign
-- declarations]).
fexportEntries :: TopNames -> [Ford] -> Either String (Result [Core.FExport])
fexportEntries top fords =
  collect <$> sequence
    [ fexport i co (unpackFS cname) cc
    | FordExport {foId = i, foCo = co, foCName = cname, foConv = cc} <- fords
    ]
  where
    fexport i co cname cc = do
      let who = "foreign export \"" ++ cname ++ "\""
      n <- maybe (Left (who ++ ": internal: its binding is not in the module")) Right $
        lookupTop top i
      conv <- declConv who "foreign export" cc
      runConv $ do
        t <- convertType (topEnv top who) (coercionRKind co)
        pure (Core.FExport n t cname conv)

-- | The fwrapper entries, in tcg_fords order, for the wrapper imports
-- whose binding is in binds (Note [Foreign declarations]).
fwrapperEntries ::
  TopNames -> [CoreBind] -> [Ford] -> Either String (Result [Core.FWrapper])
fwrapperEntries top binds fords =
  collect <$> sequence
    [ fwrapper i co cc rhs
    | FordImport {foId = i, foCo = co, foConv = cc, foSpec = CWrapper} <- fords
    , Just rhs <- [lookupNameEnv rhss (varName i)]
    ]
  where
    rhss :: NameEnv CoreExpr
    rhss = mkNameEnv [(varName v, rhs) | (v, rhs) <- flattenBinds binds]
    fwrapper ::
      Var -> Coercion -> CCallConv -> CoreExpr -> Either String (Result Core.FWrapper)
    fwrapper i co cc rhs = do
      let who = varOcc i
      label <- case nub [unpackFS s | Lit (LitLabel s IsFunction) <- leaves rhs] of
        [s] -> Right s
        ls ->
          Left
            ( who ++ ": internal: a \"wrapper\" import's binding has "
                ++ decimal (toInteger (length ls))
                ++ " labels, not one"
            )
      let (bndrs, rho) = splitForAllForAllTyBinders (coercionLKind co)
      arg <- case splitFunTy_maybe rho of
        Just (_, _, a, _) -> Right (mkForAllTys bndrs a)
        Nothing ->
          Left (who ++ ": internal: a \"wrapper\" import's type is not a function")
      conv <- declConv who "wrapper import" cc
      runConv $ do
        t <- convertType (topEnv top who) arg
        pure (Core.FWrapper label t conv)
