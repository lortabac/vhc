-- getCPUTime and getMonotonicTime; prints only "ok".
module Main where

import GHC.Clock
import System.CPUTime

main :: IO ()
main = do
  t <- getCPUTime
  m1 <- getMonotonicTime
  m2 <- getMonotonicTime
  putStrLn (if t >= 0 && m2 >= m1 then "ok" else "bad")
