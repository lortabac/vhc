-- getLine, isEOF and getContents on a piped stdin (Interact.stdin,
-- whose last line has no newline).
module Main where

import System.IO

main :: IO ()
main = do
  l <- getLine
  putStrLn ("first: " ++ l)
  eof <- isEOF
  print eof
  rest <- getContents
  mapM_ (putStrLn . reverse) (lines rest)
  print (length (lines rest))
