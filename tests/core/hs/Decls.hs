-- vhc: -O1
{-# LANGUAGE GADTs, LinearTypes, MagicHash, TypeData #-}
-- Type declarations (spec 6.1): what GHC decides for each field
-- (IMPLBANG) and the worker's arguments (REPARGs). At -O1 small strict
-- fields are unpacked (-funbox-small-strict-fields). Decls0 has the
-- same data types at -O0. No instances, no deriving.
module Decls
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
  , Sh (..)
  , U (..)
  , V
  , Z
  , Nat
  , mkSmall
  , smallInt
  , mkStrict
  , strictSum
  , mkMaybeU
  , maybeU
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

-- Small strict fields: unpacked at -O1.
data Small = Small !Int !Double !Word8

-- A newtype of Int, so Aged's strict field unpacks through it.
newtype Age = Age Int

data Aged = Aged !Age

-- Three strict fields. A type variable can't be unpacked. A pair is
-- too big for -funbox-small-strict-fields. The UNPACKed pair gives
-- two lifted worker arguments.
data Strict a = Strict !a !(Int, Int) {-# UNPACK #-} !(Int, Int)

-- NOUNPACK keeps a small strict field strict. A bang on an unlifted
-- field is lazy.
data NoUnp = NoUnp {-# NOUNPACK #-} !Int !Int#

-- A recursive strict field: never unpacked.
data L = LNil | LCons !Int !L

-- An UNPACKed sum: the worker takes an unboxed sum.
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

-- A class with a superclass (NSC 1) and two methods, one with its
-- own forall.
class Eq a => Sh a where
  area :: a -> Int
  nm :: Show b => a -> b -> String

-- A unary class: one method.
class U a where
  u :: a -> a

-- A unary class: no method, one superclass.
class Eq a => V a

-- A class with no fields.
class Z a

-- A type data declaration: no wrappers.
type data Nat = Zero | Succ Nat

-- Builds Small: its wrapper unboxes the fields.
mkSmall :: Int -> Double -> Word8 -> Small
mkSmall = Small

-- Matches Small.
smallInt :: Small -> Int
smallInt (Small i _ _) = i

-- Builds Strict.
mkStrict :: a -> Strict a
mkStrict x = Strict x (1, 2) (3, 4)

-- Matches Strict's unpacked pair.
strictSum :: Strict a -> Int
strictSum (Strict _ _ (a, b)) = a + b

-- Builds MaybeU.
mkMaybeU :: Maybe Int -> MaybeU
mkMaybeU = MaybeU

-- Matches MaybeU.
maybeU :: MaybeU -> Int
maybeU (MaybeU (Just n)) = n
maybeU (MaybeU Nothing) = 0
