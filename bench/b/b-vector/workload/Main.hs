{-# OPTIONS_GHC -Wall #-}
{-# LANGUAGE BangPatterns #-}
-- b-vector (P/S03.T11): vector 0.13.2.0's benchlib kernels (imported from
-- its tarball, compiled here, so fusion happens in these modules) on
-- inputs from our own splitmix64 (gen/). Per round r: new inputs (seed
-- and sizes depend on r), every kernel, checks, an FNV-1a hash of the
-- results.
-- `alloc N` prints the bytes each kernel allocates in round 1.
module Main (main) where

import Bench.Vector.Algo.AwShCC (awshcc)
import Bench.Vector.Algo.FindIndexR (findIndexR, findIndexR_manual, findIndexR_naive)
import Bench.Vector.Algo.HybCC (hybcc)
import Bench.Vector.Algo.Leaffix (leaffix)
import Bench.Vector.Algo.ListRank (listRank)
import Bench.Vector.Algo.MutableSet (mutableSet)
import Bench.Vector.Algo.Quickhull (quickhull)
import Bench.Vector.Algo.Rootfix (rootfix)
import Bench.Vector.Algo.Spectral (spectral)
import Bench.Vector.Algo.Tridiag (tridiag)
import Bench.Vector.TestData.ParenTree (parenTree)
import Control.Exception (evaluate)
import Control.Monad (foldM, unless, when)
import Data.Bits (shiftR)
import qualified Data.Vector.Mutable as MV
import qualified Data.Vector.Unboxed as U
import Data.Word (Word64)
import Numeric (showFFloat, showHex)
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.IO (hPutStrLn, stderr)
import System.Mem (getAllocationCounter)
import VGen

data In = In
  { xs, ys, ta, tb, tc, td, sp :: !(U.Vector Double)
  , g1, g2 :: !G
  , ls, rs :: !(U.Vector Int)
  , lrN :: !Int
  }

inputs :: Int -> Int -> IO In
inputs n r = do
  let s = 0x5eed + fromIntegral r
      v k = dbls (rnd s k) n
      g k e w = let (a, b, c) = graph (rnd s k) e w in b `seq` c `seq` (a, b, c)
      (l, rr) = parenTree (n + 2 * r)
  evaluate $ In (v 0) (v 1) (v 2) (U.map (2 +) (v 3)) (v 4) (v 5)
    (dbls (rnd s 6) (floor (sqrt (fromIntegral n :: Double))))
    (g 7 n (n `div` 10)) (g 8 (n `div` 4) (n `div` 4)) l rr (n + r)

-- copied from Spectral.hs (not exported)
evalA :: Int -> Int -> Double
evalA i j = 1 / fromIntegral (((i + j) * (i + j + 1)) `shiftR` 1 + (i + 1))

check :: String -> Bool -> IO ()
check name ok = unless ok $ die ("check failed: " ++ name)

die :: String -> IO a
die m = hPutStrLn stderr m >> exitFailure

-- comps g1, comps g2, hull points, findIndexR, mutableSet, hash
data Acc = Acc !Int !Int !Int !Int !Int !Word64

-- connected components: awshcc and hybcc agree (and, if full, union-find)
ccs :: Bool -> String -> G -> IO (Int, U.Vector Int, U.Vector Int)
ccs full name g@(v, _, _) = do
  let aw = awshcc g
      hy = hybcc g
      c = canon v hy
  check ("C7 awshcc/hybcc " ++ name) (canon v (U.take v aw) == c)
  when full $ check ("C7 union-find " ++ name) (canon v (uf g) == c)
  pure (U.sum (U.imap (\i l -> fromEnum (i == l)) c), aw, hy)

step :: Int -> MV.IOVector Int -> Acc -> Int -> IO Acc
step n vi (Acc k1 k2 hl fi st h0) r = do
  i <- inputs n r
  let m = lrN i
      lr = listRank m
  check "C1 listRank" (lr == U.enumFromTo 0 (m - 1))
  let p = (< 2e-5)
      fr = findIndexR (p, xs i)
      fm = findIndexR_manual (p, xs i)
      fv = findIndexR_naive (p, xs i)
  -- upstream's findIndexR_naive gives the index minus one
  check "C2 findIndexR" (fm /= Nothing && fr == fm && fv == fmap (subtract 1) fm)
  set <- mutableSet vi
  check "C3 mutableSet" (set == 5050)
  let so = spectral (sp i)
      k = U.length (sp i)
      row j = foldl' (+) 0 [evalA j c * u | (c, u) <- zip [0 ..] (U.toList (sp i))]
  check "C4 spectral" (and [so U.! j == row j | q <- [0 .. 15], let j = q * k `div` 16])
  let x = tridiag (ta i, tb i, tc i, td i)
      a j = if j == 0 then 0 else ta i U.! j * x U.! (j - 1)
      res j = abs (a j + tb i U.! j * x U.! j + tc i U.! j * x U.! (j + 1) - td i U.! j)
  -- upstream sets the last x to 0 and leaves the last row out
  check "C5 tridiag" (U.last x == 0 && U.all (\e -> not (isNaN e || isInfinite e)) x
                      && U.all (\j -> res j <= 1e-9) (U.enumFromN 0 (n - 1)))
  let (hx, hy) = quickhull (xs i, ys i)
      h = U.length hx
      pt j = (hx U.! (j `mod` h), hy U.! (j `mod` h))
      turn j = let ((x0, y0), (x1, y1), (x2, y2)) = (pt j, pt (j + 1), pt (j + 2))
                in (x1 - x0) * (y2 - y0) - (y1 - y0) * (x2 - x0)
      ts = map turn [0 .. h - 1]
  check "C6 quickhull" (h >= 3 && (all (> 0) ts || all (< 0) ts)
                        && U.all (\c -> c > 0 && c <= 1) (hx U.++ hy))
  (c1, aw1, hy1) <- ccs (r == 1) "g1" (g1 i)
  (c2, aw2, hy2) <- ccs (r == 1) "g2" (g2 i)
  let rf = rootfix (ls i, rs i)
      lf = leaffix (ls i, rs i)
  check "C8 rootfix/leaffix" (negate (U.sum lf) == U.sum rf + U.length (ls i))
  let hs = [hI lr, hI rf, hI lf, hI aw1, hI hy1, hI aw2, hI hy2, hD hx, hD hy, hD so, hD x,
            hM fr, hM fv, hM fm, flip fnvI set]
      !h1 = foldl' (flip ($)) h0 hs
  pure $! Acc (k1 + c1) (k2 + c2) (hl + h) (fi + maybe 0 id fm) (st + set) h1

-- bytes allocated by each kernel on round 1's inputs
allocs :: Int -> IO ()
allocs n = do
  vi <- MV.new n
  i <- inputs n 1
  let k name e act = do
        a0 <- getAllocationCounter
        _ <- act
        a1 <- getAllocationCounter
        let b = a0 - a1
        putStrLn (unwords [name, show b, showFFloat (Just 2) (fromIntegral b / fromIntegral e :: Double) ""])
      ev x = () <$ evaluate x
      p = (< 2e-5)
      ne = U.length (ls i)
      sq = U.length (sp i)
  k "listRank" (lrN i) (ev (listRank (lrN i)))
  k "rootfix" ne (ev (rootfix (ls i, rs i)))
  k "leaffix" ne (ev (leaffix (ls i, rs i)))
  k "awshcc" n (ev (awshcc (g1 i)))
  k "hybcc" n (ev (hybcc (g1 i)))
  k "quickhull" n (ev (quickhull (xs i, ys i)))
  k "spectral" (sq * sq) (ev (spectral (sp i)))
  k "tridiag" n (ev (tridiag (ta i, tb i, tc i, td i)))
  k "findIndexR" n (ev (maybe 0 id (findIndexR (p, xs i))))
  k "findIndexR_naive" n (ev (maybe 0 id (findIndexR_naive (p, xs i))))
  k "findIndexR_manual" n (ev (maybe 0 id (findIndexR_manual (p, xs i))))
  k "mutableSet" (100 * n) (ev =<< mutableSet vi)

num :: String -> Maybe Int
num s = case reads s of
  [(x, "")] -> Just x
  _ -> Nothing

main :: IO ()
main = do
  args <- getArgs
  case args of
    [a, b] | Just n <- num a, Just rounds <- num b, n >= 100000, rounds >= 1 -> do
      vi <- MV.new n
      Acc c1 c2 hl fi st h <- foldM (step n vi) (Acc 0 0 0 0 0 0xcbf29ce484222325) [1 .. rounds]
      putStrLn $ unwords
        [ "n", show n, "rounds", show rounds, "comps", show c1, show c2, "hull", show hl
        , "fir", show fi, "set", show st, "fnv", showHex h "" ]
    ["alloc", a] | Just n <- num a, n >= 100000 -> allocs n
    _ -> die "usage: b-vector N ROUNDS | b-vector alloc N (N >= 100000)"
