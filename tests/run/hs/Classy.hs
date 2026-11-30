-- vhc-run: areas names doubled vols sumAreas pap papUse over seqOk seqLazy seqBoom ctup ctupEq ctupSyn
{-# LANGUAGE NoImplicitPrelude, MagicHash, ConstraintKinds, GADTs, KindSignatures #-}
-- Type classes: a class with two methods (a dictionary), a subclass,
-- a unary class (no dictionary record), dictionary passing,
-- constraint tuples. Also PAPs, over-application and seq.
module Classy where

import GHC.Internal.Types
import GHC.Internal.Classes
import GHC.Internal.Prim
import GHC.Internal.Prim.Exception (raiseDivZero)

class Shape a where
  area :: a -> Int
  name :: a -> [Char]

class Shape a => Solid a where
  volume :: a -> Int -> Int

data Sq = Sq Int
data Rc = Rc Int Int

instance Shape Sq where
  area (Sq (I# s)) = I# (s *# s)
  name _ = "square"

instance Shape Rc where
  area (Rc (I# a) (I# b)) = I# (a *# b)
  name _ = "rect"

instance Solid Sq where
  volume x (I# h) = case area x of I# a -> I# (a *# h)

instance Solid Rc where
  volume x (I# h) = case area x of I# a -> I# (a *# h)

class Twice a where
  twice :: a -> a

instance Twice Int where
  twice (I# n) = I# (n *# 2#)

areas :: (Int, Int)
areas = (area (Sq (I# 3#)), area (Rc (I# 2#) (I# 5#)))

names :: ([Char], [Char])
names = (name (Sq (I# 1#)), name (Rc (I# 1#) (I# 1#)))

doubled :: Int
doubled = twice (twice (I# 5#))

vols :: (Int, Int)
vols = (volume (Sq (I# 2#)) (I# 10#), volume (Rc (I# 2#) (I# 3#)) (I# 2#))

-- Dictionary passing to a polymorphic function.
sumArea :: Shape a => [a] -> Int
sumArea [] = I# 0#
sumArea (s:ss) = case area s of I# a -> case sumArea ss of I# b -> I# (a +# b)
{-# NOINLINE sumArea #-}

sumAreas :: Int
sumAreas = sumArea [Sq (I# 1#), Sq (I# 2#), Sq (I# 3#)]

add3 :: Int -> Int -> Int -> Int
add3 (I# a) (I# b) (I# c) = I# (a +# b +# c)
{-# NOINLINE add3 #-}

pap :: Int -> Int
pap = add3 (I# 1#) (I# 2#)

papUse :: Int
papUse = pap (I# 10#)

-- Arity 1, returns a function: called with two args.
choose :: Bool -> Int -> Int
choose b = case b of
  True -> twice
  False -> pap
{-# NOINLINE choose #-}

over :: (Int, Int)
over = (choose True (I# 4#), choose False (I# 4#))

seqOk :: Int
seqOk = I# 1# `seq` I# 2#

seqLazy :: Int
seqLazy = (\_ -> I# 3#) (raiseDivZero :: Int)

seqBoom :: Int
seqBoom = (raiseDivZero :: Int) `seq` I# 4#

data Dict (c :: Constraint) where
  Dict :: c => Dict c

-- The pattern on Dict brings the constraint tuple's dictionary.
both :: Dict (Eq a, Ord a) -> a -> a -> (Bool, Bool)
both Dict x y = (x == y, x < y)

type EqOrd a = (Eq a, Ord a)

bothSyn :: Dict (EqOrd a) -> a -> a -> (Bool, Bool)
bothSyn Dict x y = (x /= y, x >= y)

ctup :: (Bool, Bool)
ctup = both Dict (I# 1#) (I# 2#)

ctupEq :: (Bool, Bool)
ctupEq = both Dict 'x' 'x'

ctupSyn :: (Bool, Bool)
ctupSyn = bothSyn Dict True False
