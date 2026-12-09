module Main (main) where

import Greet (greet)

main :: IO ()
main = do
  putStrLn (greet "cabal")
  print (sum [1 .. 10 :: Int])
