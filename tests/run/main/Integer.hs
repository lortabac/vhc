-- Big Integers: *, div, mod, quot, rem, gcd, lcm, ^, product.
module Main where

main :: IO ()
main = do
  let a = 2 ^ 128 + 1 :: Integer
      b = 3 ^ 50 :: Integer
  print (a * b, a `div` b, a `mod` b, gcd a b, lcm 12 (18 :: Integer))
  print (negate a `div` 7, negate a `mod` 7, negate a `quot` 7, negate a `rem` 7)
  print (product [1 .. 25 :: Integer])
  print (fromIntegral (maxBound :: Int) + 1 :: Integer)
