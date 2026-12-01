-- vhc-run: five sum10 eq ne lt cmpLT cmpEQ cmpGT divNeg modNeg divPos modPos qr qrNeg maxI minI divZero notT andTF orFT ordering
{-# LANGUAGE NoImplicitPrelude, MagicHash, UnboxedTuples #-}
-- Int arithmetic through I#, the Int functions of Classes, unboxed
-- tuples, Bool and Ordering. The inputs are NOINLINE tops. The
-- plugin exports before the simplifier, so nothing folds today; the
-- tops keep it so if that changes.
module Arith where

import GHC.Internal.Types
import GHC.Internal.Classes
import GHC.Internal.Prim

two, three, five', seven, negSeven, seventeen, zero :: Int
two = I# 2#
three = I# 3#
five' = I# 5#
seven = I# 7#
negSeven = I# -7#
seventeen = I# 17#
zero = I# 0#
{-# NOINLINE two #-}
{-# NOINLINE three #-}
{-# NOINLINE five' #-}
{-# NOINLINE seven #-}
{-# NOINLINE negSeven #-}
{-# NOINLINE seventeen #-}
{-# NOINLINE zero #-}

plus :: Int -> Int -> Int
plus (I# a) (I# b) = I# (a +# b)

five :: Int
five = plus two three

-- Local recursion on Int#.
sumTo :: Int -> Int
sumTo (I# n) = I# (go n 0#)
  where go 0# acc = acc
        go k acc = go (k -# 1#) (acc +# k)

sum10 :: Int
sum10 = sumTo (I# 10#)

eq :: Bool
eq = eqInt five five'

ne :: Bool
ne = neInt five five'

lt :: Bool
lt = ltInt negSeven two

cmpLT :: Ordering
cmpLT = compareInt two three

cmpEQ :: Ordering
cmpEQ = compareInt five five'

cmpGT :: Ordering
cmpGT = compareInt seven two

divNeg :: Int
divNeg = case negSeven of I# a -> case two of I# b -> I# (divInt# a b)

modNeg :: Int
modNeg = case negSeven of I# a -> case two of I# b -> I# (modInt# a b)

divPos :: Int
divPos = case seven of I# a -> case two of I# b -> I# (divInt# a b)

modPos :: Int
modPos = case seven of I# a -> case two of I# b -> I# (modInt# a b)

qr :: (Int, Int)
qr = case seventeen of
  I# a -> case five' of
    I# b -> case quotRemInt# a b of (# q, r #) -> (I# q, I# r)

qrNeg :: (Int, Int)
qrNeg = case seventeen of
  I# a -> case five' of
    I# b -> case quotRemInt# (negateInt# a) b of (# q, r #) -> (I# q, I# r)

maxI :: Int
maxI = max negSeven two

minI :: Int
minI = min negSeven two

-- GHC traps here (SIGFPE); our runtime raises divide by zero.
divZero :: Int
divZero = case seven of I# a -> case zero of I# b -> I# (quotInt# a b)

notT :: Bool
notT = not True

andTF :: Bool
andTF = eq && ne

orFT :: Bool
orFT = ne || eq

ordering :: (Ordering, Ordering, Ordering)
ordering = (compare two two, compare 'a' 'b', compare True False)
