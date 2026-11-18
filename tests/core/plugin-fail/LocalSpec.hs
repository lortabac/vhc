-- A SPECIALISE on a where function: GHC puts its rule on the local
-- binder g. A rule entry's HEAD must be a top-level binder, so this
-- is a plugin error on purpose, not a temporary one (spec §6.1, §14).
-- g is used twice, so GHC keeps it. tests/unit/plugin.ss checks the
-- message.
module LocalSpec (f) where

f :: Int -> Int
f n = g n + g 1
  where
    g :: Num a => a -> a
    g x = x + 1
    {-# SPECIALISE g :: Int -> Int #-}
