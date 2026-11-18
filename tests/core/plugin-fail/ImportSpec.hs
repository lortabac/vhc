-- A SPECIALISE of an imported function: even is INLINABLE, so GHC can
-- specialise it here. A plugin error until spec entries are exported
-- (S04.T05).
-- tests/unit/plugin.ss checks the message.
module ImportSpec (f) where

{-# SPECIALISE even :: Word -> Bool #-}

f :: Word -> Bool
f = even
