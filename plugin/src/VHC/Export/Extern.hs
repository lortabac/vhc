-- | The externals section (spec 6.1, Externals; D167): the extids and
-- extdecls of a module, and the check of its own references.
module VHC.Export.Extern
  ( externals
  ) where

import Control.Monad (foldM)
import Data.Foldable (traverse_)
import qualified Data.Map.Strict as Map
import qualified Data.Set as Set

import GHC.Core.DataCon (dataConTyCon)
import GHC.Core.TyCon (TyCon, isUnboxedSumTyCon, isUnboxedTupleTyCon)
import GHC.Types.Id (idType)
import GHC.Types.Id.Info (IdDetails (..))
import GHC.Types.Var (Id, idDetails)

import VHC.Export.Conv (Refs (..), Result (..), runConv, topEnv)
import qualified VHC.Export.Core as Core
import VHC.Export.Decl (convertExtTyCon, declName)
import VHC.Export.Names (Key3, emptyTopNames)
import VHC.Export.Rep (repOfType)
import VHC.Export.Type (convertType, referConTyCon)

{- Note [Externals]

With the externals option the file holds what Lint 1 needs to know
about other modules (spec 6.1, Externals; D167).

References are recorded during the conversion (Refs in
VHC.Export.Conv), so they are exactly what gets printed:
- the Id of a var that is not local and not a top-level binder;
- the tycon of every tcon, and the tycon that holds a tprom's
  constructor;
- the tycon of an acon's constructor and of a dfun's;
- an axiom's tycon;
- for an acon of an unboxed tuple or sum, the constructor's worker:
  Lint 1 counts the binders by the worker's type, even when the worker
  is never a var.
Not recorded: what a declaration prints about itself (its NAME, a
CON's NAME, WORKER and WRAPPER, a newtype's AXIOM), a rule's HEAD and
a spec's HEAD. An FCallId is never a var.

extid: one per recorded Id of another module, and one per unboxed
worker, even of this module (only GHC.Internal.Types has those). TYPE
is idType with synonyms expanded, REP is its rep, IDKIND comes from
the IdDetails (idKind).

extdecl: the least set of tycons and axioms of other modules closed
under naming. The seeds are the recorded tycons of every entry and of
every extid's TYPE, and the tycon of each worker extid. Each extdecl
then adds what it names, and a newtype or closed family adds its
axiom. The closed-family axiom is more than Lint 1 needs: the spec
promises it. Never added unless something names them: instances,
dfuns, associated families, instance axioms, data-instance tycons,
default methods and selectors. A tycon seen through an hs-boot file
is an abstract (Note [Abstract tycons] in VHC.Export.Decl).

Both are Maps keyed by the printed e name, so the order is (unit,
module, occ) and no Unique gets in. Tycons and axioms share one Map.

The own references are checked with or without the option. An Id must
be the WORKER of a CON of this module or an unboxed worker. A tycon
must be the NAME of a declaration of this module. Top-level binders
(implicit ones too) never get here: lookupTop finds them.
-}

-- | The extids and extdecls of a module (Note [Externals]). The
-- arguments: the module's (unit, module), whether to make them (the
-- externals option), the module's declarations (no axioms) and what
-- all the entries refer to. The own check runs either way.
externals ::
  (String, String) ->
  Bool ->
  [Core.Decl] ->
  Refs ->
  Either String ([Core.ExtId], [Core.Decl])
