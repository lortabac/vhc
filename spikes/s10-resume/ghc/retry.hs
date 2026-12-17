import Control.Concurrent
import Control.Exception
import System.IO.Unsafe
import Data.IORef
import System.IO

{-# NOINLINE mk #-}
mk :: IORef Int -> IORef Int -> MVar Int -> Int
mk pre post m = unsafePerformIO (do modifyIORef' pre (+1); v <- takeMVar m; modifyIORef' post (+1); return v)

main :: IO ()
main = do
  pre <- newIORef 0; post <- newIORef 0; m <- newEmptyMVar; done <- newEmptyMVar
  let x = mk pre post m
  a <- forkIO ((evaluate x >> putMVar done "finished?!") `catch` \e -> putMVar done (show (e :: AsyncException)))
  threadDelay 20000
  killThread a
  takeMVar done >>= hPutStrLn stderr
  putMVar m 42
  v <- evaluate x
  p <- readIORef pre; q <- readIORef post
  print ("retry", v, p, q)
