-- b-vector's helpers (P/S03.T11): a counter-based splitmix64, random
-- doubles and graphs, union-find, labelling canon, FNV-1a hashes.
module VGen (mix64, rnd, dbls, G, graph, uf, canon, fnvI, hI, hD, hM) where

import Control.Monad (when)
import Control.Monad.ST (runST)
import Data.Bits (shiftR, xor)
import qualified Data.Vector.Unboxed as U
import qualified Data.Vector.Unboxed.Mutable as UM
import Data.Word (Word64)
import GHC.Float (castDoubleToWord64)

-- splitmix64's finaliser, used counter style: value i of stream s
mix64 :: Word64 -> Word64
mix64 z0 = z2 `xor` (z2 `shiftR` 31)
  where
    z1 = (z0 `xor` (z0 `shiftR` 30)) * 0xbf58476d1ce4e5b9
    z2 = (z1 `xor` (z1 `shiftR` 27)) * 0x94d049bb133111eb

rnd :: Word64 -> Int -> Word64
rnd s i = mix64 (s + fromIntegral (i + 1) * 0x9e3779b97f4a7c15)

-- n doubles in (0,1], exact 53-bit fractions
dbls :: Word64 -> Int -> U.Vector Double
dbls s n = U.generate n (\i -> fromIntegral (rnd s i `shiftR` 11 + 1) / 9007199254740992)

type G = (Int, U.Vector Int, U.Vector Int)

-- e edges on v vertices, (lo, hi) with lo < hi, unsorted, maybe repeated
graph :: Word64 -> Int -> Int -> G
graph s e v = (v, U.map fst ps, U.map snd ps)
  where
    ps = U.generate e edge
    edge i =
      let a = fromIntegral (rnd s (2 * i) `mod` fromIntegral v)
          b = (a + 1 + fromIntegral (rnd s (2 * i + 1) `mod` fromIntegral (v - 1))) `mod` v
       in (min a b, max a b)

-- union-find with path halving: the root of each vertex
uf :: G -> U.Vector Int
uf (v, as, bs) = runST $ do
  p <- U.thaw (U.enumFromN 0 v)
  let find x = do
        y <- UM.read p x
        if y == x then pure x else do
          z <- UM.read p y
          UM.write p x z
          if z == y then pure y else find z
  U.forM_ (U.zip as bs) $ \(a, b) -> do
    ra <- find a
    rb <- find b
    when (ra /= rb) $ UM.write p (max ra rb) (min ra rb)
  U.generateM v find

-- a labelling -> the smallest vertex of each class
canon :: Int -> U.Vector Int -> U.Vector Int
canon n lab = U.backpermute (U.accumulate min (U.replicate n maxBound) (U.imap (\i l -> (l, i)) lab)) lab

fnvI :: Word64 -> Int -> Word64
fnvI h x = (h `xor` fromIntegral x) * 0x100000001b3

hI :: U.Vector Int -> Word64 -> Word64
hI v h = U.foldl' fnvI (fnvI h (U.length v)) v

hD :: U.Vector Double -> Word64 -> Word64
hD v h = U.foldl' (\a d -> fnvI a (fromIntegral (castDoubleToWord64 d))) (fnvI h (U.length v)) v

hM :: Maybe Int -> Word64 -> Word64
hM m h = maybe (fnvI h (-1)) (fnvI h) m
