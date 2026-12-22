module Main where

-- Finalizers run by the collector: addFinalizer, then performMajorGC,
-- then main waits on an MVar the finalizer fills. A weak whose key
-- died gives Nothing. A ForeignPtr with finalizerFree (its free runs
-- at a collection or at exit, with no output).

import Control.Concurrent.MVar
import Data.IORef
import Data.Word (Word8)
import Foreign.ForeignPtr
import Foreign.Marshal.Alloc (finalizerFree, mallocBytes)
import Foreign.Storable
import System.Mem (performMajorGC)
import System.Mem.Weak

-- The keys live only here, so they are dead once it returns.
{-# NOINLINE setup #-}
setup :: MVar String -> IO (Weak (IORef Int))
setup done = do
  r1 <- newIORef (1 :: Int)
  addFinalizer r1 (putMVar done "finalizer ran")
  r2 <- newIORef 2
  w <- mkWeakIORef r2 (return ())
  m <- deRefWeak w
  case m of
    Nothing -> putStrLn "weak dead too soon"
    Just r -> readIORef r >>= \n -> putStrLn ("weak alive: " ++ show n)
  -- r2 lives until here, so a collection before the check can't kill
  -- it.
  _ <- readIORef r2
  return w

main :: IO ()
main = do
  done <- newEmptyMVar
  w <- setup done
  p <- mallocBytes 16
  fp <- newForeignPtr finalizerFree p :: IO (ForeignPtr Word8)
  withForeignPtr fp $ \q -> do
    poke q 42
    peek q >>= print
  performMajorGC
  takeMVar done >>= putStrLn
  m <- deRefWeak w
  putStrLn (maybe "weak dead after the GC" (const "weak still alive") m)
  putStrLn "end"
