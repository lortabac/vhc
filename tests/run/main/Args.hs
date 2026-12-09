-- getArgs (from Args.args) and getProgName.
module Main where

import System.Environment

main :: IO ()
main = do
  getArgs >>= print
  getProgName >>= putStrLn
