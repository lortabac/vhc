-- | The plugin. Load it with
-- -fplugin-library=PATH;vhc-export;VHC.Export.Plugin;["OUTDIR"]
module VHC.Export.Plugin
  ( plugin
  ) where

import Control.Exception (onException)
import Control.Monad (unless, when)
import Control.Monad.IO.Class (liftIO)
import Data.ByteString.Builder (hPutBuilder)
import qualified Data.Map.Strict as Map
import System.Directory (createDirectoryIfMissing, doesFileExist, removeFile, renameFile)
import System.FilePath (takeDirectory, (<.>), (</>))
import System.IO (IOMode (WriteMode), withBinaryFile)

import GHC.Core.Opt.Monad (CoreM)
import GHC.Core.Opt.Pipeline.Types (CoreToDo (CoreDoPluginPass))
import GHC.Driver.DynFlags (getDynFlags)
import GHC.Driver.Plugins
  ( CommandLineOption
  , Plugin (installCoreToDos, pluginRecompile, typeCheckResultAction)
  , PluginRecompile (ForceRecompile)
  , defaultPlugin
  )
import GHC.Tc.Types (TcGblEnv (tcg_imports, tcg_mod, tcg_src))
import GHC.Types.SourceFile (isHsBootOrSig)
import GHC.Unit.Module.Deps (ImportAvails (imp_mods))
import GHC.Unit.Module.ModGuts (ModGuts)
import GHC.Utils.Panic (GhcException (ProgramError), throwGhcExceptionIO)

import VHC.Export.Module (moduleFile, moduleNames)
import VHC.Export.Names (moduleKey)
import VHC.Export.Print (printFile)
import VHC.Export.Sexp (Sexp, renderLine)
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
newtype Options = Options
  { optOutDir :: FilePath
  }

-- | [OUTDIR]. Nothing else for now.
parseOptions :: [CommandLineOption] -> Either String Options
parseOptions [] = Left "no output directory (first plugin argument)"
parseOptions ("" : _) = Left "no output directory (first plugin argument)"
parseOptions (dir : rest) = case rest of
  [] -> Right (Options dir)
  (x : _) -> Left ("unknown option: " ++ x)

-- | Saves a module's entry in the store. An hs-boot or hsig has no
-- Core pass, so it saves nothing. This is defensive: a boot is always
-- typechecked before its module, whose save would replace the entry
-- anyway.
saveTypecheck :: TcGblEnv -> IO ()
saveTypecheck env =
  unless (isHsBootOrSig (tcg_src env)) $
    saveTcInfo (moduleKey (tcg_mod env)) info
  where
    info = TcInfo {tcImports = Map.keys (imp_mods (tcg_imports env))}

-- | Writes OUTDIR/UNIT/MOD.vcore. Leaves the Core as it is.
export :: Options -> ModGuts -> CoreM ModGuts
export opts guts = do
  found <- liftIO (takeTcInfo (unit, name))
  info <- case found of
    Just i -> pure i
    Nothing ->
      liftIO . failModule $
        "no typecheck data for this module (typeCheckResultAction did not run)"
  dflags <- getDynFlags
  entries <- either (liftIO . failModule) pure (moduleFile dflags info guts >>= printFile)
  liftIO (writeVcore path entries)
  pure guts
  where
    (unit, name) = moduleNames guts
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
