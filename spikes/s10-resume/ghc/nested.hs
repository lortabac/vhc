import Control.Concurrent
import Control.Exception
import System.IO.Unsafe
import Data.IORef
import System.IO
import System.Environment

tick :: IORef [String] -> String -> IO ()
tick ref s = atomicModifyIORef' ref (\l -> (s:l, ()))

{-# NOINLINE mkR #-}
mkR :: IORef [String] -> MVar Int -> Int
mkR ref m = unsafePerformIO (do tick ref "r-pre"; v <- takeMVar m; tick ref "r-post"; return v)

{-# NOINLINE mkT1 #-}
mkT1 :: IORef [String] -> Int -> Int
mkT1 ref r = unsafePerformIO (do tick ref "t1-pre"; v <- evaluate r; tick ref "t1-post"; return (v + 1))

{-# NOINLINE mkB1 #-}
mkB1 :: IORef [String] -> Int -> Int
mkB1 ref r = unsafePerformIO (do tick ref "b1-pre"; v <- evaluate r; tick ref "b1-post"; return (v + 10))

killedIn :: String -> IO () -> IO ()
killedIn who body = do
  done <- newEmptyMVar
  a <- forkIO ((body >> putMVar done (who ++ " finished?!")) `catch` \e -> putMVar done (who ++ ": " ++ show (e :: AsyncException)))
  threadDelay 20000
  killThread a
  takeMVar done >>= hPutStrLn stderr

main :: IO ()
main = do
  [order] <- getArgs
  ref <- newIORef []; m <- newEmptyMVar
  let r = mkR ref m
      t1 = mkT1 ref r
      b1 = mkB1 ref r
  -- A: t1 ⊃ r, killed in r's takeMVar
  killedIn "A" (evaluate t1 >> return ())
  -- B: b1 ⊃ r (resumed), killed in r's retried takeMVar
  killedIn "B" (evaluate b1 >> return ())
  outC <- newEmptyMVar; outD <- newEmptyMVar
  let c = forkIO (evaluate t1 >>= putMVar outC)
      d = forkIO (evaluate b1 >>= putMVar outD)
  if order == "CD" then c >> d >> return () else d >> c >> return ()
  threadDelay 20000
  putMVar m 5
  vc <- takeMVar outC; vd <- takeMVar outD
  l <- readIORef ref
  print ("nested", order, vc, vd, reverse l)
