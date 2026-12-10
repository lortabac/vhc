-- mkWeakIORef, deRefWeak, finalize (runs the finalizer now),
-- StableName.
module Main where

import Data.IORef
import System.Mem.StableName
import System.Mem.Weak

main :: IO ()
main = do
  r <- newIORef (1 :: Int)
  w <- mkWeakIORef r (putStrLn "finalized")
  m <- deRefWeak w
  case m of
    Just r' -> readIORef r' >>= print
    Nothing -> putStrLn "gone"
  finalize w
  s1 <- makeStableName r
  s2 <- makeStableName r
  print (s1 == s2, eqStableName s1 s2)
