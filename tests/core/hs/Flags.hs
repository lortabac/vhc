-- vhc: -O1
{-# OPTIONS_GHC -O0 -funbox-strict-fields #-}
-- The header's flags come after OPTIONS_GHC (D113): level 0, with
-- -funbox-strict-fields on.
module Flags (f) where

f :: Int -> Int
f x = x + 1
