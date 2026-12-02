-- | The plugin. Load it with
-- -fplugin-library=PATH;vhc-export;VHC.Export.Plugin;["OUTDIR"],
-- with "externals", "verbose" and "keep-going" after OUTDIR, in any
-- order: ["OUTDIR","externals","verbose","keep-going"].
--
-- With keep-going, a plugin error doesn't fail the module: the message
-- goes to stderr and to OUTDIR/UNIT/MOD.error, and GHC goes on (D174).
module VHC.Export.Plugin
  ( plugin
  ) where

import Control.Exception (onException)
import Control.Monad (foldM, unless, when)
import Control.Monad.IO.Class (liftIO)
import Data.ByteString.Builder (Builder, hPutBuilder, stringUtf8)
import qualified Data.Map.Strict as Map
import System.Directory (createDirectoryIfMissing, doesFileExist, removeFile, renameFile)
import System.FilePath (takeDirectory, (<.>), (</>))
import System.IO (IOMode (WriteMode), stderr, withBinaryFile)

import GHC.Builtin.Names (gHC_PRIM)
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
import VHC.Export.Sexp (decimal, renderLine)
import VHC.Export.Store (Ford (..), ImpSpec (..), TcInfo (..), saveTcInfo, takeTcInfo)
import VHC.Export.Strip (stripImported)

-- | Our pass goes first, on desugared Core. The typecheck hook saves
-- what the pass needs from TcGblEnv, and drops imported unfoldings
-- from the binds GHC then desugars (Note [Imported unfoldings] in
-- VHC.Export.Strip). Always recompile: a skipped compile writes no
-- .vcore.
plugin :: Plugin
plugin =
  defaultPlugin
    { installCoreToDos = \args todos -> do
        opts <- either (liftIO . failWith) pure (parseOptions args)
        pure (CoreDoPluginPass "vhc-export" (export opts) : todos)
    , typeCheckResultAction = \args _ env -> do
        opts <- either (liftIO . failWith) pure (parseOptions args)
        unless (tcg_mod env == gHC_PRIM) (saveTypecheck opts env)
        pure (stripImported env)
    , pluginRecompile = \_ -> pure ForceRecompile
    }

-- | Plugin options.
data Options = Options
  { optOutDir :: FilePath
  , optExternals :: Bool -- ^ Write the externals section.
  , optVerbose :: Bool -- ^ Print the join count of each module.
  , optKeepGoing :: Bool -- ^ On a plugin error, write MOD.error, go on.
  }

-- | [OUTDIR, "externals"?, "verbose"?, "keep-going"?]. The options
-- after OUTDIR come in any order, each at most once. A bad option is
-- always fatal, keep-going or not.
parseOptions :: [CommandLineOption] -> Either String Options
parseOptions [] = Left "no output directory (first plugin argument)"
parseOptions ("" : _) = Left "no output directory (first plugin argument)"
parseOptions (dir : rest) = foldM addOption (Options dir False False False) rest

-- | Adds one option after OUTDIR.
addOption :: Options -> CommandLineOption -> Either String Options
addOption opts "externals"
  | optExternals opts = Left "duplicate option: externals"
  | otherwise = Right opts {optExternals = True}
addOption opts "verbose"
  | optVerbose opts = Left "duplicate option: verbose"
  | otherwise = Right opts {optVerbose = True}
addOption opts "keep-going"
  | optKeepGoing opts = Left "duplicate option: keep-going"
  | otherwise = Right opts {optKeepGoing = True}
addOption _ x = Left ("unknown option: " ++ x)

{- Note [GHC.Internal.Prim]

The plugin does nothing for GHC.Internal.Prim (gHC_PRIM): no save in
the typecheck hook, no export, no .vcore or .error. The module is
virtual:
- GHC compiles Prim.hs (genprimopcode --make-haskell-source) only so
  that the driver gets an object file. It desugars it with
  tcg_binds = [] (GHC/Driver/Main.hs:1253).
- It replaces its interface with the built-in one (getGhcPrimIface,
  GHC/Iface/Load.hs:1031).
- Its primops are extids and its tycons prim extdecls in every user
  (D162, D165). So there is nothing to export.

The check needs ghc-internal compiled as -this-unit-id ghc-internal
(its .cabal does it): that is gHC_PRIM's unit.
-}

