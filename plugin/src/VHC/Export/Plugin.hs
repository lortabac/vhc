-- | The plugin. Load it with
-- -fplugin-library=PATH;vhc-export;VHC.Export.Plugin;["OUTDIR"],
-- with "externals" and "verbose" after OUTDIR, in any order:
-- ["OUTDIR","externals","verbose"].
module VHC.Export.Plugin
  ( plugin
  ) where

import Control.Exception (onException)
import Control.Monad (foldM, unless, when)
import Control.Monad.IO.Class (liftIO)
import Data.ByteString.Builder (hPutBuilder, stringUtf8)
import qualified Data.Map.Strict as Map
import System.Directory (createDirectoryIfMissing, doesFileExist, removeFile, renameFile)
import System.FilePath (takeDirectory, (<.>), (</>))
import System.IO (IOMode (WriteMode), stderr, withBinaryFile)

import GHC.Core (CoreBind, CoreExpr, Expr (Var), bindersOf, mkLets)
import GHC.Core.FVs (bindFreeVars, exprFreeVars)
import GHC.Core.Opt.Monad (CoreM)
import GHC.Core.Opt.Pipeline.Types (CoreToDo (CoreDoPluginPass))
import GHC.Data.Bag (isEmptyBag)
import GHC.Driver.Config.Diagnostic (initDiagOpts, initDsMessageOpts)
import GHC.Driver.DynFlags (getDynFlags)
import GHC.Driver.Errors (printMessages)
import GHC.Driver.Flags
  ( GeneralFlag (Opt_EnableRewriteRules)
  , WarningFlag (Opt_WarnIdentities)
  )
import GHC.Driver.Plugins
  ( CommandLineOption
  , Plugin (installCoreToDos, pluginRecompile, typeCheckResultAction)
  , PluginRecompile (ForceRecompile)
  , defaultPlugin
  )
import GHC.Hs.Binds (TcSpecPrag (..))
import GHC.Hs.Extension (GhcTc)
import GHC.HsToCore.Binds (dsEvBinds, dsHsWrapper)
import GHC.HsToCore.Expr (dsLExpr)
import GHC.HsToCore.Monad (DsM, initDsTc, putSrcSpanDs, zapUnspecables)
import GHC.Tc.Types
  ( TcGblEnv (tcg_ev_binds, tcg_fords, tcg_imp_specs, tcg_imports, tcg_mod, tcg_src)
  , TcM
  )
import GHC.Tc.Types.Evidence (collectHsWrapBinders)
import GHC.Tc.Utils.Monad (setGblEnv, unsetGOptM, unsetWOptM)
import GHC.Types.Error (getErrorMessages, mkMessages)
import GHC.Types.ForeignCall (CExportSpec (..), Header (..))
import GHC.Types.Id (idName)
import GHC.Types.SourceFile (isHsBootOrSig)
import GHC.Types.SrcLoc (GenLocated (L), SrcSpan)
import GHC.Types.Var.Set (elemVarSet, unionVarSet)
import GHC.Unit.Module.Deps (ImportAvails (imp_mods))
import GHC.Unit.Module.ModGuts (ModGuts (mg_module))
import GHC.Utils.Logger (getLogger)
import GHC.Utils.Panic (GhcException (ProgramError), throwGhcExceptionIO)
import Language.Haskell.Syntax.Decls
  ( ForeignDecl (..)
  , ForeignExport (..)
  , ForeignImport (..)
  , LForeignDecl
  )

import VHC.Export.Module (moduleFile)
import VHC.Export.Names (moduleKey, varOcc)
import VHC.Export.Print (printFile)
import VHC.Export.Sexp (Sexp, decimal, renderLine)
import VHC.Export.Store (Ford (..), ImpSpec (..), TcInfo (..), saveTcInfo, takeTcInfo)

-- | Our pass goes first, on desugared Core. The typecheck hook saves
-- what the pass needs from TcGblEnv. Always recompile: a skipped
-- compile writes no .vcore.
plugin :: Plugin
plugin =
  defaultPlugin
    { installCoreToDos = \args todos -> do
        opts <- either (liftIO . failWith) pure (parseOptions args)
        pure (CoreDoPluginPass "vhc-export" (export opts) : todos)
    , typeCheckResultAction = \_ _ env -> do
        saveTypecheck env
        pure env
    , pluginRecompile = \_ -> pure ForceRecompile
    }

