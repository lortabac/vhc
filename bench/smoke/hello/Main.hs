-- The runner's own test (P/S01.T02): a word count of stdin, then N
-- keys of a Map, in key order (not insertion order).
module Main (main) where

import qualified Data.Map.Strict as Map
import System.Environment (getArgs)

main :: IO ()
main = do
  args <- getArgs
  n <- case args of
    [a] -> return (read a :: Int)
    _ -> fail "usage: hello N"
  putStrLn "Besançon — Vesontio"
  input <- getContents
  let counts = Map.fromListWith (+) [(w, 1 :: Int) | w <- words input]
  mapM_ (\(w, c) -> putStrLn (w ++ " " ++ show c)) (Map.toList counts)
  let keys = Map.fromList [((k * 7919) `mod` 10007, k) | k <- [1 .. n]]
  mapM_ (\(key, k) -> putStrLn (show key ++ " " ++ show k)) (Map.toList keys)
