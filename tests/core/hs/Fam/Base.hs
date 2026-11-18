{-# LANGUAGE TypeFamilies #-}
-- An open family and a data family, instantiated in Families.
module Fam.Base
  ( Key
  , Box
  ) where

-- An open family with no instance here.
type family Key a

-- A data family with no instance here.
data family Box a