-- | Plugin options.
data Options = Options
  { optOutDir :: FilePath
  , optExternals :: Bool -- ^ Write the externals section.
  , optVerbose :: Bool -- ^ Print the join count of each module.
  }

-- | [OUTDIR, "externals"?, "verbose"?]. The options after OUTDIR come
-- in any order, each at most once.
parseOptions :: [CommandLineOption] -> Either String Options
parseOptions [] = Left "no output directory (first plugin argument)"
parseOptions ("" : _) = Left "no output directory (first plugin argument)"
parseOptions (dir : rest) = foldM addOption (Options dir False False) rest

-- | Adds one option after OUTDIR.
addOption :: Options -> CommandLineOption -> Either String Options
addOption opts "externals"
  | optExternals opts = Left "duplicate option: externals"
  | otherwise = Right opts {optExternals = True}
addOption opts "verbose"
  | optVerbose opts = Left "duplicate option: verbose"
  | otherwise = Right opts {optVerbose = True}
addOption _ x = Left ("unknown option: " ++ x)

-- | Saves a module's entry in the store. An hs-boot or hsig has no
-- Core pass, so it saves nothing. This is defensive: a boot is always
-- typechecked before its module, whose save would replace the entry
-- anyway.
saveTypecheck :: TcGblEnv -> TcM ()
saveTypecheck env =
  unless (isHsBootOrSig (tcg_src env)) $ do
    specs <- desugarImpSpecs env
    liftIO . saveTcInfo (moduleKey (tcg_mod env)) $
      TcInfo
        { tcImports = forceList (Map.keys (imp_mods (tcg_imports env)))
        , tcImpSpecs = specs
        , tcFords = forceList (map digestFord (tcg_fords env))
        }

-- | The list with its spine and each item forced, so it holds no thunk
-- over the TcGblEnv. TcInfo's strict fields force the result.
forceList :: [a] -> [a]
forceList xs = foldr seq () xs `seq` xs

-- | The parts of a foreign declaration the Core pass needs. The header
-- is the FastString of the Header. The import's CImportSpec is kept
-- as it is (its SourceText too).
digestFord :: LForeignDecl GhcTc -> Ford
digestFord (L _ d) = case d of
  ForeignImport {fd_name = L _ i, fd_i_ext = co, fd_fi = CImport _ (L _ cc) _ mh spec} ->
    FordImport
      { foId = i
      , foCo = co
      , foConv = cc
      , foHeader = fmap (\(Header _ h) -> h) mh
      , foSpec = spec
      }
  ForeignExport
    { fd_name = L _ i
    , fd_e_ext = co
    , fd_fe = CExport _ (L _ (CExportStatic _ cname cc))
    } ->
      FordExport {foId = i, foCo = co, foCName = cname, foConv = cc}

-- | Desugars the SPECIALISE pragmas of imported functions, in
-- tcg_imp_specs order (Note [Specialisation requests] in
-- VHC.Export.Expr). The module's top-level evidence (tcg_ev_binds) is
-- in scope: an old-form pragma's dictionaries are bound there. On a
-- desugarer error it prints GHC's errors and fails. Warnings are
-- dropped: GHC's own desugarer gives them again. With no pragma it
-- does nothing, not even the evidence.
desugarImpSpecs :: TcGblEnv -> TcM [ImpSpec]
desugarImpSpecs env
  | null (tcg_imp_specs env) = pure []
  | otherwise = do
      -- They differ only for an instance method, which is never imported.
      let other =
            [ fn
            | L _ SpecPragE {spe_fn_nm = n, spe_fn_id = fn} <- tcg_imp_specs env
            , n /= idName fn
            ]
      case other of
        fn : _ ->
          liftIO . failModule $
            varOcc fn ++ ": internal: the pragma names another function"
        [] -> pure ()
      (msgs, res) <-
        setGblEnv env . initDsTc . dsEvBinds (tcg_ev_binds env) $ \evs ->
          traverse (desugarImpSpec evs) (tcg_imp_specs env)
      let errs = getErrorMessages msgs
      case res of
        Just specs | isEmptyBag errs -> pure specs
        _ -> do
          logger <- getLogger
          dflags <- getDynFlags
          liftIO $ do
            printMessages logger (initDsMessageOpts dflags) (initDiagOpts dflags) $
              mkMessages errs
            failModule "desugaring an imported SPECIALISE failed"
  where
    failModule msg = failWith (snd (moduleKey (tcg_mod env)) ++ ": " ++ msg)

