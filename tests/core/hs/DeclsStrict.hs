-- vhc: -O1
{-# LANGUAGE StrictData #-}
-- StrictData: a field with no bang is strict, so a small one is
-- unpacked at -O1, while its SRCBANG stays strnone. ~ makes a field
-- lazy (strlazy).
module DeclsStrict (S (..)) where

data S = S Int ~Int !Int
