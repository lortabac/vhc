{-# LANGUAGE PatternSynonyms #-}
-- P is exported twice, bundled with T and on its own, so mg_exports
-- has its Name twice. The header has one EXPORT for it.
module PatSyn (T (P), pattern P) where

data T = MkT Int

pattern P :: Int -> T
pattern P n = MkT n