-- | Saves a module's entry in the store. An hs-boot or hsig has no
-- Core pass, so it saves nothing. This is defensive: a boot is always
-- typechecked before its module, whose save would replace the entry
-- anyway. An error fails the module, or with keep-going is saved for
-- the Core pass to report. So with no code generation (-fno-code), or
-- if GHC fails later, that error writes no .error.
saveTypecheck :: Options -> TcGblEnv -> TcM ()
saveTypecheck opts env =
  unless (isHsBootOrSig (tcg_src env)) $ do
    found <- desugarImpSpecs env
    let info specs =
          TcInfo
            { tcImports = forceList (Map.keys (imp_mods (tcg_imports env)))
            , tcImpSpecs = specs
            , tcFords = forceList (map digestFord (tcg_fords env))
            }
    case found of
      Left msg
        | not (optKeepGoing opts) -> liftIO (failWith (snd key ++ ": " ++ msg))
      _ -> liftIO (saveTcInfo key (fmap info found))
  where
    key = moduleKey (tcg_mod env)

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
-- desugarer error it prints GHC's errors and gives a message. Warnings
-- are dropped: GHC's own desugarer gives them again. With no pragma it
-- does nothing, not even the evidence.
desugarImpSpecs :: TcGblEnv -> TcM (Either String [ImpSpec])
desugarImpSpecs env
  | null (tcg_imp_specs env) = pure (Right [])
  | otherwise = do
      -- They differ only for an instance method, which is never imported.
      let other =
            [ fn
            | L _ SpecPragE {spe_fn_nm = n, spe_fn_id = fn} <- tcg_imp_specs env
            , n /= idName fn
            ]
      case other of
        fn : _ ->
          pure (Left (varOcc fn ++ ": internal: the pragma names another function"))
        [] -> do
          (msgs, res) <-
            setGblEnv env . initDsTc . dsEvBinds (tcg_ev_binds env) $ \evs ->
              traverse (desugarImpSpec evs) (tcg_imp_specs env)
          let errs = getErrorMessages msgs
          case res of
            Just specs | isEmptyBag errs -> pure (Right specs)
            _ -> do
              logger <- getLogger
              dflags <- getDynFlags
              let opts = initDsMessageOpts dflags
              liftIO . printMessages logger opts (initDiagOpts dflags) $ mkMessages errs
              pure (Left "desugaring an imported SPECIALISE failed")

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

-- | Writes OUTDIR/UNIT/MOD.vcore and removes a MOD.error left by an
-- earlier run. Leaves the Core as it is. With verbose, says on stderr
-- how many join points it demoted. On an error it fails the module, or
-- with keep-going removes MOD.vcore and writes MOD.error (D174). Each
-- path removes the other file first, so a crash between leaves
-- neither.
-- GHC.Internal.Prim gets nothing (Note [GHC.Internal.Prim]).
export :: Options -> ModGuts -> CoreM ModGuts
export opts guts
  | mg_module guts == gHC_PRIM = pure guts
  | otherwise = do
      found <- liftIO (takeTcInfo (unit, name))
      dflags <- getDynFlags
      let result = do
            info <- case found of
              Just i -> i
              Nothing -> Left noInfo
            (file, joins) <- moduleFile (optExternals opts) dflags info guts
            entries <- printFile file
            pure (entries, joins)
      liftIO $ case result of
        Right (entries, joins) -> do
          removeIfThere (base <.> "error")
          writeAtomic (base <.> "vcore") (foldMap renderLine entries)
          when (optVerbose opts) . putLine $
            "vhc-export: " ++ name ++ ": " ++ decimal (toInteger joins)
              ++ " join points demoted\n"
        Left msg
          | optKeepGoing opts -> do
              let line = "vhc-export: " ++ name ++ ": " ++ msg ++ "\n"
              removeIfThere (base <.> "vcore")
              writeAtomic (base <.> "error") (stringUtf8 line)
              putLine line
          | otherwise -> failWith (name ++ ": " ++ msg)
      pure guts
  where
    (unit, name) = moduleKey (mg_module guts)
    base = optOutDir opts </> unit </> name
    noInfo = "no typecheck data for this module (typeCheckResultAction did not run)"
    -- One builder, so the line is written in one go even when stderr
    -- is unbuffered.
    putLine = hPutBuilder stderr . stringUtf8

-- | Writes path.tmp, then renames it, so a crash leaves no half file.
-- If the write fails, the .tmp goes too.
writeAtomic :: FilePath -> Builder -> IO ()
writeAtomic path text = do
  createDirectoryIfMissing True (takeDirectory path)
  write `onException` removeIfThere tmp
  where
    tmp = path ++ ".tmp"
    write = do
      withBinaryFile tmp WriteMode $ \h -> hPutBuilder h text
      renameFile tmp path

-- | Removes path if it is there.
removeIfThere :: FilePath -> IO ()
removeIfThere path = do
  there <- doesFileExist path
  when there (removeFile path)

-- | Fails the compile with a vhc-export: message.
failWith :: String -> IO a
failWith msg = throwGhcExceptionIO (ProgramError ("vhc-export: " ++ msg))
