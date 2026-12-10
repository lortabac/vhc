-- Data.List, list comprehensions, enumFromTo. At -O1 the rules turn
-- list literals into build.
module Main where

import Data.List

main :: IO ()
main = do
  let xs = [5, 3, 9, 1, 3, 7] :: [Int]
  print (sort xs, nub xs, reverse xs, sum xs, product xs, maximum xs)
  print (sortBy (\a b -> compare b a) xs, group (sort xs), partition even xs)
  print (foldl' (+) 0 [1 .. 100000 :: Int], take 5 (iterate (* 2) 1) :: [Int])
  print (zip3 "abc" [1 :: Int ..] [True, False], lookup 2 (zip [1 :: Int ..] "xyz"))
  print (intercalate ", " ["a", "b"], words " hi  there ", unwords ["x", "y"],
         lines "a\nb\n")
  print (isPrefixOf "ab" "abc", isInfixOf "bc" "abcd", transpose ["abc", "de"],
         subsequences [1, 2, 3 :: Int])
  print ([x * y | x <- [1 .. 3], y <- [x .. 3], odd (x + y)] :: [Int])
  print (splitAt 2 xs, span (< 9) xs, replicate 3 'z', concatMap show [1, 2, 3 :: Int])
