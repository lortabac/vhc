-- Data.Char on non-ASCII text; UTF-8 output.
module Main where

import Data.Char

main :: IO ()
main = do
  print (map toUpper "héllo wörld", map toLower "ÀÉÎ", ord 'é', chr 955)
  print (isAlpha 'λ', isDigit '7', isSpace '\t', isUpper 'É', isPunctuation '!',
         generalCategory 'a')
  putStrLn "λ → ∀ ✓"
  print (digitToInt 'f', intToDigit 11, map ord "aé€😀")
