import Control.Concurrent
import Control.Exception
import System.IO.Unsafe
import System.IO

{-# NOINLINE mkX #-}
mkX :: MVar () -> MaskingState
mkX m = unsafePerformIO (takeMVar m >> getMaskingState)

{-# NOINLINE mkY #-}
-- a mask frame inside the region: (state right after the take, inside mask_; state after mask_ returned)
mkY :: MVar () -> (MaskingState, MaskingState)
mkY m = unsafePerformIO (do s0 <- mask_ (takeMVar m >> getMaskingState); s1 <- getMaskingState; return (s0, s1))

-- Thread A evaluates thunk under wrap, gets killed while blocked, catches it.
killedIn :: IO () -> IO ()
killedIn body = do
  done <- newEmptyMVar
  a <- forkIO ((body >> putMVar done "A finished?!") `catch` \e -> putMVar done (show (e :: AsyncException)))
  threadDelay 20000
  killThread a
  r <- takeMVar done
  hPutStrLn stderr ("A: " ++ r)

main :: IO ()
main = do
  hSetBuffering stdout LineBuffering
  -- Row 1: A unmasked, B in mask_
  do m <- newEmptyMVar
     let x = mkX m
     killedIn (evaluate x >> return ())
     putMVar m ()
     (s, s2) <- mask_ (do s <- evaluate x; s2 <- getMaskingState; return (s, s2))
     s3 <- getMaskingState
     print ("A0 B2", s, s2, s3)
  -- Row 2: A in mask_, B unmasked
  do m <- newEmptyMVar
     let x = mkX m
     killedIn (mask_ (evaluate x) >> return ())
     putMVar m ()
     s <- evaluate x
     s2 <- getMaskingState
     print ("A2 B0", s, s2)
  -- Row 3: A unmasked with a mask_ inside the thunk; B in uninterruptibleMask_
  do m <- newEmptyMVar
     let y = mkY m
     killedIn (evaluate y >> return ())
     putMVar m ()
     (s, s2) <- uninterruptibleMask_ (do s <- evaluate y; s2 <- getMaskingState; return (s, s2))
     s3 <- getMaskingState
     print ("A0(mask_ inside) B1", s, s2, s3)
  -- Row 4: same y, B unmasked
  do m <- newEmptyMVar
     let y = mkY m
     killedIn (evaluate y >> return ())
     putMVar m ()
     s <- evaluate y
     s2 <- getMaskingState
     print ("A0(mask_ inside) B0", s, s2)
