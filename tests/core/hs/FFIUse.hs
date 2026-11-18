-- vhc: -O1
-- A "wrapper" import and a capi import, both not exported, each used
-- once by an exported function. GHC keeps their bindings, so there is
-- one fwrapper and the capi call shows its C name and header (D169).
{-# LANGUAGE CApiFFI #-}
module FFIUse (mkInc, cubeRoot) where

import Foreign.C.Types (CDouble (..), CInt (..))
import Foreign.Ptr (FunPtr)

type Callback = CInt -> IO CInt

foreign import ccall "wrapper" mkCb :: Callback -> IO (FunPtr Callback)

foreign import capi "math.h cbrt" c_cbrt :: CDouble -> CDouble

mkInc :: IO (FunPtr Callback)
mkInc = mkCb (\x -> pure (x + 1))

cubeRoot :: CDouble -> CDouble
cubeRoot x = c_cbrt x + 1
