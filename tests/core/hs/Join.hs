-- vhc: -O1
{-# LANGUAGE MagicHash, UnboxedTuples #-}
-- Join points (spec 7.3): the desugarer's simple optimiser makes them
-- and the plugin demotes them to plain lets and letrecs. plugin.ss
-- compiles this file with the verbose option and checks the count.
module Join
  ( classify
  , pick
  , either2
  , sumTo
  , unlifted
  , pair
  ) where

import GHC.Exts (Int#, (+#))

-- A nested match whose failure branch is shared: both inner matches
-- fall through to the last equation.
classify :: Maybe Int -> Maybe Int -> Int
classify (Just 0) (Just y) = y
classify (Just x) Nothing = x
classify _ _ = 0

-- A local function, tail-called twice.
pick :: Bool -> Int -> Int
pick b n = let k m = m * n + 1 in if b then k 1 else k 2

-- A local value, returned twice: a nullary join point.
either2 :: Bool -> Bool -> Int -> Int
either2 b c n = let y = n * 2 in if b then y else if c then y else 0

-- A local loop, tail-called from itself and from the body: a
-- recursive join point. go needs its signature: without it go is
-- generalised and isn't a join point.
sumTo :: Int -> Int
sumTo n = go 0 n
  where
    go :: Int -> Int -> Int
    go acc k = if k == 0 then acc else go (acc + k) (k - 1)

-- A nullary join point of type Int#. The desugarer keeps the let
-- because +# is ok for speculation.
unlifted :: Bool -> Bool -> Int# -> Int#
unlifted b c n = let y = n +# 2# in if b then y else if c then y else 0#

-- The same with an unboxed tuple.
pair :: Bool -> Bool -> Int# -> (# Int#, Int# #)
pair b c n = let y = (# n, n #) in if b then y else if c then y else (# 0#, 0# #)
