-- The second module of Modules.
module Lib (greet, Counter (..), bump) where

-- A counter, with derived Show and Eq.
data Counter = Counter Int deriving (Show, Eq)

-- "hi " and the name.
greet :: String -> String
greet n = "hi " ++ n

-- The counter plus one.
bump :: Counter -> Counter
bump (Counter n) = Counter (n + 1)
