-- | GHC names to the strings of the format.
module VHC.Export.Names
  ( moduleKey
  , externalName
  , varOcc
  , TopNames
  , topNames
  , lookupTop
  ) where

import Data.Set (Set)
import qualified Data.Set as Set

import GHC.Builtin.Names (rOOT_MAIN)
import GHC.Core (CoreBind, bindersOfBinds)
import GHC.Types.Name (Name, isExternalName, nameModule_maybe, nameOccName)
import GHC.Types.Name.Occurrence (occNameString)
import GHC.Types.Var (Var, varName)
import GHC.Types.Var.Env (VarEnv, emptyVarEnv, extendVarEnv, lookupVarEnv)
import GHC.Unit.Types (GenModule (moduleName, moduleUnit), Module, unitString)
import Language.Haskell.Syntax.Module.Name (moduleNameString)

import qualified VHC.Export.Core as Core
import VHC.Export.Sexp (decimal)

-- | The unit id and module name of a module, as GHC's unitString and
-- the dotted name. The header, the DEPs, e names, the file path and
-- the typecheck store all use it.
moduleKey :: Module -> (String, String)
moduleKey m = (unitString (moduleUnit m), moduleNameString (moduleName m))

-- | (e UNIT MODULE OCC) of a Name with a module. An Internal name has
-- none: an error.
externalName :: Name -> Either String Core.Name
externalName n = case nameModule_maybe n of
  Just m -> let (unit, name) = moduleKey m in Right (Core.E unit name occ)
  Nothing -> Left ("name with no module: " ++ occ)
  where
    occ = occNameString (nameOccName n)

-- | The occ of a variable.
varOcc :: Var -> String
varOcc = occNameString . nameOccName . varName

-- | The e names of the module's top-level binders. Lookup only: never
-- iterated, so its order can't reach the output.
newtype TopNames = TopNames (VarEnv Core.Name)

-- | The e name of a top-level binder of this module.
lookupTop :: TopNames -> Var -> Maybe Core.Name
lookupTop (TopNames env) = lookupVarEnv env

-- | The top-level names (spec 6.1, Names). External binders keep
-- their Name's module (the own one, or GHC's :Main for the root main).
-- Then each Internal binder, in mg_binds order, keeps its occ if it is
-- free, else gets the first free occ_1, occ_2, …
topNames :: Module -> [CoreBind] -> Either String TopNames
topNames this binds = do
  ext <- traverse external exts
  let taken0 = Set.fromList [occ | (_, Core.E _ _ occ) <- ext]
      (_, env) = foldl internal (taken0, foldl add emptyVarEnv ext) ints
  pure (TopNames env)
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
    internal (taken, env) v =
      (Set.insert occ' taken, extendVarEnv env v (Core.E unit name occ'))
      where
        occ' = freeOcc taken (varOcc v)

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
