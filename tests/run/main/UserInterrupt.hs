-- A SIGINT (raise) while main sleeps: base's RST handler throws
-- UserInterrupt to main, which catches it (D296). The handler is
-- reset after the first SIGINT, so the second one kills: exit 130.
module Main where

import Control.Concurrent (threadDelay)
import Control.Exception
import Foreign.C.Types (CInt (..))
import System.IO

foreign import ccall unsafe "raise" c_raise :: CInt -> IO CInt

main :: IO ()
main = do
  r <- try (c_raise 2 >> threadDelay 2000000)
  case r of
    Left UserInterrupt -> putStrLn "caught UserInterrupt"
    Left e -> putStrLn ("other: " ++ show e)
    Right () -> putStrLn "no exception"
  hFlush stdout
  _ <- c_raise 2
  threadDelay 2000000
  putStrLn "still alive"
