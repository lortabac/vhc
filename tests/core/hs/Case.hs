{-# LANGUAGE MagicHash, EmptyCase, BangPatterns #-}
-- Case details: Int#, Word# and Char# literal alternatives written out
-- of order (the output keeps GHC's order), a nested constructor
-- pattern, a string pattern, a used case binder, an empty case, and a
-- curried lambda (plugin.ss compiles this file with -g and -fhpc too).
module Case
  ( ints
  , words
  , chars
  , nested
  , hello
  , square
  , V
  , absurd
  , curried
  ) where

import Prelude hiding (words)

import GHC.Exts (Char#, Int#, Word#)

-- Negative alternatives too.
ints :: Int# -> Int
ints x = case x of
  5# -> 1
  -3# -> 2
  0# -> 3
  -10# -> 4
  _ -> 5

words :: Word# -> Int
words w = case w of
  7## -> 1
  1## -> 2
  _ -> 3

-- A code point above the BMP.
chars :: Char# -> Int
chars c = case c of
  'z'# -> 1
  '\x1F600'# -> 2
  'a'# -> 3
  _ -> 4

-- A boxed literal inside constructors: I# then 1#.
nested :: Maybe [Int] -> [Int]
nested (Just (1 : _ : xs)) = xs
nested _ = []

-- A string pattern: eqString on unpackCString#.
hello :: String -> Bool
hello "hello" = True
hello _ = False

-- A bang let is a case, and its case binder x is used.
square :: Int -> Int
square y = let !x = negate y in x * x

-- No constructors: an empty case.
data V

absurd :: V -> a
absurd v = case v of {}

-- With -fhpc a tick sits between the two lambdas.
curried :: Int -> Int -> Int
curried = \x -> \y -> x + y