-- | One pragma, as GHC's dsSpec desugars it, minus the copy and the
-- rule. Old form: the wrapper's binders, and the wrapper applied to
-- the function. New form: the binders and the call, with rewrite rules
-- off and unspecables zapped. Then the top-level evidence bindings the
-- call needs go around it, as lets.
desugarImpSpec :: [CoreBind] -> GenLocated SrcSpan TcSpecPrag -> DsM ImpSpec
desugarImpSpec evs (L loc prag) = putSrcSpanDs loc $ case prag of
  SpecPrag fn wrap inl -> do
    let (bndrs, app) = collectHsWrapBinders wrap
    call <- dsHsWrapper app (\core -> pure (core (Var fn)))
    pure (spec fn bndrs call inl)
  SpecPragE {spe_fn_id = fn, spe_bndrs = bndrs, spe_call = e, spe_inl = inl} -> do
    call <-
      unsetGOptM Opt_EnableRewriteRules . unsetWOptM Opt_WarnIdentities $
        zapUnspecables (dsLExpr e)
    pure (spec fn bndrs call inl)
  where
    spec fn bndrs call inl =
      ImpSpec
        { isFn = fn
        , isBndrs = bndrs
        , isCall = mkLets (neededBinds evs call) call
        , isInl = inl
        }

-- | The bindings e needs, in their order, which is dependency order.
-- The last one is looked at first, so what it needs is kept too.
neededBinds :: [CoreBind] -> CoreExpr -> [CoreBind]
neededBinds binds e = fst (foldr keep ([], exprFreeVars e) binds)
  where
    keep b (kept, need)
      | any (`elemVarSet` need) (bindersOf b) =
          (b : kept, need `unionVarSet` bindFreeVars b)
      | otherwise = (kept, need)

-- | Writes OUTDIR/UNIT/MOD.vcore. Leaves the Core as it is. With
-- verbose, says on stderr how many join points it demoted.
export :: Options -> ModGuts -> CoreM ModGuts
export opts guts = do
  found <- liftIO (takeTcInfo (unit, name))
  info <- case found of
    Just i -> pure i
    Nothing ->
      liftIO . failModule $
        "no typecheck data for this module (typeCheckResultAction did not run)"
  dflags <- getDynFlags
  (file, joins) <-
    either (liftIO . failModule) pure (moduleFile (optExternals opts) dflags info guts)
  entries <- either (liftIO . failModule) pure (printFile file)
  liftIO (writeVcore path entries)
  -- One builder, so the line is written in one go even when stderr
  -- is unbuffered.
  when (optVerbose opts) . liftIO . hPutBuilder stderr . stringUtf8 $
    "vhc-export: " ++ name ++ ": " ++ decimal (toInteger joins)
      ++ " join points demoted\n"
  pure guts
  where
    (unit, name) = moduleKey (mg_module guts)
    path = optOutDir opts </> unit </> name <.> "vcore"
    failModule msg = failWith (name ++ ": " ++ msg)

-- | Writes the entries to path.tmp, one per line, then renames it, so
-- a crash leaves no half file. If the write fails, the .tmp goes too.
writeVcore :: FilePath -> [Sexp] -> IO ()
writeVcore path entries = do
  createDirectoryIfMissing True (takeDirectory path)
  write `onException` cleanup
  where
    tmp = path ++ ".tmp"
    write = do
      withBinaryFile tmp WriteMode $ \h -> hPutBuilder h (foldMap renderLine entries)
      renameFile tmp path
    cleanup = do
      there <- doesFileExist tmp
      when there (removeFile tmp)

-- | Fails the compile with a vhc-export: message.
failWith :: String -> IO a
failWith msg = throwGhcExceptionIO (ProgramError ("vhc-export: " ++ msg))
