{-# LANGUAGE DataKinds, GADTs, LinearTypes, RequiredTypeArguments #-}
{-# LANGUAGE TypeFamilies, ImpredicativeTypes, QuantifiedConstraints #-}
-- Type forms and coercions: a rank-N argument, type literals, a
-- promoted constructor, a GADT match, a newtype match, coerce through
-- a Coercible dictionary, a linear arrow, a wildcard alternative, a
-- type variable applied to a type, a visible forall, a cast in a type,
-- a forall type printed twice, a quantified constraint (arrow cc), a
-- multiplicity variable.
module Types
  ( rankN
  , lits
  , promoted
  , G (..)
  , gadt
  , N (..)
  , newt
  , viaC
  , useVia
  , lin
  , pick
  , apply
  , visible
  , K
  , idK
  , twoIds
  , eqLift
  , applyM
  ) where

import Data.Coerce (Coercible, coerce)
import Data.Kind (Type)
import Data.Proxy (Proxy (..))

-- A forall nested in an arrow, and a string literal.
rankN :: (forall a. [a] -> Int) -> Int
rankN f = f "abc"

-- Type literals: tnum, tstr and tchar.
lits :: (Proxy 3, Proxy "x", Proxy 'c')
lits = (Proxy, Proxy, Proxy)

-- A promoted data constructor.
promoted :: Proxy 'True
promoted = Proxy @'True

-- A GADT: the alternatives bind a coercion variable.
data G a where
  GInt :: Int -> G Int
  GBool :: Bool -> G Bool

-- Matching a GADT: each alternative binds a coercion and casts with it.
gadt :: G a -> a
gadt (GInt n) = n
gadt (GBool b) = b

-- A newtype.
newtype N = N Int

-- Matching a newtype: a cast.
newt :: N -> Int
newt (N n) = n

-- coerce through a Coercible dictionary: a coercion variable as a
-- case binder.
viaC :: Coercible a b => [a] -> [b]
viaC = coerce

-- viaC at known types: a coercion argument.
useVia :: [N] -> [Int]
useVia = viaC

-- A linear arrow: mult one.
lin :: a %1 -> a
lin x = x

-- A wildcard alternative: default.
pick :: Bool -> Int
pick True = 1
pick _ = 2

-- A type constructor variable applied to a type: tapp.
apply :: f Int -> f Int
apply x = x

-- A visible forall: required.
visible :: forall a -> a -> a
visible _ x = x

-- A kind that is a type family: a's kind is cast to Type (tcast).
type family K where
  K = Type

idK :: forall (a :: K). a -> a
idK x = x

-- The same forall type twice: each copy has its own serials.
twoIds :: (Maybe (forall a. a -> a), Maybe (forall a. a -> a))
twoIds = (Just @(forall a. a -> a) id, Just @(forall a. a -> a) id)

-- A quantified constraint: the dictionary binder's type has a
-- constraint-to-constraint arrow (cc).
eqLift :: (forall x. Eq x => Eq (t x)) => t Int -> t Int -> Bool
eqLift a b = a == b

-- A multiplicity variable: mult (tv m).
applyM :: (a %m -> b) -> a %m -> b
applyM g x = g x
