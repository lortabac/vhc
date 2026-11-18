-- | The typecheck store: what the Core pass needs from typechecking
-- that ModGuts does not have. typeCheckResultAction saves an entry per
-- module, and the Core pass of that module takes it out.
module VHC.Export.Store
  ( TcInfo (..)
  , ImpSpec (..)
  , saveTcInfo
  , takeTcInfo
  ) where

import Data.IORef (IORef, atomicModifyIORef', newIORef)
import Data.Map.Strict (Map)
import qualified Data.Map.Strict as Map
import System.IO.Unsafe (unsafePerformIO)

import GHC.Core (CoreExpr)
import GHC.Types.Basic (InlinePragma)
import GHC.Types.Var (Id, Var)
import GHC.Unit.Types (Module)

-- | One module's entry. A record, so more fields can go in later.
data TcInfo = TcInfo
  { tcImports :: [Module] -- ^ The directly imported modules (imp_mods).
  , tcImpSpecs :: [ImpSpec] -- ^ tcg_imp_specs, desugared, in order.
  }

-- | A SPECIALISE of an imported function, desugared by the plugin
-- (Note [Specialisation requests] in VHC.Export.Expr). GHC values: the
-- Core pass converts them.
data ImpSpec = ImpSpec
  { isFn :: Id -- ^ The imported function.
  , isBndrs :: [Var] -- ^ The pragma's binders, as GHC gives them.
  , isCall :: CoreExpr -- ^ The desugared call.
  , isInl :: InlinePragma -- ^ The pragma's INLINE part.
  }

-- | The entries, keyed by unit and module strings: the typecheck side
-- (tcg_mod) and the Core side (mg_module) build them the same way, with
-- moduleKey. One store per GHC process: GHC dlopens the plugin once.
-- --make -j typechecks in parallel, so every change is atomic.
store :: IORef (Map (String, String) TcInfo)
store = unsafePerformIO (newIORef Map.empty)
{-# NOINLINE store #-}

-- | Saves the entry of a module, over any older one.
saveTcInfo :: (String, String) -> TcInfo -> IO ()
saveTcInfo key info = atomicModifyIORef' store (\m -> (Map.insert key info m, ()))

-- | Takes the entry of a module out of the store.
takeTcInfo :: (String, String) -> IO (Maybe TcInfo)
takeTcInfo key = atomicModifyIORef' store (\m -> (Map.delete key m, Map.lookup key m))
