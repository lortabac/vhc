-- Overloaded INLINABLE functions for ImpSpec and ImpSpec0 to
-- specialise. Without INLINABLE GHC has no unfolding to specialise and
-- drops the pragma.
module ImpSpec.Lib
  ( plusTwo
  , sumSq
  , scale
  ) where

-- One dictionary.
plusTwo :: Num a => a -> a
plusTwo x = x + 2
{-# INLINABLE plusTwo #-}

-- Two dictionaries, one type variable.
sumSq :: (Num a, Ord a) => [a] -> a
sumSq = go 0
  where
    go acc [] = acc
    go acc (x : xs)
      | x > 0 = go (acc + x * x) xs
      | otherwise = go acc xs
{-# INLINABLE sumSq #-}

-- Two type variables.
scale :: (Integral i, Num a) => i -> a -> a
scale n x = fromIntegral n * x
{-# INLINABLE scale #-}
