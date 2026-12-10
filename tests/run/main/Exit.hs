-- exitWith and exitSuccess as exceptions, finally, the exit status.
module Main where

import Control.Exception
import System.Exit

main :: IO ()
main = do
  r <- try (exitWith (ExitFailure 2))
  print (r :: Either ExitCode ())
  r2 <- try (exitSuccess `finally` putStrLn "cleanup 1")
  print (r2 :: Either ExitCode ())
  (putStrLn "in" >> exitWith (ExitFailure 3)) `finally` putStrLn "cleanup 2"
  putStrLn "not reached"
