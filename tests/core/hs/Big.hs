-- vhc: -O1
-- An INLINABLE function too big to inline: GHC gives its stable
-- unfolding the UnfNever guidance (unfnever). The body is a sum of
-- 20 terms (10 is already over the threshold).
module Big (big) where

big :: Int -> Int
big x =
  x * 1 + x * 2 + x * 3 + x * 4 + x * 5 + x * 6 + x * 7 + x * 8
    + x * 9 + x * 10 + x * 11 + x * 12 + x * 13 + x * 14 + x * 15
    + x * 16 + x * 17 + x * 18 + x * 19 + x * 20
{-# INLINABLE big #-}
