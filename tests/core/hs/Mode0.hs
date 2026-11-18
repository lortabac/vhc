-- vhc: -O0
-- D69: GHC's desugared Core depends on the level. Mode0, Mode1 and
-- Mode2 have the same body. The level is on line 1.
-- -O0: assert calls assertError, the comprehension is Wadler-style.
-- -O1/-O2: assert stays (it is the identity), the comprehension uses
--   build/foldr and the list literal uses build.
-- Every level: the enumeration is enumFromTo.
-- export.ss checks this.
module Mode0 (evens, small, upTo, checked) where

import Control.Exception (assert)

evens :: [Int] -> [Int]
evens xs = [x | x <- xs, even x]

small :: [Int]
small = [1, 2, 3]

upTo :: Int -> [Int]
upTo n = [1 .. n]

checked :: Int -> Int
checked n = assert (n > 0) n
