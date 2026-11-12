-- Turner's lazy sieve: thunk- and closure-heavy.
module Main (main) where

primes :: [Int]
primes = sieve [2..]
  where sieve (p:xs) = p : sieve [x | x <- xs, x `mod` p /= 0]

main :: IO ()
main = print (primes !! 12000)
