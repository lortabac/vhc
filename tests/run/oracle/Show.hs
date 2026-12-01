{-# LANGUAGE MagicHash #-}
-- The GHC side of tests/unit/show-oracle.ss: GHC's show text for
-- literals. One line per value, fields split by tabs:
--
--   d  HEX16  =  showsPrec 0, 7, 11            a Double, by its bits
--   f  HEX8   =  showsPrec 0, 7, 11            a Float, by its bits
--   i  N      =  showsPrec 0, 6, 7             an Int
--   w  N      =  showsPrec 0, 11               a Word
--   c  CODE   =  show                          a Char, by code point
--   s  CODES  =  show                          a String, codes split by ,
--   p  TOKENS =  show                          a P, see below
--
-- show never gives a tab or a newline here: those are escaped. No
-- line comes twice.
--
-- P has an unlifted field of each numeric prim, in the order of its
-- decl. Its tokens are decimal for the ints, words and the char,
-- d:HEX16 for the Double# and f:HEX8 for the Float#.
module Main (main) where

import Data.Bits (shiftR, xor, (.&.))
import Data.Char (chr, ord)
import Data.List (intercalate, nub)
import GHC.Exts
import GHC.Float (castDoubleToWord64, castFloatToWord32, castWord32ToFloat, castWord64ToDouble)
import GHC.Int (Int16 (..), Int32 (..), Int64 (..), Int8 (..))
import GHC.Word (Word16 (..), Word32 (..), Word64 (..), Word8 (..))
import Numeric (showHex)

row :: String -> [String] -> [String] -> String
row kind args res = intercalate "\t" (kind : args ++ "=" : res)

main :: IO ()
main = mapM_ putStrLn
  (nub (concat [doubleRows, floatRows, intRows, wordRows, charRows, stringRows, pRows]))

-- x as n hex digits, lower case.
hexN :: Integral a => Int -> a -> String
hexN n x = replicate (n - length h) '0' ++ h
  where h = showHex (toInteger x) ""

-- A simple LCG, for "random" bit patterns that are the same each run.
lcg :: Word64 -> Word64
lcg x = x * 6364136223846793005 + 1442695040888963407

randoms :: Int -> [Word64]
randoms n = take n (drop 1 (iterate lcg 42))

-- Doubles ---------------------------------------------------------------

{-# NOINLINE doubleBits #-}
doubleBits :: [Word64]
doubleBits =
  [ 0, 1, 2, 3, 0xfffffffffffff, 0x10000000000000, 0x10000000000001
  , 0x7fefffffffffffff, 0x7ff0000000000000, 0xfff0000000000000
  , 0x7ff8000000000000, 0x8000000000000000, 0x8000000000000001 ]
  ++ map castDoubleToWord64 doubles
  ++ [castDoubleToWord64 (2 ^^ k) | k <- [-1074, -1073, -1030, -1022, -1021, -100, -10, -1, 0, 1, 10, 52, 53, 100, 1023 :: Int]]
  ++ concatMap near (map castDoubleToWord64 doubles)
  ++ randoms 150
  ++ map (`shiftR` 12) (randoms 30)                        -- denormals
  ++ map (\w -> (w .&. 0x000fffffffffffff) `xor` 0x4160000000000000) (randoms 30)  -- near 1e7
  where
    near w = [w - 1, w + 1]

{-# NOINLINE doubles #-}
doubles :: [Double]
doubles =
  [ 0.1, 0.2, 0.3, 1 / 3, 2 / 3, 0.01, 0.001, 1e-4, 1.5, -1.5, 2.5, 100, 1234567
  , 9999999, 1e7, 1.0e7 - 1, 12345678.9, 1e8, 1e21, 1e22, 1e23, 5e-324
  , 1.7976931348623157e308, 2.2250738585072014e-308, 9007199254740993, 123.456, 0.1 + 0.2 ]
  ++ [10 ^^ k | k <- [-20 .. 25 :: Int]]

doubleRows :: [String]
doubleRows =
  [ row "d" [hexN 16 w] [showsPrec 0 x "", showsPrec 7 x "", showsPrec 11 x ""]
  | w <- doubleBits, let x = castWord64ToDouble w ]

-- Floats ----------------------------------------------------------------

{-# NOINLINE floatBits #-}
floatBits :: [Word32]
floatBits =
  [ 0, 1, 2, 0x7fffff, 0x800000, 0x800001, 0x7f7fffff, 0x7f800000, 0xff800000
  , 0x7fc00000, 0x80000000, 0x80000001, 0x4b800000 ]
  ++ map castFloatToWord32 floats
  ++ [castFloatToWord32 (2 ^^ k) | k <- [-149, -148, -127, -126, -125, -10, 0, 23, 24, 127 :: Int]]
  ++ concatMap near (map castFloatToWord32 floats)
  ++ map (fromIntegral . (`shiftR` 32)) (randoms 100)
  ++ map (fromIntegral . (`shiftR` 41)) (randoms 20)          -- denormals
  where
    near w = [w - 1, w + 1]

{-# NOINLINE floats #-}
floats :: [Float]
floats =
  [ 0.1, 0.2, 0.3, 1 / 3, 0.01, 1.5, -1.5, 100, 1234567, 9999999, 1e7, 16777216
  , 16777217, 3.4028235e38, 1.0e-45, 1.1754944e-38, 123.456 ]
  ++ [10 ^^ k | k <- [-10 .. 12 :: Int]]

floatRows :: [String]
floatRows =
  [ row "f" [hexN 8 w] [showsPrec 0 x "", showsPrec 7 x "", showsPrec 11 x ""]
  | w <- floatBits, let x = castWord32ToFloat w ]

-- Ints ------------------------------------------------------------------

{-# NOINLINE ints #-}
ints :: [Int]
ints = [minBound, -1000, -1, 0, 1, 42, maxBound]

intRows :: [String]
intRows =
  [row "i" [show n] [showsPrec 0 n "", showsPrec 6 n "", showsPrec 7 n ""] | n <- ints]

{-# NOINLINE wordList #-}
wordList :: [Word]
wordList = [0, 1, 42, 2 ^ (63 :: Int), maxBound]

wordRows :: [String]
wordRows = [row "w" [show n] [showsPrec 0 n "", showsPrec 11 n ""] | n <- wordList]

-- Chars and strings -----------------------------------------------------

{-# NOINLINE codes #-}
codes :: [Int]
codes =
  [0 .. 300] ++ [0xD7FF, 0xD800, 0xDBFF, 0xDC00, 0xDFFF, 0xE000, 0xFFFF, 0x10000, 0x10FFFF]
  ++ [-1, -1234, minBound, 0x110000]

-- The Char of any code, also a bad one (as chr# makes it: negative or
-- above 0x10FFFF).
anyChr :: Int -> Char
anyChr (I# i) = C# (chr# i)

charRows :: [String]
charRows = [row "c" [show c] [show (anyChr c)] | c <- codes]

-- The \& rules: a decimal escape then a digit, \SO then H; the quote
-- escapes.
{-# NOINLINE strings #-}
strings :: [String]
strings =
  [ "", "a", "a\"b", "'", "\\", "\SO", "\SOH", "\SO" ++ "H", "\SO" ++ "h"
  , "\1234" ++ "5", "\1234" ++ "a", "\200\&9", "\DEL" ++ "1", "\127", "\128"
  , "\0" ++ "1", "\n\t\r\a\b\f\v", "abc\0def", "\55296" ++ "0", "\1114111"
  , "x\ESC[0m", "\31\&1", map chr [0 .. 160]
  , [anyChr (-1), '5'], [anyChr (-1234), 'a'], [anyChr 0x110000, '5'] ]

stringRows :: [String]
stringRows =
  [row "s" [intercalate "," (map (show . ord) s)] [show s] | s <- strings]

-- Unlifted fields -------------------------------------------------------

data P = P Int# Int8# Int16# Int32# Int64# Word# Word8# Word16# Word32# Word64# Char# Float# Double#
  deriving Show

-- One P's inputs, boxed.
data PIn = PIn Int Int8 Int16 Int32 Int64 Word Word8 Word16 Word32 Word64 Char Float Double

{-# NOINLINE pIns #-}
pIns :: [PIn]
pIns =
  [ PIn 0 0 0 0 0 0 0 0 0 0 'a' 0 0
  , PIn (-1) (-3) (-4) (-5) (-6) 2 7 8 9 10 'x' (-1.5) (-2.5)
  , PIn minBound minBound minBound minBound minBound 0 0 0 0 0 '\'' (-0) (-0)
  , PIn maxBound maxBound maxBound maxBound maxBound maxBound maxBound maxBound
      maxBound maxBound '\1114111' 1.0e-2 1.0e7
  , PIn 42 1 1 1 1 1 1 1 1 1 '\n' (1 / 0) (0 / 0) ]

mkP :: PIn -> P
mkP (PIn (I# a) (I8# b) (I16# c) (I32# d) (I64# e) (W# f) (W8# g) (W16# h) (W32# i)
         (W64# j) (C# k) (F# l) (D# m)) =
  P a b c d e f g h i j k l m

pTokens :: PIn -> [String]
pTokens (PIn a b c d e f g h i j k l m) =
  [ show a, show b, show c, show d, show e, show f, show g, show h, show i, show j
  , show (ord k), "f:" ++ hexN 8 (castFloatToWord32 l)
  , "d:" ++ hexN 16 (castDoubleToWord64 m) ]

pRows :: [String]
pRows = [row "p" (pTokens x) [show (mkP x)] | x <- pIns]
