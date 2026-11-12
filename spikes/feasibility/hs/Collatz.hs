-- Strict Int loop: longest Collatz chain below 3 million.
module Main (main) where

collatzLen :: Int -> Int
collatzLen n0 = go n0 1
  where
    go 1 acc = acc
    go m acc = go (if even m then m `quot` 2 else 3 * m + 1) (acc + 1)

loop :: Int -> Int -> Int -> Int
loop i lim best
  | i > lim   = best
  | otherwise = loop (i + 1) lim (max best (collatzLen i))

main :: IO ()
main = print (loop 1 5000000 0)
