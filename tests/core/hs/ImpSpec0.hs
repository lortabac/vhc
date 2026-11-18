-- vhc: -O1
{-# OPTIONS_GHC -O0 #-}
-- ImpSpec's body at -O0 (D69): GHC drops imported SPECIALISE pragmas,
-- so there is no spec request. OPTIONS_GHC, not the vhc line, so the
-- helper ImpSpec.Lib still compiles at -O1 and gives the same Core as
-- for ImpSpec.
module ImpSpec0
  ( a
  , b
  , c
  , d
  , two
  ) where

import ImpSpec.Lib (plusTwo, scale, sumSq)

{-# SPECIALISE plusTwo @Int #-}
{-# SPECIALISE sumSq :: [Int] -> Int, [Double] -> Double #-}
{-# SPECIALISE INLINE [1] scale :: Int -> Double -> Double #-}
{-# SPECIALISE scale @_ @Double #-}
{-# SPECIALISE forall a. forall. scale @Int @a #-}

a :: Int -> Int
a = plusTwo

b :: [Int] -> Int
b = sumSq

c :: [Double] -> Double
c = sumSq

d :: Int -> Double -> Double
d = scale

-- A user rule on an imported function, with a top-level binder on the
-- right: it is not GHC's copy, so it stays.
two :: Int -> Int
two x = x + 2
{-# NOINLINE two #-}

{-# RULES "plusTwo/two" forall x. plusTwo x = two x #-}

-- A list literal in the call: with rewrite rules off it is a cons
-- list, not build.
{-# SPECIALISE forall x. sumSq @Int [x, x] #-}
