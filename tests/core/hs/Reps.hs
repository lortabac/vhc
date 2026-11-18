{-# LANGUAGE MagicHash, UnboxedTuples, UnboxedSums #-}
-- Binder reps: lambda, case and alternative binders of each primitive
-- rep, unlifted boxed binders, zero-bit binders, unboxed tuples (a
-- nested one with a zero component, a 1-tuple) and two unboxed sums
-- with mixed slots. Literal alternatives on Int#.
module Reps
  ( int
  , int8
  , int16
  , int32
  , int64
  , word
  , word8
  , word16
  , word32
  , word64
  , char
  , addr
  , float
  , double
  , size
  , readMV
  , zeros
  , nested
  , one
  , sumA
  , sumB
  , lit
  ) where

import GHC.Exts
import GHC.Int (Int16 (..), Int32 (..), Int64 (..), Int8 (..))
import GHC.Ptr (Ptr (..))
import GHC.Word (Word16 (..), Word32 (..), Word64 (..), Word8 (..))

-- Each pair: the boxed function has an alternative binder and a case
-- binder (on the unboxed call's result) of the rep. The unboxed one
-- has a lambda binder.
int :: Int -> Int
int (I# a) = I# (intU a)

intU :: Int# -> Int#
intU x = x +# x

int8 :: Int8 -> Int8
int8 (I8# a) = I8# (int8U a)

int8U :: Int8# -> Int8#
int8U x = plusInt8# x x

int16 :: Int16 -> Int16
int16 (I16# a) = I16# (int16U a)

int16U :: Int16# -> Int16#
int16U x = plusInt16# x x

int32 :: Int32 -> Int32
int32 (I32# a) = I32# (int32U a)

int32U :: Int32# -> Int32#
int32U x = plusInt32# x x

int64 :: Int64 -> Int64
int64 (I64# a) = I64# (int64U a)

int64U :: Int64# -> Int64#
int64U x = plusInt64# x x

word :: Word -> Word
word (W# a) = W# (wordU a)

wordU :: Word# -> Word#
wordU x = plusWord# x x

word8 :: Word8 -> Word8
word8 (W8# a) = W8# (word8U a)

word8U :: Word8# -> Word8#
word8U x = plusWord8# x x

word16 :: Word16 -> Word16
word16 (W16# a) = W16# (word16U a)

word16U :: Word16# -> Word16#
word16U x = plusWord16# x x

word32 :: Word32 -> Word32
word32 (W32# a) = W32# (word32U a)

word32U :: Word32# -> Word32#
word32U x = plusWord32# x x

word64 :: Word64 -> Word64
word64 (W64# a) = W64# (word64U a)

word64U :: Word64# -> Word64#
word64U x = plusWord64# x x

char :: Char -> Char
char (C# a) = C# (charU a)

charU :: Char# -> Char#
charU x = chr# (ord# x)

addr :: Ptr a -> Ptr a
addr (Ptr a) = Ptr (addrU a)

addrU :: Addr# -> Addr#
addrU x = plusAddr# x 1#

float :: Float -> Float
float (F# a) = F# (floatU a)

floatU :: Float# -> Float#
floatU x = plusFloat# x x

double :: Double -> Double
double (D# a) = D# (doubleU a)

doubleU :: Double# -> Double#
doubleU x = x +## x

-- An unlifted boxed binder (ByteArray#).
size :: ByteArray# -> Int
size b = I# (sizeofByteArray# b)

-- A MutVar# binder, a State# binder, and a case on a (# State#, a #)
-- result: a tuple with a zero component.
readMV :: MutVar# s a -> State# s -> (# State# s, a #)
readMV v s = case readMutVar# v s of
  (# s1, x #) -> (# s1, x #)

-- Zero-bit binders: State# RealWorld, (# #) and Proxy#.
zeros :: State# RealWorld -> (# #) -> Proxy# Int -> Int
zeros _ _ _ = 0

-- A nested tuple with a zero component.
nested :: (# Int#, (# State# RealWorld, Double# #) #) -> Int
nested (# i, (# _, d #) #) = I# (i +# double2Int# d)

-- A 1-tuple.
one :: (# Int# #) -> Int
one (# i #) = I# i

-- Slots: the tag, then lifted, word (Word8#) and double.
sumA :: (# Int | Double# | Word8# #) -> Int
sumA s = case s of
  (# n | | #) -> n
  (# | d | #) -> I# (double2Int# d)
  (# | | w #) -> I# (word2Int# (word8ToWord# w))

-- Slots: the tag, then unlifted, word64 (Int# and Int64# share it)
-- and float.
sumB :: (# (# Int#, ByteArray# #) | Float# | Int64# | (# #) #) -> Int
sumB s = case s of
  (# (# i, b #) | | | #) -> I# (i +# sizeofByteArray# b)
  (# | f | | #) -> I# (float2Int# f)
  (# | | n | #) -> I# (int64ToInt# n)
  (# | | | _ #) -> 0

-- Literal alternatives on an Int# case binder.
lit :: Int# -> Int
lit 0# = 1
lit 1# = 2
lit _ = 3
