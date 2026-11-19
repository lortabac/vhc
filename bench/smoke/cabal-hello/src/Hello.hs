-- The library part of cabal-hello: a Map of N keys and a digest of it.
module Hello (digest) where

import qualified Data.Map.Strict as Map

-- The size, the first and last keys and a sum of the Map's entries.
digest :: Int -> String
digest n = unwords [show (Map.size m), show lo, show hi, show s]
  where
    m = Map.fromList [((k * 7919) `mod` 10007, k) | k <- [1 .. n]]
    lo = fst (Map.findMin m)
    hi = fst (Map.findMax m)
    s = Map.foldlWithKey' (\acc key k -> (acc * 31 + key + k) `mod` 1000003) 0 m
