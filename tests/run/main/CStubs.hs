-- The program's own C stubs: capi imports (libc functions, a value,
-- and fdReady from ghc-internal's cbits through HsBase.h) and foreign
-- exports, called back from C through safe imports and through a
-- FunPtr.
{-# LANGUAGE CApiFFI #-}
module Main where

import Data.Int (Int64)
import Foreign.C.String (CString, withCString)
import Foreign.C.Types (CBool (..), CInt (..), CSize (..))
import Foreign.Ptr (FunPtr)

foreign import capi unsafe "stdlib.h abs" c_abs :: CInt -> CInt

foreign import capi "string.h strlen" c_strlen :: CString -> IO CSize

foreign import capi "limits.h value CHAR_BIT" charBit :: CInt

-- Defined in ghc-internal's cbits, not inline in the header.
foreign import capi "HsBase.h fdReady"
  c_fdReady :: CInt -> CBool -> Int64 -> CBool -> IO CInt

foreign export ccall "cstubs_triple" triple :: CInt -> IO CInt

foreign export ccall "cstubs_square" square :: CInt -> CInt

-- The exports again, called through their C names.
foreign import ccall safe "cstubs_triple" c_triple :: CInt -> IO CInt

foreign import ccall safe "cstubs_square" c_square :: CInt -> IO CInt

foreign import ccall "&cstubs_triple" p_triple :: FunPtr (CInt -> IO CInt)

foreign import ccall "dynamic" callTriple :: FunPtr (CInt -> IO CInt) -> CInt -> IO CInt

-- Prints a line, so the callback's output shows its place.
triple :: CInt -> IO CInt
triple n = do
  putStrLn ("triple " ++ show n)
  return (3 * n)

-- A pure export.
square :: CInt -> CInt
square n = n * n

main :: IO ()
main = do
  print (c_abs (-42))
  n <- withCString "hello, stubs" c_strlen
  print n
  print charBit
  -- stdout is ready for writing (a file or a pipe in the runs).
  r <- c_fdReady 1 1 0 0
  print r
  t <- c_triple 7
  print t
  s <- c_square 12
  print s
  d <- callTriple p_triple 5
  print d
