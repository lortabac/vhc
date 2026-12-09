-- writeFile, appendFile, readFile, withFile, hGetLine, hIsEOF in the
-- working dir; readFile of a missing file.
module Main where

import Control.Exception
import System.IO
import System.IO.Error

main :: IO ()
main = do
  let f = "files-test.txt"
  writeFile f "one\ntwo\n"
  appendFile f "three\n"
  s <- readFile f
  length s `seq` putStr s
  withFile f ReadMode $ \h -> do
    l <- hGetLine h
    putStrLn l
    e <- hIsEOF h
    print e
  h <- openFile f WriteMode
  hPutStrLn h "x"
  hClose h
  readFile f >>= putStr
  r <- try (readFile "no-such-file")
  case r of
    Left e -> print (isDoesNotExistError e)
    Right _ -> putStrLn "read it"
