-- An arg whose head is a case (M3/S07.T02, D255): where-bound case
-- funs used once, so GHC inlines them into f (g x), veritas's shape.
-- f (g x) is itself an arg (of glue, plus): else GHC let-binds g x.
-- bump's g x is an Int#.
{-# LANGUAGE MagicHash #-}
module Main (main) where

import GHC.Exts (Int (I#), Int#, (+#), (*#))
import Numeric (showHex)

data Kind = Dec | Hex | Neg

data Mode = Plain | Bracket | Twice

{-# NOINLINE render #-}
render :: Kind -> Mode -> Int -> String
render kind mode n = glue (out (fmt n)) "."
  where
    out = case mode of
      Plain -> id
      Bracket -> \s -> "[" ++ s ++ "]"
      Twice -> \s -> s ++ s
    fmt = case kind of
      Dec -> show
      Hex -> \m -> showHex m ""
      Neg -> \m -> show (negate m)

{-# NOINLINE glue #-}
glue :: String -> String -> String
glue a b = a ++ b

{-# NOINLINE bump #-}
bump :: Bool -> Bool -> Int -> Int
bump k m (I# x) = plus (outU (inU x)) 0
  where
    outU :: Int# -> Int
    outU = case k of
      True -> \y -> I# (y +# 1#)
      False -> \y -> I# (y *# 2#)
    inU :: Int# -> Int#
    inU = case m of
      True -> \y -> y *# 10#
      False -> \y -> y +# 3#

{-# NOINLINE plus #-}
plus :: Int -> Int -> Int
plus a b = a + b

main :: IO ()
main = do
  mapM_ putStrLn [render k m n | k <- [Dec, Hex, Neg], m <- [Plain, Bracket, Twice],
                                 n <- [5, 255]]
  print [bump k m 7 | k <- [True, False], m <- [True, False]]
