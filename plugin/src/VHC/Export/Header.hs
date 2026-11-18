-- | GHC's view of a module to the mirror's header (spec 6.1, Header).
module VHC.Export.Header
  ( moduleHeader
  , headerFlags
  , headerFlagNames
  , headerDeps
  , headerExports
  ) where

import Control.Monad (when)
import Data.List (groupBy, nubBy, sort, sortOn)
import qualified Data.Set as Set

import GHC.Driver.DynFlags (DynFlags (llvmOptLevel), gopt)
import GHC.Driver.Session (FlagSpec (flagSpecFlag, flagSpecName), fFlags)
import GHC.Types.Avail (availNames)
import GHC.Types.Name (Name, nameOccName)
import GHC.Types.Name.Occurrence
  ( isDataConNameSpace
  , isFieldNameSpace
  , isTcClsNameSpace
  , isTvNameSpace
  , isVarNameSpace
  , occNameSpace
  , occNameString
  )
import GHC.Unit.Module.ModGuts (ModGuts (mg_exports, mg_module))

import VHC.Export.Core (Dep (..), Export (..), Flags (..), Header (..), Ns (..))
import qualified VHC.Export.Core as Core
import VHC.Export.Names (externalName, moduleKey)
import VHC.Export.Store (TcInfo (tcImports))

{- Note [The optimization level]

LEVEL is the -O level after the module's OPTIONS_GHC pragmas (D113).
GHC 9.14.1's DynFlags has no optLevel field. Every -O, -ON and -Onot
goes through updOptLevelChanged (GHC.Driver.Session), which sets
llvmOptLevel to the level clamped to 0..2 (so -O3 gives 2). Nothing
else writes that field, and it starts at 0. So llvmOptLevel is the
level. The DynFlags are the ones CoreM sees, which already have the
module's pragmas applied.
-}

-- | The header of a module. EXTERNALS is #f: externals are not
-- written yet.
moduleHeader :: DynFlags -> TcInfo -> ModGuts -> Either String Header
moduleHeader dflags info guts = do
  flags <- headerFlags dflags
  exports <- headerExports guts
  let (unit, name) = moduleKey (mg_module guts)
  pure
    Header
      { hdrUnit = unit
      , hdrModule = name
      , hdrFlags = flags
      , hdrDeps = headerDeps info
      , hdrExports = exports
      , hdrExternals = False
      }

-- | The flags of spec 1.2's first two classes, without the -f. The
-- header has each of them, on or off.
headerFlagNames :: [String]
headerFlagNames =
  [ -- Class 1: changes semantics or data representation.
    "enable-rewrite-rules"
  , "expose-all-unfoldings"
  , "ignore-asserts"
  , "ignore-interface-pragmas"
  , "omit-interface-pragmas"
  , "pedantic-bottoms"
  , "unbox-small-strict-fields"
  , "unbox-strict-fields"
  , -- Class 2: switches a pass we have.
    "cross-module-specialise"
  , "specialise"
  , "specialise-aggressively"
  , "strictness"
  , "worker-wrapper"
  ]

-- | LEVEL (Note [The optimization level]), and the flags that are on
-- and off, as -fNAME, sorted by code point. Names go to flags through
-- GHC's fFlags, never back: some flags have two names (specialise and
-- specialize).
headerFlags :: DynFlags -> Either String Flags
headerFlags dflags = do
  let level = llvmOptLevel dflags
  when (level < 0 || level > 2) $
    Left "the optimization level (llvmOptLevel) is not in 0..2"
  states <- traverse state headerFlagNames
  pure
    Flags
      { flagsLevel = level
      , flagsOn = sort [f | (f, True) <- states]
      , flagsOff = sort [f | (f, False) <- states]
      }
  where
    state n = case [flagSpecFlag s | s <- fFlags, flagSpecName s == n] of
      (f : _) -> Right ("-f" ++ n, gopt f dflags)
      [] -> Left ("-f" ++ n ++ " is not in GHC's fFlags")

-- | The DEPs: the directly imported modules, sorted by (unit, module).
-- The set drops a key that two modules share (only Backpack can do
-- that).
headerDeps :: TcInfo -> [Dep]
headerDeps info =
  [Dep unit name | (unit, name) <- Set.toAscList keys]
  where
    keys = Set.fromList (map moduleKey (tcImports info))

-- | The EXPORTs: one per distinct Name of mg_exports, sorted by (unit,
-- module, occ, ns). A Name can be there twice: a pattern synonym
-- exported as T(P) and as pattern P. Two different Names with one key
-- are an error: two record fields with one label (DuplicateRecordFields),
-- which the format can't tell apart.
headerExports :: ModGuts -> Either String [Export]
headerExports guts = do
  keyed <- traverse export (concatMap availNames (mg_exports guts))
  let groups = groupBy (\a b -> key a == key b) (sortOn key keyed)
  traverse single (map (nubBy (\a b -> gname a == gname b)) groups)
  where
    key (k, _, _) = k
    gname (_, n, _) = n
    export n = do
      ns <- exportNs n
      e <- externalName n
      case e of
        Core.E unit name occ -> pure ((unit, name, occ, ns), n, Export ns e)
        Core.L occ _ -> Left ("internal: export with a local name: " ++ occ)
    single [(_, _, x)] = Right x
    single (((unit, name, occ, _), _, _) : _) =
      Left
        ( "two exports with the same key: "
            ++ unit ++ " " ++ name ++ " " ++ occ
            ++ " (two record fields with one name are not supported yet)"
        )
    single [] = Left "empty export group"

-- | The NS of an exported name, from its occ's namespace. A field is
-- checked first: isVarNameSpace is true for fields and tyvars too.
exportNs :: Name -> Either String Ns
exportNs n
  | isFieldNameSpace ns = Right NsField
  | isDataConNameSpace ns = Right NsData
  | isTcClsNameSpace ns = Right NsTc
  | isTvNameSpace ns = Left ("exported type variable: " ++ occ)
  | isVarNameSpace ns = Right NsVar
  | otherwise = Left ("export in an unknown namespace: " ++ occ)
  where
    ns = occNameSpace (nameOccName n)
    occ = occNameString (nameOccName n)
