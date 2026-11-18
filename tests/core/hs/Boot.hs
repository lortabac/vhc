-- An import cycle through an hs-boot file. The boot writes no .vcore,
-- and a SOURCE import is a DEP: Boot.Use has a DEP on Boot. This does
-- not test that the plugin skips the boot's typecheck: the boot is
-- typechecked first, so Boot.hs's entry would replace it anyway.
module Boot (f, h) where

import Boot.Use (g)

f :: Int -> Int
f x = x + 1

h :: Int -> Int
h = g
