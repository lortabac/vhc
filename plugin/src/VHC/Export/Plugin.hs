-- | The plugin. Load it with
-- -fplugin-library=PATH;vhc-export;VHC.Export.Plugin;["OUTDIR"]
module VHC.Export.Plugin
  ( plugin
  ) where

import Control.Exception (onException)
import Control.Monad (when)
import Control.Monad.IO.Class (liftIO)
import Data.ByteString.Builder (hPutBuilder)
import System.Directory (createDirectoryIfMissing, doesFileExist, removeFile, renameFile)
import System.FilePath (takeDirectory, (<.>), (</>))
import System.IO (IOMode (WriteMode), withBinaryFile)

import GHC.Core.Opt.Monad (CoreM)
import GHC.Core.Opt.Pipeline.Types (CoreToDo (CoreDoPluginPass))
import GHC.Driver.Plugins
  ( CommandLineOption
  , Plugin (installCoreToDos, pluginRecompile)
  , PluginRecompile (ForceRecompile)
  , defaultPlugin
  )
import GHC.Unit.Module.ModGuts (ModGuts)
import GHC.Utils.Panic (GhcException (ProgramError), throwGhcExceptionIO)

import VHC.Export.Module (moduleForm, moduleNames)
import VHC.Export.Sexp (renderLine)

-- | Our pass goes first, on desugared Core. Always recompile: a skipped
-- compile writes no .vcore.
plugin :: Plugin
plugin =
  defaultPlugin
    { installCoreToDos = \args todos -> do
        opts <- either (liftIO . failWith) pure (parseOptions args)
        pure (CoreDoPluginPass "vhc-export" (export opts) : todos)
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

-- | Writes OUTDIR/UNIT/MOD.vcore. Leaves the Core as it is.
export :: Options -> ModGuts -> CoreM ModGuts
export opts guts = do
  liftIO (writeVcore path guts)
  pure guts
  where
    (unit, name) = moduleNames guts
    path = optOutDir opts </> unit </> name <.> "vcore"

-- | Writes path.tmp, then renames it, so a crash leaves no half file.
-- If the write fails, the .tmp goes too.
writeVcore :: FilePath -> ModGuts -> IO ()
writeVcore path guts = do
  createDirectoryIfMissing True (takeDirectory path)
  write `onException` cleanup
  where
    tmp = path ++ ".tmp"
    write = do
      withBinaryFile tmp WriteMode $ \h -> hPutBuilder h (renderLine (moduleForm guts))
      renameFile tmp path
    cleanup = do
      there <- doesFileExist tmp
      when there (removeFile tmp)

-- | Fails the compile with a vhc-export: message.
failWith :: String -> IO a
failWith msg = throwGhcExceptionIO (ProgramError ("vhc-export: " ++ msg))
