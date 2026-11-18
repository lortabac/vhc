{-# LANGUAGE MagicHash #-}
-- A DoubleX2# binder: VecRep is a plugin error.
-- tests/unit/plugin.ss checks the message.
module VecRep (f) where

import GHC.Exts (DoubleX2#)

f :: DoubleX2# -> DoubleX2#
f x = x
