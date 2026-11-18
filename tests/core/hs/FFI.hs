-- vhc: -O1
-- Foreign declarations (spec 6.1, D169). ccall imports with each
-- safety, one with a header (HEADER stays #f), a stdcall one (GHC
-- makes it ccall and warns), capi function and value imports, &sym
-- imports (a function and data), dynamic and wrapper imports, a prim
-- import, an unboxed ccall, and two exports. The two exports move
-- GHC's capi stub counter, so its labels differ from the C names. The
-- unused imports c_unusedCapi and mkUnused are dropped by GHC.
{-# LANGUAGE CApiFFI #-}
{-# LANGUAGE GHCForeignImportPrim #-}
{-# LANGUAGE InterruptibleFFI #-}
{-# LANGUAGE MagicHash #-}
{-# LANGUAGE UnliftedFFITypes #-}
module FFI
  ( c_sin
  , c_cos
  , c_sleep
  , c_stdcos
  , c_tan
  , c_intMax
  , p_free
  , p_environ
  , callCb
  , mkCb
  , c_prim
  , c_labs
  , twice
  , neg
  ) where

import Foreign.C.String (CString)
import Foreign.C.Types (CDouble (..), CInt (..), CUInt (..))
import Foreign.Ptr (FunPtr, Ptr)
import GHC.Exts (Int#)

foreign import ccall unsafe "sin" c_sin :: Double -> Double

foreign import ccall safe "math.h cos" c_cos :: CDouble -> IO CDouble

foreign import ccall interruptible "sleep" c_sleep :: CUInt -> IO CUInt

foreign import stdcall "cos" c_stdcos :: Double -> Double

foreign import capi "math.h tan" c_tan :: CDouble -> CDouble

foreign import capi "limits.h value INT_MAX" c_intMax :: CInt

foreign import capi "math.h fabs" c_unusedCapi :: CDouble -> CDouble

foreign import ccall "&free" p_free :: FunPtr (Ptr () -> IO ())

foreign import ccall "&environ" p_environ :: Ptr (Ptr CString)

type Callback = CInt -> IO CInt

foreign import ccall "dynamic" callCb :: FunPtr Callback -> Callback

foreign import ccall "wrapper" mkCb :: Callback -> IO (FunPtr Callback)

foreign import ccall "wrapper" mkUnused :: Callback -> IO (FunPtr Callback)

foreign import prim "stg_vhcProbe" c_prim :: Int# -> Int#

foreign import ccall unsafe "labs" c_labs :: Int# -> Int#

foreign export ccall "vhc_twice" twice :: CInt -> CInt

foreign export ccall "vhc_neg" neg :: Int -> IO Int

twice :: CInt -> CInt
twice x = x * 2

neg :: Int -> IO Int
neg x = pure (negate x)
