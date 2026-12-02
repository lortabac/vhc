-- vhc: -O0
{-# LANGUAGE MagicHash #-}
-- References to imported binders (spec 14 item 25). The plugin drops
-- imported unfoldings before GHC desugars (Note [Imported unfoldings]
-- in plugin/src/VHC/Export/Strip.hs). So a method left out is a call
-- to its $dm, as in the class's own module, and a case on an imported
-- CAF stays a case. The rest gives the same Core as plain GHC:
-- unsafeCoerce# and coerce still inline, and k's wrapper is inlined
-- (no $WS call). Default at -O0: the CAF case does not fire (no
-- unfoldings in the .hi), the $dm one does.
module Default0
  ( T (..)
  , f
  , g
  , h
  , j
  , k
  ) where

import Data.Coerce (coerce)
import GHC.Exts (unsafeCoerce#)

import Default0.Lib (C, Cfg (..), DL (..), S (..), cfg)

-- The derived Show leaves out showsPrec's friends: $dmshowList.
data T = T
  deriving (Show)

-- Every method left out: each is a $dm call.
instance C T

-- A case on an imported CAF.
f :: Int
f = case cfg of
  Cfg a _ -> length a

-- A compulsory unfolding: inlined, a case on unsafeEqualityProof, as
-- plain GHC gives.
g :: Word
g = unsafeCoerce# (1 :: Int)

-- coerce: a cast.
h :: DL Int -> [Int] -> [Int]
h = coerce

-- A constructor.
j :: Maybe Int
j = Just 3

-- A strict constructor: at -O0 GHC inlines its wrapper, as plain GHC
-- does.
k :: Int
k = case S 3 of
  S x -> x
