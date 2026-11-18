-- | GHC names to the strings of the format.
module VHC.Export.Names
  ( moduleKey
  , occString
  , nameOcc
  , externalName
  , Key3
  , varOcc
  , TopNames
  , topNames
  , emptyTopNames
  , lookupTop
  , isDropped
  , specCopyNames
  ) where

import Control.Monad (foldM_)
import Data.List (mapAccumL)
import Data.Set (Set)
import qualified Data.Set as Set

import GHC.Builtin.Names (rOOT_MAIN)
import GHC.Core (CoreBind, bindersOfBinds)
import GHC.Data.FastString (unpackFS)
import GHC.Types.Name (Name, isExternalName, nameModule_maybe, nameOccName)
import GHC.Types.Name.Occurrence (OccName, isFieldOcc, occNameMangledFS, occNameString)
import GHC.Types.Var (Var, varName)
import GHC.Types.Var.Env (VarEnv, emptyVarEnv, extendVarEnv, lookupVarEnv)
import GHC.Types.Var.Set (VarSet, elemVarSet, emptyVarSet)
import GHC.Unit.Types (GenModule (moduleName, moduleUnit), Module, unitString)
import Language.Haskell.Syntax.Module.Name (moduleNameString)

import qualified VHC.Export.Core as Core
import VHC.Export.Sexp (decimal)

-- | The unit id and module name of a module, as GHC's unitString and
-- the dotted name. The header, the DEPs, e names, the file path and
-- the typecheck store all use it.
moduleKey :: Module -> (String, String)
moduleKey m = (unitString (moduleUnit m), moduleNameString (moduleName m))

{- Note [Field names]

With DuplicateRecordFields two fields of one module can have the same
label, and with NoFieldSelectors a field can have the label of a
function. The plain occ would give both one e name. So a field's OCC
is GHC's mangled one, $fld:PARENT:LABEL, with PARENT the first
constructor of the type (or the pattern synonym). GHC uses the same
string for the linker symbol (GHC/Types/Name.hs:709). It depends only
on the Name, so an importing module gets the same one (D164). Other
occs are kept as they are.

Only e names get it. A local binder keeps the plain label: GHC names
the binders of a record update after the fields, and an l name needs
no help to be unique.
-}

-- | The OCC of an occ name (Note [Field names]).
occString :: OccName -> String
occString o
  | isFieldOcc o = unpackFS (occNameMangledFS o)
  | otherwise = occNameString o

-- | The OCC of a Name (Note [Field names]).
nameOcc :: Name -> String
nameOcc = occString . nameOccName

-- | (e UNIT MODULE OCC) of a Name with a module. An Internal name has
-- none: an error.
externalName :: Name -> Either String Core.Name
externalName n = case nameModule_maybe n of
  Just m -> let (unit, name) = moduleKey m in Right (Core.E unit name occ)
  Nothing -> Left ("name with no module: " ++ occ)
  where
    occ = nameOcc n

-- | An e name as (unit, module, occ). As a Map key it sorts as the
-- spec wants: String order is code-point order.
type Key3 = (String, String, String)

-- | The occ of a local variable, plain (Note [Field names]).
varOcc :: Var -> String
varOcc = occNameString . nameOccName . varName

-- | The e names of the module's top-level binders, the occs they take,
-- and GHC's copies for imported SPECIALISE pragmas, which are not
-- exported (Note [Specialisation requests] in VHC.Export.Expr). Lookup
-- only: never iterated, so their order can't reach the output.
data TopNames = TopNames
  { tnEnv :: VarEnv Core.Name
  , tnTaken :: Set String
  , tnDropped :: VarSet
  }

-- | No top-level names: for a conversion that never looks up a term
-- variable, such as a type declaration's.
emptyTopNames :: TopNames
emptyTopNames = TopNames emptyVarEnv Set.empty emptyVarSet

-- | The e name of a top-level binder of this module.
lookupTop :: TopNames -> Var -> Maybe Core.Name
lookupTop top = lookupVarEnv (tnEnv top)

-- | Is it one of GHC's copies left out of the export?
isDropped :: TopNames -> Var -> Bool
isDropped top v = elemVarSet v (tnDropped top)

-- | The top-level names (spec 6.1, Names). External binders, the
-- implicit bindings' ones included, keep their Name's module (the own
-- one, or GHC's :Main for the root main).
-- Two of them with one e name are an error. Then each Internal binder,
-- in mg_binds order, keeps its occ if it is free, else gets the first
-- free occ_1, occ_2, … The dropped binders are not in binds.
topNames :: Module -> VarSet -> [CoreBind] -> Either String TopNames
topNames this dropped binds = do
  ext <- traverse external exts
  foldM_ distinct Set.empty (map snd ext)
  let taken0 = Set.fromList [occ | (_, Core.E _ _ occ) <- ext]
      (taken, env) = foldl internal (taken0, foldl add emptyVarEnv ext) ints
  pure (TopNames env taken dropped)
  where
    vars = bindersOfBinds binds
    exts = filter (isExternalName . varName) vars
    ints = filter (not . isExternalName . varName) vars
    (unit, name) = moduleKey this
    add env (v, n) = extendVarEnv env v n
    external v = case nameModule_maybe (varName v) of
      Just m
        | m == this || m == rOOT_MAIN -> do
            n <- externalName (varName v)
            pure (v, n)
      _ -> Left ("top-level binder of another module: " ++ varOcc v)
    -- Keyed by the whole e name: :Main.main and Main.main differ.
    distinct seen (Core.E u m occ)
      | Set.member (u, m, occ) seen = Left ("two top-level binders named " ++ occ)
      | otherwise = Right (Set.insert (u, m, occ) seen)
    distinct _ (Core.L occ _) =
      Left ("internal: top-level binder with a local name: " ++ occ)
    internal (taken, env) v =
      (Set.insert occ' taken, extendVarEnv env v (Core.E unit name occ'))
      where
        occ' = freeOcc taken (nameOcc (varName v))

-- | The NAMEs of the spec requests, one per imported function in
-- order: $s++OCC in this module, after every top-level occ is taken,
-- with the _N rule, so two on f give $sf and $sf_1.
specCopyNames :: Module -> TopNames -> [Var] -> [Core.Name]
specCopyNames this top = snd . mapAccumL copy (tnTaken top)
  where
    (unit, name) = moduleKey this
    copy taken fn = (Set.insert occ taken, Core.E unit name occ)
      where
        occ = freeOcc taken ("$s" ++ nameOcc (varName fn))

-- | occ if it is not taken, else the first free occ_1, occ_2, …
freeOcc :: Set String -> String -> String
freeOcc taken occ
  | Set.notMember occ taken = occ
  | otherwise = go 1
  where
    go i
      | Set.notMember cand taken = cand
      | otherwise = go (i + 1)
      where
        cand = occ ++ "_" ++ decimal i
