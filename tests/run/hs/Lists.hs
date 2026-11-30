-- vhc-run: hello helloLen firstFive ones3 total rev doubled pairs str2 utf lit eqL cmpL cmpS lenStr
{-# LANGUAGE NoImplicitPrelude, MagicHash #-}
-- Lists with local recursion, lazy infinite lists, string literals
-- (unpackCString#, cstringLength#) and the list instances of Classes.
-- List literals need -fno-enable-rewrite-rules at -O1 (D220).
module Lists where

import GHC.Internal.Types
import GHC.Internal.Classes
import GHC.Internal.CString
import GHC.Internal.Prim

take :: Int -> [a] -> [a]
take (I# n) ys = go n ys
  where go 0# _ = []
        go _ [] = []
        go k (z:zs) = z : go (k -# 1#) zs

map :: (a -> b) -> [a] -> [b]
map _ [] = []
map f (y:ys) = f y : map f ys

zip :: [a] -> [b] -> [(a, b)]
zip (a:as) (b:bs) = (a, b) : zip as bs
zip _ _ = []

from :: Int -> [Int]
from (I# n) = I# n : from (I# (n +# 1#))

hello :: [Char]
hello = unpackCString# "hello"#

helloLen :: Int
helloLen = I# (cstringLength# "hello"#)

firstFive :: [Int]
firstFive = take (I# 5#) (from (I# 1#))

xs :: [Int]
xs = I# 1# : xs

ones3 :: [Int]
ones3 = take (I# 3#) xs

total :: Int
total = go firstFive (I# 0#)
  where go [] acc = acc
        go (I# y : ys) (I# a) = go ys (I# (a +# y))

rev :: [Int]
rev = go firstFive []
  where go [] acc = acc
        go (y:ys) acc = go ys (y:acc)

doubled :: [Int]
doubled = map (\(I# n) -> I# (n *# 2#)) (take (I# 4#) (from (I# -1#)))

pairs :: [(Int, Char)]
pairs = zip (from (I# 1#)) "ab"

str2 :: [Char]
str2 = "lit\n\"q\""

utf :: [Char]
utf = "caf\233 \955"

lit :: [Int]
lit = [I# 1#, I# 2#, I# 3#]

eqL :: Bool
eqL = lit == [I# 1#, I# 2#, I# 3#]

cmpL :: Ordering
cmpL = compare lit [I# 1#, I# 3#]

cmpS :: Ordering
cmpS = compare "abc" "abd"

lenStr :: Int
lenStr = go "four" 0#
  where go [] n = I# n
        go (_:cs) n = go cs (n +# 1#)
