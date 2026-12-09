-- unsafePerformIO in a NOINLINE top runs once; unsafeInterleaveIO
-- runs when forced.
module Main where

import Data.IORef
import System.IO.Unsafe

-- A global counter.
counter :: IORef Int
counter = unsafePerformIO (newIORef 0)
{-# NOINLINE counter #-}

-- Bumps the counter once, however often it is used.
shared :: Int
shared = unsafePerformIO (modifyIORef counter (+ 1) >> readIORef counter)
{-# NOINLINE shared #-}

main :: IO ()
main = do
  print (shared + shared)
  readIORef counter >>= print
  x <- unsafeInterleaveIO (putStrLn "forced" >> pure (5 :: Int))
  putStrLn "before"
  print x
