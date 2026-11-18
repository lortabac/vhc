{-# LANGUAGE TypeFamilies #-}
-- What Ext uses from another module, so it shows in Ext's externals.
module Ext.Lib
  ( Age (..)
  , Pick
  , DF (..)
  , Color (..)
  , P (..)
  , Named (..)
  , Wire
  , Slot
  ) where

-- A newtype: its axiom N:Age goes with it.
newtype Age = Age Int

-- A closed family: its axiom goes with it.
type family Pick a where
  Pick Int = Bool
  Pick a = Char

-- A data family and one instance. The rep tycon is R:DFInt.
data family DF a

data instance DF Int = DFInt Int | DFNone

-- An enum, promoted in Ext.
data Color = Red | Green

-- A record: Ext uses a selector and the constructor.
data P = P {px :: Int, py :: Int}

-- A class with a superclass and an associated type. Ext uses only
-- the method, so the family is not in its externals.
class Show a => Named a where
  type Tag a
  name :: a -> String

-- An open family. Ext's foreign export reduces Wire Bool to Double.
type family Wire a

type instance Wire Bool = Double

-- An open family with no instance here. Ext has one, and only that
-- axiom names Slot.
type family Slot a

-- An instance. Its Tag axiom is not in Ext's externals either.
instance Named Bool where
  type Tag Bool = Int
  name _ = "bool"
