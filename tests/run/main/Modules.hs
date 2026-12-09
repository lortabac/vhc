-- A program with two modules: Lib is in Modules/.
module Main where

import Lib

main :: IO ()
main = do
  putStrLn (greet "modules")
  print (bump (Counter 1), bump (Counter 1) == Counter 2)
