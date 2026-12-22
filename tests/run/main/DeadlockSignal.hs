-- main blocks on an MVar that a StablePtr keeps alive, so the
-- deadlock step finds nothing. There is a Haskell handler on SIGALRM,
-- so the runtime waits for a signal (D297). ualarm sends one every
-- 0.2 s, and the handler fills the MVar (tryPutMVar: more than one
-- may run). A signal lost before the wait can't hang the program:
-- the next one comes.
module Main where

import Control.Concurrent.MVar
import Data.Dynamic (toDyn)
import Data.Word (Word8)
import Foreign.C.Types
import Foreign.ForeignPtr (ForeignPtr)
import Foreign.Ptr
import Foreign.StablePtr
import GHC.Conc.Signal (setHandler)
import System.IO

foreign import ccall unsafe "stg_sig_install"
  stg_sig_install :: CInt -> CInt -> Ptr () -> IO CInt
foreign import ccall unsafe "ualarm" c_ualarm :: CUInt -> CUInt -> IO CUInt

main :: IO ()
main = do
  m <- newEmptyMVar :: IO (MVar ())
  _ <- newStablePtr m
  let h :: ForeignPtr Word8 -> IO ()
      h _ = () <$ tryPutMVar m ()
  _ <- setHandler 14 (Just (h, toDyn h))
  _ <- stg_sig_install 14 (-4) nullPtr
  putStrLn "waiting"
  hFlush stdout
  _ <- c_ualarm 200000 200000
  takeMVar m
  putStrLn "woken by the signal handler"
