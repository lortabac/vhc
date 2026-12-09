-- Text.Printf to stdout and to a String.
module Main where

import Text.Printf

main :: IO ()
main = do
  printf "%d %s %5.2f %x %c\n" (42 :: Int) "str" (3.14159 :: Double) (255 :: Int) 'z'
  let s = printf "%03d|%-4s|" (7 :: Int) "ab" :: String
  putStrLn s
