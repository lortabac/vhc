-- vhc-run: eqC neC ltC cmpC maxC minC eqP ltP cmpP maxP eqS neS ltS cmpS maxS minS
{-# LANGUAGE NoImplicitPrelude, MagicHash, StandaloneDeriving #-}
-- Derived Eq and Ord, with the classes of GHC.Internal.Classes. A
-- derived Eq on a sum with fields needs patError (not in the 11
-- modules), so Shape has its own Eq and a derived Ord.
module Derive where

import GHC.Internal.Types
import GHC.Internal.Classes

data Color = Red | Green | Blue deriving (Eq, Ord)

data P = P Int Char deriving (Eq, Ord)

data Shape = Dot | Circle Int | Rect Int Int

instance Eq Shape where
  Dot == Dot = True
  Circle a == Circle b = a == b
  Rect a b == Rect c d = a == c && b == d
  _ == _ = False

deriving instance Ord Shape

eqC :: Bool
eqC = Green == Green

neC :: Bool
neC = Green /= Blue

ltC :: Bool
ltC = Red < Blue

cmpC :: Ordering
cmpC = compare Blue Green

maxC :: Color
maxC = max Red Blue

minC :: Color
minC = min Green Blue

eqP :: Bool
eqP = P (I# 1#) 'a' == P (I# 1#) 'b'

ltP :: Bool
ltP = P (I# 1#) 'z' < P (I# 2#) 'a'

cmpP :: Ordering
cmpP = compare (P (I# 2#) 'a') (P (I# 2#) 'a')

maxP :: P
maxP = max (P (I# -1#) 'x') (P (I# -1#) 'y')

eqS :: Bool
eqS = Rect (I# 1#) (I# 2#) == Rect (I# 1#) (I# 2#)

neS :: Bool
neS = Circle (I# 1#) /= Dot

ltS :: Bool
ltS = Circle (I# 9#) < Rect (I# 0#) (I# 0#)

cmpS :: Ordering
cmpS = compare (Rect (I# 1#) (I# 3#)) (Rect (I# 1#) (I# 2#))

maxS :: Shape
maxS = max (Circle (I# -3#)) Dot

minS :: Shape
minS = min (Rect (I# 4#) (I# 5#)) (Rect (I# 4#) (I# -5#))
