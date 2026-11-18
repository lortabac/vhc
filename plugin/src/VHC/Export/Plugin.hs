-- | The plugin. Load it with
-- -fplugin-library=PATH;vhc-export;VHC.Export.Plugin;["OUTDIR"]
-- or ["OUTDIR","verbose"].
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

import GHC.Core.Opt.Monad (CoreM)
import GHC.Core.Opt.Pipeline.Types (CoreToDo (CoreDoPluginPass))
import GHC.Driver.DynFlags (getDynFlags)
import GHC.Driver.Plugins
  ( CommandLineOption
  , Plugin (installCoreToDos, pluginRecompile, typeCheckResultAction)
  , PluginRecompile (ForceRecompile)
  , defaultPlugin
  )
import GHC.Hs.Binds (TcSpecPrag (..))
import GHC.Tc.Types (TcGblEnv (tcg_imp_specs, tcg_imports, tcg_mod, tcg_src))
import GHC.Types.Name (Name)
import GHC.Types.SourceFile (isHsBootOrSig)
import GHC.Types.SrcLoc (unLoc)
import GHC.Types.Var (varName)
import GHC.Unit.Module.Deps (ImportAvails (imp_mods))
import GHC.Unit.Module.ModGuts (ModGuts (mg_module))
import GHC.Utils.Panic (GhcException (ProgramError), throwGhcExceptionIO)

import VHC.Export.Module (moduleFile)
import VHC.Export.Names (moduleKey)
import VHC.Export.Print (printFile)
import VHC.Export.Sexp (Sexp, decimal, renderLine)
import VHC.Export.Store (TcInfo (..), saveTcInfo, takeTcInfo)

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
        liftIO (saveTypecheck env)
        pure env
    , pluginRecompile = \_ -> pure ForceRecompile
    }

-- | Plugin options.
data Options = Options
  { optOutDir :: FilePath
  , optVerbose :: Bool -- ^ Print the join count of each module.
  }

-- | [OUTDIR, "verbose"?]. Each option at most once.
parseOptions :: [CommandLineOption] -> Either String Options
parseOptions [] = Left "no output directory (first plugin argument)"
parseOptions ("" : _) = Left "no output directory (first plugin argument)"
parseOptions (dir : rest) = foldM addOption (Options dir False) rest

-- | Adds one option after OUTDIR.
addOption :: Options -> CommandLineOption -> Either String Options
addOption opts "verbose"
  | optVerbose opts = Left "duplicate option: verbose"
  | otherwise = Right opts {optVerbose = True}
addOption _ x = Left ("unknown option: " ++ x)

-- | Saves a module's entry in the store. An hs-boot or hsig has no
-- Core pass, so it saves nothing. This is defensive: a boot is always
-- typechecked before its module, whose save would replace the entry
-- anyway.
saveTypecheck :: TcGblEnv -> IO ()
saveTypecheck env =
  unless (isHsBootOrSig (tcg_src env)) $
    saveTcInfo (moduleKey (tcg_mod env)) info
  where
    info =
      TcInfo
        { tcImports = Map.keys (imp_mods (tcg_imports env))
        , tcImpSpecs = map (specFunction . unLoc) (tcg_imp_specs env)
        }

-- | The function a SPECIALISE pragma is for.
specFunction :: TcSpecPrag -> Name
specFunction (SpecPrag v _ _) = varName v
specFunction SpecPragE {spe_fn_id = v} = varName v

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
  (file, joins) <- either (liftIO . failModule) pure (moduleFile dflags info guts)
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
