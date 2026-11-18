{-# LANGUAGE MagicHash, ExtendedLiterals, NegativeLiterals, HexFloatLiterals #-}
{-# LANGUAGE DataKinds, TypeApplications #-}
{-# OPTIONS_GHC -Wno-overflowed-literals #-}
-- Literals: min and max of each sized number type, an overflowed
-- Int8# literal, Float# and Double# values, small and big Integer and
-- Natural values, a non-BMP Char#, Addr# strings with NUL and bytes
-- >= 0x80, a boxed string, nullAddr#.
module Lits
  ( ints
  , int8s
  , int16s
  , int32s
  , int64s
  , words
  , word8s
  , word16s
  , word32s
  , word64s
  , wrapped
  , floats
  , doubles
  , integers
  , naturals
  , known
  , char
  , addrs
  , boxed
  , nullPtr
  ) where

import Prelude hiding (words)

import Data.Proxy (Proxy (..))
import GHC.Exts
  ( Char (..)
  , Double (..)
  , Float (..)
  , Int (..)
  , Ptr (..)
  , Word (..)
  , nullAddr#
  )
import GHC.Int (Int16 (..), Int32 (..), Int64 (..), Int8 (..))
import GHC.TypeNats (natVal)
import GHC.Word (Word16 (..), Word32 (..), Word64 (..), Word8 (..))
import Numeric.Natural (Natural)

ints :: (Int, Int)
ints = (I# -9223372036854775808#, I# 9223372036854775807#)

int8s :: (Int8, Int8)
int8s = (I8# -128#Int8, I8# 127#Int8)

int16s :: (Int16, Int16)
int16s = (I16# -32768#Int16, I16# 32767#Int16)

int32s :: (Int32, Int32)
int32s = (I32# -2147483648#Int32, I32# 2147483647#Int32)

int64s :: (Int64, Int64)
int64s = (I64# -9223372036854775808#Int64, I64# 9223372036854775807#Int64)

words :: (Word, Word)
words = (W# 0##, W# 18446744073709551615##)

word8s :: (Word8, Word8)
word8s = (W8# 0#Word8, W8# 255#Word8)

word16s :: (Word16, Word16)
word16s = (W16# 0#Word16, W16# 65535#Word16)

word32s :: (Word32, Word32)
word32s = (W32# 0#Word32, W32# 4294967295#Word32)

word64s :: (Word64, Word64)
word64s = (W64# 0#Word64, W64# 18446744073709551615#Word64)

-- GHC wraps an overflowed literal: 300 is 44 as an Int8#.
wrapped :: Int8
wrapped = I8# 300#Int8

-- Exact rationals: -3/2 and 10^40.
floats :: (Float, Float)
floats = (F# -1.5#, F# 1e40#)

-- 1/10, 10^300, 1/10^300, a hex float (3) and -0.0 (GHC keeps 0).
doubles :: (Double, Double, Double, Double, Double)
doubles = (D# 0.1##, D# 1e300##, D# 1e-300##, D# 0x1.8p1##, D# -0.0##)

-- IS, IP and IN: the big ones carry a bignat.
integers :: (Integer, Integer, Integer)
integers = (5, 18446744073709551616, -18446744073709551616)

-- Natural literals are not short-cut: fromInteger of IS and IP.
naturals :: (Natural, Natural)
naturals = (5, 18446744073709551616)

-- KnownNat evidence: NS and NB, the big one with a bignat.
known :: (Natural, Natural)
known = (natVal (Proxy @5), natVal (Proxy @18446744073709551616))

-- A code point above the BMP.
char :: Char
char = C# '\x1F600'#

-- Bytes 0 and >= 0x80, and the empty string.
addrs :: (Ptr (), Ptr ())
addrs = (Ptr "a\0\xE9\xFF"#, Ptr ""#)

-- A boxed string with NUL and a non-ASCII char: modified UTF-8.
boxed :: String
boxed = "a\0\233"

-- nullAddr# is a variable in desugared Core.
nullPtr :: Ptr ()
nullPtr = Ptr nullAddr#
