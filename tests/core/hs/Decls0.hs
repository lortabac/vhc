-- vhc: -O0
{-# OPTIONS_GHC -O0 #-}
{-# LANGUAGE GADTs, LinearTypes, MagicHash, TypeData #-}
-- The data types of Decls at -O0, copied: keep the two in step. GHC
-- unpacks nothing at -O0 (strict where Decls has unpacked), so there
-- are fewer wrappers. The pragma keeps -O0 when plugin.ss compiles
-- this file with -O1.
module Decls0
  ( Colour (..)
  , Person (..)
  , Tree (..)
  , Forest (..)
  , Small (..)
  , Age (..)
  , Aged (..)
  , Strict (..)
  , NoUnp (..)
  , L (..)
  , MaybeU (..)
  , Ex (..)
  , G (..)
  , Lin (..)
  , P (..)
  , Wrap (..)
  , Rec (..)
  ) where

import Data.Word (Word8)
import GHC.Exts (Int#)

-- An enumeration.
data Colour = Red | Green | Blue

-- A record: each field has its label.
data Person = Person {name :: String, age :: Int}

-- Two types that refer to each other.
data Tree a = Node a (Forest a)

data Forest a = Nil | Cons (Tree a) (Forest a)

-- Small strict fields: strict at -O0, unpacked in Decls.
data Small = Small !Int !Double !Word8

-- A newtype of Int. Decls unpacks Aged's strict field through it.
newtype Age = Age Int

data Aged = Aged !Age

-- Three strict fields. At -O0 the UNPACKed pair is strict too, and
-- the worker takes the pair.
data Strict a = Strict !a !(Int, Int) {-# UNPACK #-} !(Int, Int)

-- NOUNPACK keeps a small strict field strict. A bang on an unlifted
-- field is lazy.
data NoUnp = NoUnp {-# NOUNPACK #-} !Int !Int#

-- A recursive strict field: never unpacked.
data L = LNil | LCons !Int !L

-- An UNPACKed sum: strict at -O0, an unboxed sum in Decls.
data MaybeU = MaybeU {-# UNPACK #-} !(Maybe Int)

-- An existential with a class context: the dictionary is a worker
-- argument.
data Ex where
  Ex :: Show a => a -> Ex

-- A GADT. GI has an equality in its theta (a ~# Int, rep zero). GA's
-- universal is its own b, printed as G's a. GE has a boxed ~, a
-- dictionary.
data G a where
  GI :: Int -> G Int
  GA :: b -> G b
  GE :: (a ~ Bool) => a -> G a

-- A linear field and an unrestricted one.
data Lin a where
  MkLin :: a %1 -> Int -> Lin a

-- A poly-kinded type: k is a named TCB.
data P (a :: k) = P

-- A newtype with an eta-reduced axiom (no branch lhs).
newtype Wrap a = Wrap [a]

-- A record newtype.
newtype Rec = Rec {unRec :: Int}
