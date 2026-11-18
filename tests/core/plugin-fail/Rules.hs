-- A RULES pragma: a plugin error until rules are exported (S04.T03).
-- No NOINLINE on f, so the pragma check does not fire first.
-- tests/unit/plugin.ss checks the message.
module Rules (f) where

f :: Int -> Int
f x = x + 1

{-# RULES "f/id" forall x. f x = x #-}
