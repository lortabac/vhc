-- | The typecheck store: what the Core pass needs from typechecking
-- that ModGuts does not have. typeCheckResultAction saves an entry per
-- module, and the Core pass of that module takes it out. The entry is
-- a Left message when the hook failed under keep-going (D174): the
-- Core pass reports it.
module VHC.Export.Store
  ( TcInfo (..)
  , ImpSpec (..)
  , Ford (..)
  , saveTcInfo
  , takeTcInfo
  ) where

import Control.Exception (evaluate)
import Data.IORef (IORef, atomicModifyIORef', newIORef)
import Data.Map.Strict (Map)
import qualified Data.Map.Strict as Map
import System.IO.Unsafe (unsafePerformIO)

import GHC.Core (CoreExpr)
import GHC.Core.TyCo.Rep (Coercion)
import GHC.Data.FastString (FastString)
import GHC.Types.Basic (InlinePragma)
import GHC.Types.ForeignCall (CCallConv)
import GHC.Types.Var (Id, Var)
import GHC.Unit.Types (Module)
import Language.Haskell.Syntax.Decls (CImportSpec)

-- | One module's entry. A record, so more fields can go in later.
-- Strict, so a saved entry holds no thunk over the TcGblEnv
-- (saveTypecheck forces the lists too).
data TcInfo = TcInfo
  { tcImports :: ![Module] -- ^ The directly imported modules (imp_mods).
  , tcImpSpecs :: ![ImpSpec] -- ^ tcg_imp_specs, desugared, in order.
  , tcFords :: ![Ford] -- ^ tcg_fords, in order.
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

-- | A foreign declaration of tcg_fords, without its HsSyn (fd_sig_ty
-- is undefined after typechecking). GHC values: the Core pass
-- converts them (Note [Foreign declarations] in VHC.Export.Foreign).
-- Strict, as TcInfo.
data Ford
  = FordImport
      { foId :: !Id
      , foCo :: !Coercion -- ^ fd_i_ext: the FFI type to the declared one.
      , foConv :: !CCallConv
      , foHeader :: !(Maybe FastString)
      , foSpec :: !CImportSpec
      }
  | FordExport
      { foId :: !Id -- ^ GHC's $fstable binder.
      , foCo :: !Coercion -- ^ fd_e_ext: the declared type to the FFI one.
      , foCName :: !FastString
      , foConv :: !CCallConv
      }

-- | The entries, keyed by unit and module strings: the typecheck side
-- (tcg_mod) and the Core side (mg_module) build them the same way, with
-- moduleKey. One store per GHC process: GHC dlopens the plugin once.
-- --make -j typechecks in parallel, so every change is atomic.
store :: IORef (Map (String, String) (Either String TcInfo))
store = unsafePerformIO (newIORef Map.empty)
{-# NOINLINE store #-}

-- | Saves the entry of a module, over any older one. The entry is
-- forced first (a message fully, a TcInfo to WHNF, which its strict
-- fields make deep), so it holds no thunk over the TcGblEnv.
saveTcInfo :: (String, String) -> Either String TcInfo -> IO ()
saveTcInfo key info = do
  _ <- evaluate (either (foldr seq ()) (`seq` ()) info)
  atomicModifyIORef' store (\m -> (Map.insert key info m, ()))

-- | Takes the entry of a module out of the store.
takeTcInfo :: (String, String) -> IO (Maybe (Either String TcInfo))
takeTcInfo key = atomicModifyIORef' store (\m -> (Map.delete key m, Map.lookup key m))
