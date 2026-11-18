-- An INLINE pragma: a plugin error until pragmas are exported
-- (S04.T03). tests/unit/plugin.ss checks the message.
module Inline (f) where

f :: Int -> Int
f x = x + 1
{-# INLINE f #-}
