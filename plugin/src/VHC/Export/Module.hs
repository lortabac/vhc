-- | A module's .vcore file, as the mirror.
module VHC.Export.Module
  ( moduleFile
  ) where

import GHC.Core (bindersOfBinds)
import GHC.Driver.DynFlags (DynFlags)
import GHC.Types.Id (idCoreRules)
import GHC.Types.Name (nameOccName)
import GHC.Unit.Module.ModGuts
  ( ModGuts (mg_binds, mg_fam_insts, mg_module, mg_rules, mg_tcs)
  )

import VHC.Export.Core (Entry (..), File (..))
import VHC.Export.Decl (convertTyCons)
import VHC.Export.Expr (convertBinds, convertRule)
import VHC.Export.Header (moduleHeader)
import VHC.Export.Names (occString, topNames)
import VHC.Export.Store (TcInfo (..))

-- | The file of a module: the header, the declarations, the axioms,
-- the bindings and the rules, in spec 6.1's order. Also returns the
-- number of join points demoted.
moduleFile :: DynFlags -> TcInfo -> ModGuts -> Either String (File, Int)
moduleFile dflags info guts = do
  -- M1/S04.T05: spec entries. Until then GHC's $s binding and its
  -- rule would print as ordinary ones, so this is an error.
  case tcImpSpecs info of
    [] -> pure ()
    (n : _) ->
      Left
        ( occString (nameOccName n)
            ++ ": a SPECIALISE pragma for an imported function is not exported yet"
        )
  -- Names before the header, so a duplicate binder is reported before
  -- the export check.
  top <- topNames (mg_module guts) (mg_binds guts)
  header <- moduleHeader dflags info guts
  (decls, axioms) <- convertTyCons (mg_tcs guts) (mg_fam_insts guts)
  (binds, joins) <- convertBinds top (mg_binds guts)
  -- The rules of each top-level binder in mg_binds order, then
  -- mg_rules (spec 6.1, Files).
  rules <-
    sequence $
      [ convertRule top (Just v) r
      | v <- bindersOfBinds (mg_binds guts)
      , r <- idCoreRules v
      ]
        ++ map (convertRule top Nothing) (mg_rules guts)
  let entries =
        map EDecl decls ++ map EDecl axioms ++ map EBind binds ++ map (ERule . fst) rules
  pure (File {fileHeader = header, fileEntries = entries}, joins + sum (map snd rules))
