-- The runner's test of a cabal project (P/S01.T03): prints a digest of
-- a Map of N keys, built in the library.
module Main (main) where

import Hello (digest)
import System.Environment (getArgs)

main :: IO ()
main = do
  args <- getArgs
  n <- case args of
    [a] -> return (read a :: Int)
    _ -> fail "usage: cabal-hello N"
  putStrLn (digest n)
