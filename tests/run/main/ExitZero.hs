-- exitSuccess not caught: the top handler exits with 0 and flushes
-- stdout.
module Main where

import System.Exit

main :: IO ()
main = do
  putStr "no newline before exit"
  _ <- exitSuccess
  putStrLn "not reached"
