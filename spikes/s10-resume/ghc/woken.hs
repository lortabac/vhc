-- Difference 3: A is woken with the take done (runnable, mask 0), then killed.
import Control.Concurrent
import Control.Exception
import System.IO.Unsafe
import Data.IORef
import System.IO

{-# NOINLINE mk #-}
mk :: IORef Int -> IORef Int -> IORef Int -> MVar Int -> Int
mk pre post tk m = unsafePerformIO (do modifyIORef' pre (+1); modifyIORef' tk (+1); v <- takeMVar m; modifyIORef' post (+1); return v)

main :: IO ()
main = do
  pre <- newIORef 0; post <- newIORef 0; tk <- newIORef 0; m <- newEmptyMVar; done <- newEmptyMVar
  let x = mk pre post tk m
  a <- forkIO ((evaluate x >> putMVar done "finished?!") `catch` \e -> putMVar done (show (e :: AsyncException)))
  threadDelay 20000
  putMVar m 42
  killThread a
  takeMVar done >>= hPutStrLn stderr
  v <- evaluate x
  e <- isEmptyMVar m
  p <- readIORef pre; q <- readIORef post; t <- readIORef tk
  print ("woken", v, p, q, t, e)
