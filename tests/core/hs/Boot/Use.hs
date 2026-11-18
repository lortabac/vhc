-- Imports Boot through its hs-boot file.
module Boot.Use (g) where

import {-# SOURCE #-} Boot (f)

g :: Int -> Int
g x = f x
