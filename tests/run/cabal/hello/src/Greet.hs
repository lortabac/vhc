-- The library part: the exe's Main imports it from another unit.
module Greet (greet) where

greet :: String -> String
greet n = "hello, " ++ n
