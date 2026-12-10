-- IORef: modifyIORef', atomicModifyIORef', atomicWriteIORef.
module Main where

import Control.Monad
import Data.IORef

main :: IO ()
main = do
  r <- newIORef (0 :: Int)
  forM_ [1 .. 1000] $ \i -> modifyIORef' r (+ i)
  readIORef r >>= print
  v <- atomicModifyIORef' r (\x -> (x * 2, x + 1))
  print v
  readIORef r >>= print
  writeIORef r 7
  atomicWriteIORef r 8
  readIORef r >>= print
