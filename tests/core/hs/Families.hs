-- vhc: -O1
{-# LANGUAGE TypeFamilies, TypeFamilyDependencies, DataKinds, UndecidableInstances #-}
-- Families (spec 6.1): open, closed (incompatible branches, no
-- equations), injective, data families with data and newtype
-- instances, a class with an associated type (with a default) and an
-- associated data family, and instances of Fam.Base's families. No
-- class instances (they come with T03's DFuns), no deriving.
module Families
  ( Elem
  , Same
  , Never
  , Inj
  , D (..)
  , E (..)
  , Container (..)
  , Key
  , Box (..)
  , firstElem
  , same
  , inj
  , mkD
  , sumD
  , dBool
  , unE
  , boxed
  ) where

import Data.Kind (Type)
import Data.Proxy (Proxy (..))

import Fam.Base (Box, Key)

-- An open family with two instances.
type family Elem c

type instance Elem [e] = e

type instance Elem (Maybe e) = e

-- A closed family: the second branch is incompatible with the first.
type family Same a b :: Bool where
  Same a a = 'True
  Same a b = 'False

-- A closed family with no equations: no axiom.
type family Never a where {}

-- An injective family.
type family Inj a = r | r -> a

type instance Inj Int = Bool

type instance Inj Bool = Int

-- A data family.
data family D a

-- A strict field (unpacked at -O1) and a nullary constructor.
data instance D Int = DInt !Int | DNone

-- A record: labels and selectors.
data instance D [a] = DList {dHead :: a, dTail :: [a]}

-- A newtype instance: an N:R: and a D:R: axiom.
newtype instance D Bool = DBool Int

-- A data family with two parameters: the axiom is eta-reduced.
data family E a b

data instance E Int b = EInt b

-- A class with an associated type (with a default) and an associated
-- data family.
class Container f where
  type Item f :: Type
  type Item f = Int
  data Slot f
  size :: f -> Int

-- Instances of another module's families.
type instance Key Int = Char

data instance Box Int = BoxInt Int

-- Uses Elem: casts.
firstElem :: [e] -> Elem [e]
firstElem (x : _) = x
firstElem [] = error "empty"

-- Uses Same.
same :: Proxy (Same Int Int) -> Proxy 'True
same p = p

-- Uses Inj.
inj :: Inj Int -> Inj Bool
inj True = 1
inj False = 0

-- Builds D Int.
mkD :: Int -> D Int
mkD 0 = DNone
mkD n = DInt n

-- Matches D Int and D [a].
sumD :: D Int -> D [Int] -> Int
sumD (DInt n) d = n + dHead d
sumD DNone d = sum (dTail d)

-- Matches a newtype instance.
dBool :: D Bool -> Int
dBool (DBool n) = n + 1

-- Matches E.
unE :: E Int b -> b
unE (EInt b) = b

-- Builds Box Int and uses Key.
boxed :: Key Int -> Box Int
boxed c = BoxInt (fromEnum c)
