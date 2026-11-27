-- | A module's .vcore file, as the mirror.
module VHC.Export.Module
  ( moduleFile
  ) where

import Control.Monad (when)
import Data.List (partition)

import GHC.Core
  ( Bind (..)
  , CoreBind
  , CoreRule (..)
  , Expr (Var)
  , bindersOfBinds
  , collectArgs
  )
import GHC.Core.Class (Class, className)
import GHC.Data.FastString (unpackFS)
import GHC.Driver.DynFlags (DynFlags)
import GHC.Types.Name (isExternalName, nameOccName)
import GHC.Types.Name.Occurrence (occNameString)
import GHC.Types.Name.Set (elemNameSet, mkNameSet)
import GHC.Types.Var (Var, varName)
import GHC.Types.Var.Set (VarSet, elemVarSet, mkVarSet, sizeVarSet)
import GHC.Unit.Module.ModGuts
  ( ModGuts (mg_binds, mg_fam_insts, mg_module, mg_rules, mg_tcs)
  )

import VHC.Export.Conv (Result (..), collect)
import VHC.Export.Core (DictSel (..), Entry (..), File (..))
import VHC.Export.Decl (convertTyCons)
import VHC.Export.Expr (binderRules, convertBinds, convertRule, convertSpecReq)
import VHC.Export.Extern (externals)
import VHC.Export.Foreign (capiTargets, fexportEntries, fwrapperEntries)
import VHC.Export.Header (moduleHeader)
import VHC.Export.Implicit (classSelectors, implicitBinds)
import VHC.Export.Names
  ( TopNames
  , externalName
  , lookupTop
  , moduleKey
  , specCopyNames
  , topNames
  , varOcc
  )
import VHC.Export.Store (ImpSpec (..), TcInfo (..))

-- | The file of a module: the header, the declarations, the axioms,
-- the externals (with ext), the class-op marks, the bindings (the
-- implicit ones first), the rules, the spec requests, the fexports and
-- the fwrappers, in spec 6.1's order. Also returns the number of join
-- points demoted.
moduleFile :: Bool -> DynFlags -> TcInfo -> ModGuts -> Either String (File, Int)
moduleFile ext dflags info guts = do
  let fns = map isFn (tcImpSpecs info)
  -- Before topNames, so GHC's copy does not take the occ of ours.
  (dropped, ownBinds, mgRules) <- ghcSpecCopies fns (mg_binds guts) (mg_rules guts)
  -- Before topNames, so an implicit binder in mg_binds gets its own
  -- message.
  implicit <- implicitBinds (mg_module guts) (mg_tcs guts) ownBinds
  let allBinds = implicit ++ ownBinds
  -- Names before the header, so a duplicate binder is reported before
  -- the export check.
  top <- topNames (mg_module guts) dropped allBinds
  dictSels <- traverse (dictSel top) (classSelectors (mg_tcs guts))
  header <- moduleHeader ext dflags info guts
  (decls, axioms, declRefs) <- convertTyCons (mg_tcs guts) (mg_fam_insts guts)
  capi <- capiTargets (tcFords info) allBinds
  binds <- convertBinds top capi allBinds
  -- The rules of each top-level binder in binding order, then
  -- mg_rules (spec 6.1, Files).
  rules <-
    collect <$> sequence
      ( [ convertRule top (Just v) r
        | v <- bindersOfBinds allBinds
        , r <- binderRules v
        ]
          ++ map (convertRule top Nothing) mgRules
      )
  let copyNames = specCopyNames (mg_module guts) top fns
  specs <- collect <$> sequence (zipWith (convertSpecReq top) copyNames (tcImpSpecs info))
  fexps <- fexportEntries top (tcFords info)
  fwraps <- fwrapperEntries top allBinds (tcFords info)
  let refs =
        declRefs <> resRefs binds <> resRefs rules <> resRefs specs <> resRefs fexps
          <> resRefs fwraps
  (extIds, extDecls) <- externals (moduleKey (mg_module guts)) ext decls refs
  let entries =
        map EDecl decls
          ++ map EDecl axioms
          ++ map EExtId extIds
          ++ map EExtDecl extDecls
          ++ map EDictSel dictSels
          ++ map EBind (resValue binds)
          ++ map ERule (resValue rules)
          ++ map ESpec (resValue specs)
          ++ map EFExport (resValue fexps)
          ++ map EFWrapper (resValue fwraps)
      joins = resJoins binds + resJoins rules + resJoins specs
  pure (File {fileHeader = header, fileEntries = entries}, joins)

-- | The dictsel mark of a selector of class cls, field i.
dictSel :: TopNames -> (Var, Class, Int) -> Either String DictSel
dictSel top (v, cls, i) = do
  n <- case lookupTop top v of
    Just n -> Right n
    Nothing -> Left (varOcc v ++ ": internal: a selector with no top-level name")
  c <- externalName (className cls)
  pure (DictSel n c i)

-- | GHC's copies for the imported SPECIALISE pragmas (Note
-- [Specialisation requests] in VHC.Export.Expr), found by shape, not by
-- name: a rule of mg_rules whose head is one of fns and whose
-- right-hand side is headed by an Internal top-level binder. Every
-- user top-level binder is External by desugaring, so a user rule has
-- an External head on the right. Returns the copies, mg_binds without them and
-- mg_rules without their rules. GHC drops some pragmas (useless ones),
-- so there can be fewer copies than fns.
ghcSpecCopies ::
  [Var] -> [CoreBind] -> [CoreRule] -> Either String (VarSet, [CoreBind], [CoreRule])
ghcSpecCopies fns binds rules = do
  copies <- traverse copyOf copyRules
  let dropped = mkVarSet copies
      bound = filter (`elemVarSet` dropped) (bindersOfBinds binds)
  -- A copy can be a rec of its own (simpleOptPgm splits GHC's one big
  -- rec), but never a rec with another binder.
  let mixed =
        [ v
        | Rec prs <- binds
        , let vs = map fst prs
        , any (`elemVarSet` dropped) vs
        , v <- vs
        , not (elemVarSet v dropped)
        ]
  case mixed of
    v : _ ->
      Left (varOcc v ++ ": internal: a rec with GHC's copy for an imported SPECIALISE")
    [] -> pure ()
  when (length bound /= sizeVarSet dropped || length copies /= sizeVarSet dropped) $
    Left "internal: GHC's copies for imported SPECIALISE pragmas are not one binding each"
  pure (dropped, filter (not . isDroppedBind dropped) binds, others)
  where
    fnNames = mkNameSet (map varName fns)
    internals = mkVarSet (filter (not . isExternalName . varName) (bindersOfBinds binds))
    (copyRules, others) = partition isCopyRule rules
    isCopyRule r@Rule {} =
      elemNameSet (ru_fn r) fnNames && maybe False (`elemVarSet` internals) (rhsHead r)
    isCopyRule BuiltinRule {} = False
    rhsHead Rule {ru_rhs = rhs}
      | (Var s, _) <- collectArgs rhs = Just s
    rhsHead _ = Nothing
    -- GHC's mkSpecOcc. A check, not the way they are found.
    copyOf r = case rhsHead r of
      Just s
        | occNameString (nameOccName (varName s))
            == "$s" ++ occNameString (nameOccName (ru_fn r)) ->
            Right s
      _ ->
        Left
          ( "rule \"" ++ unpackFS (ru_name r)
              ++ "\": internal: GHC's copy has an unexpected name"
          )
    isDroppedBind dropped b = all (`elemVarSet` dropped) (bindersOfBinds [b])
