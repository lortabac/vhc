-- | A module's .vcore file, as the mirror.
module VHC.Export.Module
  ( moduleFile
  , moduleNames
  ) where

import GHC.Core (CoreRule (ru_name))
import GHC.Data.FastString (unpackFS)
import GHC.Driver.DynFlags (DynFlags)
import GHC.Unit.Module.ModGuts (ModGuts (mg_binds, mg_module, mg_rules))

import VHC.Export.Core (File (..))
import VHC.Export.Expr (convertBinds)
import VHC.Export.Header (moduleHeader)
import VHC.Export.Names (moduleKey, topNames)
import VHC.Export.Store (TcInfo)

-- | The file of a module: the header and the bindings. Also returns
-- the number of join points demoted.
moduleFile :: DynFlags -> TcInfo -> ModGuts -> Either String (File, Int)
moduleFile dflags info guts = do
  header <- moduleHeader dflags info guts
  top <- topNames (mg_module guts) (mg_binds guts)
  (binds, joins) <- convertBinds top (mg_binds guts)
  -- M1/S04.T03: rule entries. Rules whose head is a binder of this
  -- module are in its IdInfo (convertInfo checks them); these are the
  -- rest.
  case mg_rules guts of
    [] -> pure ()
    (r : _) -> Left ("rule " ++ unpackFS (ru_name r) ++ " is not exported yet")
  pure (File {fileHeader = header, fileBinds = binds}, joins)

-- | The unit id and module name, as in the header and the file path.
moduleNames :: ModGuts -> (String, String)
moduleNames = moduleKey . mg_module
