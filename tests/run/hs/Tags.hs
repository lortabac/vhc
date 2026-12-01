-- vhc-run: toTrue toFalse toColor toColor0 tagColor tagFirst tagBool tagInt tagIntNeg tagRec tagOrd gtTrue ltFalse
{-# LANGUAGE NoImplicitPrelude, MagicHash #-}
-- tagToEnum#, dataToTag# and isTrue#. dataToTag# on a box (Int) and
-- on a one-con record is 0: never the number in the box.
module Tags where

import GHC.Internal.Types
import GHC.Internal.Prim
import GHC.Internal.Magic (dataToTag#)

data Color = Red | Green | Blue

data R = R Int Int

one, two, five, negTwo :: Int
one = I# 1#
two = I# 2#
five = I# 5#
negTwo = I# -2#
{-# NOINLINE one #-}
{-# NOINLINE two #-}
{-# NOINLINE five #-}
{-# NOINLINE negTwo #-}

blue, red :: Color
blue = Blue
red = Red
{-# NOINLINE blue #-}
{-# NOINLINE red #-}

toTrue :: Bool
toTrue = case one of I# n -> tagToEnum# n

toFalse :: Bool
toFalse = case one of I# n -> tagToEnum# (n -# 1#)

toColor :: Color
toColor = case two of I# n -> tagToEnum# n

toColor0 :: Color
toColor0 = case one of I# n -> tagToEnum# (n -# 1#)

tagColor :: Int
tagColor = I# (dataToTag# blue)

tagFirst :: Int
tagFirst = I# (dataToTag# red)

tagBool :: Int
tagBool = I# (dataToTag# toTrue)

tagInt :: Int
tagInt = I# (dataToTag# five)

tagIntNeg :: Int
tagIntNeg = I# (dataToTag# negTwo)

tagRec :: Int
tagRec = I# (dataToTag# (R five two))

gt :: Ordering
gt = GT
{-# NOINLINE gt #-}

tagOrd :: Int
tagOrd = I# (dataToTag# gt)

gtTrue :: Bool
gtTrue = case five of I# a -> case two of I# b -> isTrue# (a ># b)

ltFalse :: Bool
ltFalse = case five of I# a -> case two of I# b -> isTrue# (a <# b)
