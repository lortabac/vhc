{-# LANGUAGE DefaultSignatures #-}
-- A class with default methods, a CAF and a strict constructor, for
-- Default (spec 14 item 25). GHC's optimized $dm bodies and cfg name
-- binders that no desugared Core has (base's fromJust1, cfg2 here).
-- Default0/Lib.hs is the same file, at -O0.
module Default.Lib
  ( C (..)
  , Cfg (..)
  , DL (..)
  , S (..)
  , cfg
  , runDL
  , single
  ) where

import Data.Maybe (fromJust)

-- A difference list.
newtype DL a = DL ([a] -> [a])

-- One item.
single :: a -> DL a
single x = DL (x :)

-- The list.
runDL :: DL a -> [a]
runDL (DL f) = f []

-- m calls an imported function, items one of this module, n has a
-- default signature, p an INLINE pragma.
class C a where
  m :: Int -> a -> Int
  m i _ = fromJust (lookup i [(1, 2)])
  items :: a -> [Int]
  items _ = runDL (single 1)
  n :: a -> String
  default n :: Show a => a -> String
  n = show
  p :: Int -> a -> Int
  p i _ = i + 1
  {-# INLINE p #-}

-- A record for the CAF.
data Cfg = Cfg [Int] String

-- A CAF: at -O1 GHC floats its parts out to cfg1, cfg2...
cfg :: Cfg
cfg = Cfg (map (* 2) [1 .. 10]) (show (42 :: Int))

-- A strict field: S has a wrapper $WS.
data S = S !Int
