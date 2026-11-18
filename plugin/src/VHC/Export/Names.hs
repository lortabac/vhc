-- | GHC names to the strings of the format.
module VHC.Export.Names
  ( moduleKey
  , externalName
  ) where

import GHC.Types.Name (Name, nameModule_maybe, nameOccName)
import GHC.Types.Name.Occurrence (occNameString)
import GHC.Unit.Types (GenModule (moduleName, moduleUnit), Module, unitString)
import Language.Haskell.Syntax.Module.Name (moduleNameString)

import qualified VHC.Export.Core as Core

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
