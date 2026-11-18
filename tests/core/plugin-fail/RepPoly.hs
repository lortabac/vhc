{-# LANGUAGE UnliftedNewtypes #-}
-- A representation-polymorphic newtype: its field has no REP. This is
-- a plugin error on purpose, not a temporary one (spec §6.1, §14).
-- tests/unit/plugin.ss checks the message.
module RepPoly (N (..)) where

import GHC.Exts (TYPE)

newtype N (a :: TYPE r) = MkN a
