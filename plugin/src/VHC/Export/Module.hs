-- | The top-level form of a .vcore file.
module VHC.Export.Module
  ( moduleForm
  , moduleNames
  ) where

import GHC.Unit.Module.ModGuts (ModGuts (mg_module))
import GHC.Unit.Types (GenModule (moduleName, moduleUnit), unitString)
import Language.Haskell.Syntax.Module.Name (moduleNameString)

import VHC.Export.Sexp (Sexp (..))

-- | (vhc-core 1 (module UNIT MOD)). Only the header for now.
moduleForm :: ModGuts -> Sexp
moduleForm guts =
  List
    [ Sym "vhc-core"
    , Int 1
    , List [Sym "module", Str unit, Str name]
    ]
  where
    (unit, name) = moduleNames guts

-- | The unit id and module name, as in the header and the file path.
moduleNames :: ModGuts -> (String, String)
moduleNames guts = (unitString (moduleUnit m), moduleNameString (moduleName m))
  where
    m = mg_module guts