externals this withExt decls refs = do
  traverse_ checkOwnId (Map.toList ownIds)
  traverse_ checkOwnTyCon (filter isOwn (Map.keys (refTyCons refs)))
  if not withExt
    then pure ([], [])
    else do
      let extIds = Map.union otherIds (Map.filter isUnboxedWorker ownIds)
      ids <- traverse extId (Map.toList extIds)
      ds <- closure (refTyCons refs <> foldMap (refTyCons . snd) ids)
      pure (map fst ids, ds)
  where
    isOwn (u, m, _) = (u, m) == this
    (ownIds, otherIds) = Map.partitionWithKey (\k _ -> isOwn k) (refIds refs)
    ownNames = Set.fromList [k | d <- decls, Just k <- [nameKey (declName d)]]
    ownWorkers = Set.fromList [k | d <- decls, w <- workers d, Just k <- [nameKey w]]
    checkOwnId (k@(_, _, occ), v)
      | Set.member k ownWorkers || isUnboxedWorker v = Right ()
      | otherwise =
          Left (occ ++ ": a reference to a binder of this module that no entry defines")
    checkOwnTyCon k@(_, _, occ)
      | Set.member k ownNames = Right ()
      | otherwise =
          Left
            ( occ
                ++ ": a reference to a type constructor of this module"
                ++ " that no declaration defines"
            )
    -- Worklist: the smallest key first, so the walk is deterministic.
    closure = go Map.empty
      where
        go done pending = case Map.minViewWithKey pending of
          Nothing -> Right (Map.elems done)
          Just ((k, tc), rest)
            | isOwn k -> checkOwnTyCon k >> go done rest
            | Map.member k done -> go done rest
            | otherwise -> do
                (d, axs, r) <- extDecl k tc
                done' <- foldM add done (d : axs)
                let fresh k' _ = Map.notMember k' done'
                go done' (Map.union rest (Map.filterWithKey fresh (refTyCons r)))
        add m d = case nameKey (declName d) of
          Just k@(_, _, occ)
            | Map.member k m -> Left (occ ++ ": internal: an extdecl printed twice")
            | otherwise -> Right (Map.insert k d m)
          Nothing -> Left "internal: an extdecl with a local name"

-- | An extdecl's declaration, axioms and refs. Decl's messages name
-- the tycon, so this adds its module.
extDecl :: Key3 -> TyCon -> Either String (Core.Decl, [Core.Decl], Refs)
extDecl (_, m, _) tc = prefix ("extdecl of " ++ m) (convertExtTyCon tc)

-- | An extid and what its TYPE refers to; for a worker, its tycon too.
extId :: (Key3, Id) -> Either String (Core.ExtId, Refs)
extId ((u, m, occ), v) = do
  kind <- idKind who v
  rep <- prefix who (repOfType (idType v))
  r <- runConv $ do
    let env = topEnv emptyTopNames who
    case idDetails v of
      DataConWorkId dc -> referConTyCon env dc
      _ -> pure ()
    convertType env (idType v)
  pure (Core.ExtId (Core.E u m occ) (resValue r) rep kind, resRefs r)
  where
    who = "extid " ++ m ++ "." ++ occ

-- | Puts "who: " in front of an error.
prefix :: String -> Either String a -> Either String a
prefix who = either (\msg -> Left (who ++ ": " ++ msg)) Right

-- | IDKIND (spec 6.1, Externals). An FCallId is printed as an fcall,
-- and covars and join points are never global, so those are internal
-- errors. Our pass runs before worker/wrapper, so a worker-like Id
-- can't be referenced.
idKind :: String -> Id -> Either String Core.IdKind
idKind who v = case idDetails v of
  DataConWorkId _ -> Right Core.Worker
  PrimOpId {} -> Right Core.PrimOp
  ClassOpId {} -> Right Core.ClassOp
  VanillaId -> Right Core.Vanilla
  RecSelId {} -> Right Core.Vanilla
  DataConWrapId _ -> Right Core.Vanilla
  DFunId _ -> Right Core.Vanilla
  RepPolyId {} -> Right Core.Vanilla
  FCallId _ -> Left (who ++ ": internal: a foreign call Id (printed as an fcall)")
  CoVarId -> Left (who ++ ": internal: a coercion variable")
  JoinId {} -> Left (who ++ ": internal: a join point")
  TickBoxOpId _ -> Left (who ++ ": an HPC tick box Id is not exported")
  WorkerLikeId _ -> Left (who ++ ": a worker-like Id is not exported")

-- | Is it the worker of an unboxed tuple or sum constructor?
isUnboxedWorker :: Id -> Bool
isUnboxedWorker v = case idDetails v of
  DataConWorkId dc -> unboxed (dataConTyCon dc)
  _ -> False
  where
    unboxed tc = isUnboxedTupleTyCon tc || isUnboxedSumTyCon tc

-- | The WORKERs of a declaration's constructors.
workers :: Core.Decl -> [Core.Name]
workers d = case d of
  Core.Data _ _ _ cons -> map worker cons
  Core.Newtype _ _ _ con _ -> [worker con]
  Core.Class _ _ _ _ con _ -> [worker con]
  _ -> []
  where
    worker (Core.Con _ _ _ _ _ _ w _ _) = w

-- | The key of an e name.
nameKey :: Core.Name -> Maybe Key3
nameKey (Core.E u m occ) = Just (u, m, occ)
nameKey (Core.L {}) = Nothing
