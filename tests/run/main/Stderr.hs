-- hPutStrLn stderr, hSetBuffering, hFlush.
module Main where

import System.IO

main :: IO ()
main = do
  hSetBuffering stdout NoBuffering
  putStr "a"
  hPutStrLn stderr "to stderr"
  hSetBuffering stdout (BlockBuffering Nothing)
  putStrLn "b"
  hFlush stdout
  hPutStr stderr "x\n"
