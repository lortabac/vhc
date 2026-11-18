-- | A module's .vcore file, as the mirror.
module VHC.Export.Module
  ( moduleFile
  , moduleNames
  ) where

import GHC.Driver.DynFlags (DynFlags)
import GHC.Unit.Module.ModGuts (ModGuts (mg_module))

import VHC.Export.Core (File (..))
import VHC.Export.Header (moduleHeader)
import VHC.Export.Names (moduleKey)
import VHC.Export.Store (TcInfo)

-- | The file of a module. Only the header: bindings are not exported
-- yet.
moduleFile :: DynFlags -> TcInfo -> ModGuts -> Either String File
moduleFile dflags info guts = do
  header <- moduleHeader dflags info guts
  pure File {fileHeader = header}

-- | The unit id and module name, as in the header and the file path.
moduleNames :: ModGuts -> (String, String)
moduleNames = moduleKey . mg_module
