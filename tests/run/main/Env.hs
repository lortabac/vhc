-- setEnv, lookupEnv, unsetEnv.
module Main where

import System.Environment

main :: IO ()
main = do
  setEnv "VHC_TEST_VAR" "value"
  lookupEnv "VHC_TEST_VAR" >>= print
  lookupEnv "VHC_SURELY_UNSET" >>= print
  unsetEnv "VHC_TEST_VAR"
  lookupEnv "VHC_TEST_VAR" >>= print
