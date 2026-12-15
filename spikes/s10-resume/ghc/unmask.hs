-- Case 6 unmask rows: B masked with a pending throwTo forces y; y's mask_ exit unmasks inside the region.
import Control.Concurrent
import Control.Exception
import System.IO.Unsafe
import System.IO

{-# NOINLINE mkY #-}
mkY :: MVar () -> (MaskingState, MaskingState)
mkY m = unsafePerformIO (do s0 <- mask_ (takeMVar m >> getMaskingState); s1 <- getMaskingState; return (s0, s1))

main :: IO ()
main = do
  m <- newEmptyMVar
  let y = mkY m
  done <- newEmptyMVar
  a <- forkIO ((evaluate y >> putMVar done "A finished?!") `catch` \e -> putMVar done ("A: " ++ show (e :: AsyncException)))
  threadDelay 20000
  killThread a
  takeMVar done >>= hPutStrLn stderr
  putMVar m ()
  ready <- newEmptyMVar; bout <- newEmptyMVar
  b <- forkIO (mask_ (do putMVar ready (); yield; yield; yield; r <- evaluate y; putMVar bout ("B got " ++ show r))
                 `catch` \e -> putMVar bout ("B caught " ++ show (e :: ErrorCall)))
  takeMVar ready
  throwTo b (ErrorCall "late")
  takeMVar bout >>= putStrLn
  ev <- newEmptyMVar
  _ <- forkIO (evaluate y >>= putMVar ev)
  r <- takeMVar ev
  print ("E", r)
