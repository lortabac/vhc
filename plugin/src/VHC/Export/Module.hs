-- | A module's .vcore file, as the mirror.
module VHC.Export.Module
  ( moduleFile
  ) where

import GHC.Core (CoreRule (ru_name))
import GHC.Data.FastString (unpackFS)
import GHC.Driver.DynFlags (DynFlags)
import GHC.Unit.Module.ModGuts
  ( ModGuts (mg_binds, mg_fam_insts, mg_module, mg_rules, mg_tcs)
  )

import VHC.Export.Core (Entry (..), File (..))
import VHC.Export.Decl (convertTyCons)
import VHC.Export.Expr (convertBinds)
import VHC.Export.Header (moduleHeader)
import VHC.Export.Names (topNames)
import VHC.Export.Store (TcInfo)

-- | The file of a module: the header, the declarations, the axioms and
-- the bindings, in spec 6.1's order. Also returns the number of join
-- points demoted.
moduleFile :: DynFlags -> TcInfo -> ModGuts -> Either String (File, Int)
moduleFile dflags info guts = do
  -- Names first, so a duplicate binder is reported before the export
  -- check.
  top <- topNames (mg_module guts) (mg_binds guts)
  header <- moduleHeader dflags info guts
  -- This also covers the data-instance tycons that convertTyCons
  -- skips.
  case mg_fam_insts guts of
    [] -> pure ()
    _ -> Left "type and data family instances are not exported yet"
  (decls, axioms) <- convertTyCons (mg_tcs guts)
  (binds, joins) <- convertBinds top (mg_binds guts)
  -- M1/S04.T03: rule entries. Rules whose head is a binder of this
  -- module are in its IdInfo (convertInfo checks them); these are the
  -- rest.
  case mg_rules guts of
    [] -> pure ()
    (r : _) -> Left ("rule " ++ unpackFS (ru_name r) ++ " is not exported yet")
  let entries = map EDecl decls ++ map EDecl axioms ++ map EBind binds
  pure (File {fileHeader = header, fileEntries = entries}, joins)
