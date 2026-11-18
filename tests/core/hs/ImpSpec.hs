-- vhc: -O1
-- SPECIALISE pragmas for imported functions (D114): each one is a spec
-- request, and GHC's own copy and rule are not exported. A new-form
-- pragma, an old-form one with two types (two requests, GHC warns), an
-- INLINE one with a phase, one with a wildcard (a type variable in
-- the binders) and one with a type forall (its dictionary comes before
-- the type variable in spe_bndrs). And a user rule on an imported
-- function, which is kept.
-- ImpSpec0 is the same at -O0.
module ImpSpec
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
