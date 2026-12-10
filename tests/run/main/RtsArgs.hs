-- An RTS block in the args (RtsArgs.args): getArgs doesn't see it,
-- getFullArgs does. +RTS -RTS is empty, so GHC takes it with no
-- -rtsopts; after --RTS, +RTS is a program arg.
module Main where

import GHC.Environment (getFullArgs)
import System.Environment

main :: IO ()
main = do
  getArgs >>= print
  getFullArgs >>= print . drop 1
