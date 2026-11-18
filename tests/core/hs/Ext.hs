-- vhc: -O1
-- The externals section (spec 6.1, Externals; D167). Uses from the
-- helper Ext/Lib: a newtype through coerce, a closed family in a
-- signature, a match on a data instance, a promoted constructor, a
-- record selector, a class method, an instance and a constructor.
-- Also a case on an unboxed sum with a primop, a foreign export whose
-- TYPE names Double, which no other entry names, and an instance of
-- Lib's family Slot, which only its axiom names.
{-# LANGUAGE DataKinds #-}
{-# LANGUAGE MagicHash #-}
{-# LANGUAGE TypeFamilies #-}
{-# LANGUAGE UnboxedSums #-}
module Ext
  ( ageInt
  , pick
  , dfInt
  , red
  , getX
  , greet
  , boolName
  , origin
  , sumInc
  , wire
  ) where

import Data.Coerce (coerce)
import Data.Proxy (Proxy (..))
import GHC.Exts (Int (I#), Int#, (+#))

import Ext.Lib (Age (..), Color (..), DF (..), Named (..), P (..), Pick, Slot, Wire)

-- A cast by Age's axiom.
ageInt :: Age -> Int
ageInt = coerce

-- A closed family, not reduced in the signature.
pick :: Pick Int -> Pick Int
pick x = x

-- A match on the data instance's constructors.
dfInt :: DF Int -> Int
dfInt d = case d of
  DFInt n -> n
  DFNone -> 0

-- 'Red in a type: its parent Color is declared.
red :: Proxy 'Red
red = Proxy

-- A record selector.
getX :: P -> Int
getX = px

-- A class method: a classop.
greet :: Named a => a -> String
greet = name

-- An instance: its dfun.
boolName :: String
boolName = name True

-- A constructor applied.
origin :: P
origin = P 0 0

-- An unboxed sum and a primop.
sumInc :: (# Int# | () #) -> Int
sumInc s = case s of
  (# n | #) -> I# (n +# 1#)
  (# | () #) -> 0

-- The fexport TYPE is FFI-normalised: Double -> IO ().
foreign export ccall "vhc_wire" wire :: Wire Bool -> IO ()

-- Takes a Double, through Wire.
wire :: Wire Bool -> IO ()
wire _ = pure ()

-- Its axiom's tycon is Slot, of Ext.Lib.
type instance Slot Int = Int
