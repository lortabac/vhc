{-# LANGUAGE ExistentialQuantification, MagicHash, UnboxedTuples #-}
-- sizeofMutableByteArray# is deprecated, but we test it.
{-# OPTIONS_GHC -Wno-deprecations #-}
-- The GHC side of tests/unit/rt-primops-oracle.ss. Prints one line
-- per primop call, fields split by tabs:
--
--   OCC  arg ...  =  result ...
--
-- Tokens: an Int#, Word#, Char# (its code point) or IntN#/WordN# is
-- decimal. A Double# is d:HEX16 and a Float# f:HEX8, the raw bits in
-- lower case hex. A NaN result is d:nan or f:nan, since NaN bits are
-- not promised (args keep their bits). An Addr# is decimal, as a
-- Word#. A new kind of token needs a case in the .ss file too.
--
-- Memory lines (the memory section below) also have:
--   L        the address of the literal P (read only)
--   A        the address of a fresh pinned copy of P
--   B        a fresh MutableByteArray# copy of P
--   Aq, Bq   the same with Q, P with every byte complemented
--   A+N      a fresh A, its address plus N. Aq+N: the same with Aq
--   =A+N     no new buffer: the address of the line's latest A or Aq,
--            plus N
--   =B       no new buffer: the line's latest B or Bq itself (for
--            overlaps)
--   _        a write's result: no value, State# only
--   x:HEX64  last, one per fresh buffer, in arg order: the buffer
--            after the call
-- The first lines are pattern<TAB>HEX64 and patternq<TAB>HEX64, P
-- and Q.
-- Each element type has the element ops (indexes in elements) and the
-- Word8As ops (byte offsets, odd ones too).
--
-- Built with -O0, and the inputs are NOINLINE, so GHC folds nothing:
-- each result comes from the primop at run time. Inputs that GHC
-- leaves undefined are filtered out (Note [Undefined primops] in
-- vhc/runtime/primops-int.sls, Note [Undefined narrow primops] in
-- primops-narrow.sls, Note [Undefined float primops] in
-- primops-float.sls); rt-primops.ss tests those.
--
-- An OCC that starts with rts: is an RTS entry that base calls by
-- ccall (rintDouble, ...), not a primop.
--
-- One section per family. A new family is a new section and an entry
-- in main.
module Main (main) where

import Control.Exception (evaluate)
import Control.Monad (forM)
import Data.Bits (complement, xor, (.&.))
import Data.Char (ord)
import Data.List (intercalate, nub)
import Foreign.Marshal.Alloc (allocaBytes)
import Foreign.Marshal.Array (peekArray, pokeArray)
import GHC.Exts
import GHC.Float
  (castDoubleToWord64, castFloatToWord32, castWord32ToFloat, castWord64ToDouble)
import GHC.IO (IO (..))
import GHC.Int (Int16 (..), Int32 (..), Int64 (..), Int8 (..))
-- GHC.Exts hides these four.
import GHC.Prim (maxDouble#, maxFloat#, minDouble#, minFloat#)
import GHC.Word (Word16 (..), Word32 (..), Word64 (..), Word8 (..))
import Numeric (showHex)
import Unsafe.Coerce (unsafeCoerceAddr)

-- One output line.
row :: String -> [String] -> [String] -> String
row occ args res = intercalate "\t" (occ : args ++ "=" : res)

main :: IO ()
main = do
  mem <- memRows
  mapM_ putStrLn mem
  mapM_ putStrLn
    (concat
       [ intRows, wordRows, charRows, narrowRows, int64Rows, word64Rows
       , carryRows, bitRows
       , int8Rows, word8Rows, int16Rows, word16Rows, int32Rows, word32Rows
       , doubleRows, floatRows, convRows, floatMathRows, addrRows ])

-- Inputs ---------------------------------------------------------------

p :: Int -> Int
p n = 2 ^ n

pw :: Int -> Word
pw n = 2 ^ n

{-# NOINLINE ints #-}
ints :: [Int]
ints =
  [ minBound, minBound + 1, -p 62, -p 60 - 1, -p 60, -p 32, -p 31 - 1, -p 31
  , -p 16 - 1, -p 16, -p 15 - 1, -p 15, -256, -129, -128, -1, 0, 1, 2, 7
  , 127, 128, 255, 256, p 8 + p 7, p 15 - 1, p 15, p 16 - 1, p 16
  , p 16 + p 15, p 31 - 1, p 31, p 32, p 32 + p 31, p 53 + 1, p 60 - 1, p 60
  , p 60 + 1, p 62, maxBound ]

-- The ints for binary ops: each pair is one line.
{-# NOINLINE ints2 #-}
ints2 :: [Int]
ints2 =
  [ minBound, minBound + 1, -p 60 - 1, -p 31, -129, -1, 0, 1, 2, 7, 255
  , p 32, p 60 - 1, p 60, p 62, maxBound ]

{-# NOINLINE wordList #-}
wordList :: [Word]
wordList =
  [ 0, 1, 2, 7, 127, 128, 255, 256, pw 15 - 1, pw 15, pw 16 - 1, pw 16
  , pw 31 - 1, pw 31, pw 32 - 1, pw 32
  , pw 53 + 1, pw 60 - 1, pw 60, pw 60 + 1, pw 62, pw 63 - 1, pw 63
  , pw 63 + 1, maxBound - 1, maxBound ]

{-# NOINLINE words2 #-}
words2 :: [Word]
words2 =
  [ 0, 1, 2, 7, 255, pw 32 - 1, pw 32, pw 60 - 1, pw 60, pw 62, pw 63 - 1
  , pw 63, pw 63 + 1, maxBound - 1, maxBound ]

-- Shift counts: only [0, 64). Other counts are undefined.
{-# NOINLINE counts #-}
counts :: [Int]
counts = [0, 1, 2, 7, 31, 32, 33, 59, 60, 61, 62, 63]

-- Code points, surrogates too (a Char# can hold one).
{-# NOINLINE codes #-}
codes :: [Int]
codes =
  [ 0, 1, 65, 97, 127, 128, 255, 256, 0xD7FF, 0xD800, 0xDFFF, 0xE000
  , 0xFFFF, 0x10000, 0x10FFFF ]

pairs :: [a] -> [(a, a)]
pairs xs = [(a, b) | a <- xs, b <- xs]

-- No division by 0, no minBound quot -1.
intDivs :: [(Int, Int)]
intDivs = [(a, b) | (a, b) <- pairs ints2, b /= 0, not (a == minBound && b == -1)]

wordDivs :: [(Word, Word)]
wordDivs = [(a, b) | (a, b) <- pairs words2, b /= 0]

intShifts :: [(Int, Int)]
intShifts = [(a, n) | a <- ints, n <- counts]

wordShifts :: [(Word, Int)]
wordShifts = [(a, n) | a <- wordList, n <- counts]

-- Int# -----------------------------------------------------------------

showI :: Int# -> String
showI x = show (I# x)

showW :: Word# -> String
showW x = show (W# x)

ii_i :: String -> (Int# -> Int# -> Int#) -> [(Int, Int)] -> [String]
ii_i occ f xs = [row occ [show a, show b] [showI (f x y)] | (a@(I# x), b@(I# y)) <- xs]

ii_ii :: String -> (Int# -> Int# -> (# Int#, Int# #)) -> [(Int, Int)] -> [String]
ii_ii occ f xs =
  [ case f x y of (# q, r #) -> row occ [show a, show b] [showI q, showI r]
  | (a@(I# x), b@(I# y)) <- xs ]

i_i :: String -> (Int# -> Int#) -> [Int] -> [String]
i_i occ f xs = [row occ [show a] [showI (f x)] | a@(I# x) <- xs]

i_w :: String -> (Int# -> Word#) -> [Int] -> [String]
i_w occ f xs = [row occ [show a] [showW (f x)] | a@(I# x) <- xs]

i_c :: String -> (Int# -> Char#) -> [Int] -> [String]
i_c occ f xs = [row occ [show a] [show (ord (C# (f x)))] | a@(I# x) <- xs]

intRows :: [String]
intRows =
  concat
    [ ii_i "+#" (+#) (pairs ints2)
    , ii_i "-#" (-#) (pairs ints2)
    , ii_i "*#" (*#) (pairs ints2)
    , ii_i "quotInt#" quotInt# intDivs
    , ii_i "remInt#" remInt# intDivs
    , ii_ii "quotRemInt#" quotRemInt# intDivs
    , ii_i "andI#" andI# (pairs ints2)
    , ii_i "orI#" orI# (pairs ints2)
    , ii_i "xorI#" xorI# (pairs ints2)
    , i_i "notI#" notI# ints
    , i_i "negateInt#" negateInt# ints
    , ii_i ">#" (>#) (pairs ints2)
    , ii_i ">=#" (>=#) (pairs ints2)
    , ii_i "==#" (==#) (pairs ints2)
    , ii_i "/=#" (/=#) (pairs ints2)
    , ii_i "<#" (<#) (pairs ints2)
    , ii_i "<=#" (<=#) (pairs ints2)
    , i_c "chr#" chr# codes
    , i_w "int2Word#" int2Word# ints
    , ii_i "uncheckedIShiftL#" uncheckedIShiftL# intShifts
    , ii_i "uncheckedIShiftRA#" uncheckedIShiftRA# intShifts
    , ii_i "uncheckedIShiftRL#" uncheckedIShiftRL# intShifts
    ]

-- Word# ----------------------------------------------------------------

ww_w :: String -> (Word# -> Word# -> Word#) -> [(Word, Word)] -> [String]
ww_w occ f xs = [row occ [show a, show b] [showW (f x y)] | (a@(W# x), b@(W# y)) <- xs]

ww_ww :: String -> (Word# -> Word# -> (# Word#, Word# #)) -> [(Word, Word)] -> [String]
ww_ww occ f xs =
  [ case f x y of (# q, r #) -> row occ [show a, show b] [showW q, showW r]
  | (a@(W# x), b@(W# y)) <- xs ]

ww_i :: String -> (Word# -> Word# -> Int#) -> [(Word, Word)] -> [String]
ww_i occ f xs = [row occ [show a, show b] [showI (f x y)] | (a@(W# x), b@(W# y)) <- xs]

w_w :: String -> (Word# -> Word#) -> [Word] -> [String]
w_w occ f xs = [row occ [show a] [showW (f x)] | a@(W# x) <- xs]

w_i :: String -> (Word# -> Int#) -> [Word] -> [String]
w_i occ f xs = [row occ [show a] [showI (f x)] | a@(W# x) <- xs]

wi_w :: String -> (Word# -> Int# -> Word#) -> [(Word, Int)] -> [String]
wi_w occ f xs = [row occ [show a, show b] [showW (f x y)] | (a@(W# x), b@(I# y)) <- xs]

wordRows :: [String]
wordRows =
  concat
    [ ww_w "plusWord#" plusWord# (pairs words2)
    , ww_w "minusWord#" minusWord# (pairs words2)
    , ww_w "timesWord#" timesWord# (pairs words2)
    , ww_w "quotWord#" quotWord# wordDivs
    , ww_w "remWord#" remWord# wordDivs
    , ww_ww "quotRemWord#" quotRemWord# wordDivs
    , ww_w "and#" and# (pairs words2)
    , ww_w "or#" or# (pairs words2)
    , ww_w "xor#" xor# (pairs words2)
    , w_w "not#" not# wordList
    , wi_w "uncheckedShiftL#" uncheckedShiftL# wordShifts
    , wi_w "uncheckedShiftRL#" uncheckedShiftRL# wordShifts
    , w_i "word2Int#" word2Int# wordList
    , ww_i "gtWord#" gtWord# (pairs words2)
    , ww_i "geWord#" geWord# (pairs words2)
    , ww_i "eqWord#" eqWord# (pairs words2)
    , ww_i "neWord#" neWord# (pairs words2)
    , ww_i "ltWord#" ltWord# (pairs words2)
    , ww_i "leWord#" leWord# (pairs words2)
    ]

-- Char# ----------------------------------------------------------------

chars :: [Char]
chars = map toEnum codes

cc_i :: String -> (Char# -> Char# -> Int#) -> [String]
cc_i occ f =
  [ row occ [show (ord a), show (ord b)] [showI (f x y)]
  | (a@(C# x), b@(C# y)) <- pairs chars ]

charRows :: [String]
charRows =
  concat
    [ [row "ord#" [show (ord a)] [showI (ord# x)] | a@(C# x) <- chars]
    , cc_i "gtChar#" gtChar#
    , cc_i "geChar#" geChar#
    , cc_i "eqChar#" eqChar#
    , cc_i "neChar#" neChar#
    , cc_i "ltChar#" ltChar#
    , cc_i "leChar#" leChar#
    ]

-- Narrowings -----------------------------------------------------------

narrowRows :: [String]
narrowRows =
  concat
    [ i_i "narrow8Int#" narrow8Int# ints
    , i_i "narrow16Int#" narrow16Int# ints
    , i_i "narrow32Int#" narrow32Int# ints
    , w_w "narrow8Word#" narrow8Word# wordList
    , w_w "narrow16Word#" narrow16Word# wordList
    , w_w "narrow32Word#" narrow32Word# wordList
    ]

-- Int64# ---------------------------------------------------------------

showJ :: Int64# -> String
showJ x = show (I64# x)

{-# NOINLINE ints64 #-}
ints64 :: [Int64]
ints64 = map fromIntegral ints

{-# NOINLINE ints64x2 #-}
ints64x2 :: [(Int64, Int64)]
ints64x2 = [(fromIntegral a, fromIntegral b) | (a, b) <- pairs ints2]

int64Divs :: [(Int64, Int64)]
int64Divs = [(fromIntegral a, fromIntegral b) | (a, b) <- intDivs]

int64Shifts :: [(Int64, Int)]
int64Shifts = [(fromIntegral a, n) | (a, n) <- intShifts]

jj_j :: String -> (Int64# -> Int64# -> Int64#) -> [(Int64, Int64)] -> [String]
jj_j occ f xs =
  [row occ [show a, show b] [showJ (f x y)] | (a@(I64# x), b@(I64# y)) <- xs]

jj_i :: String -> (Int64# -> Int64# -> Int#) -> [String]
jj_i occ f =
  [row occ [show a, show b] [showI (f x y)] | (a@(I64# x), b@(I64# y)) <- ints64x2]

ji_j :: String -> (Int64# -> Int# -> Int64#) -> [String]
ji_j occ f =
  [row occ [show a, show b] [showJ (f x y)] | (a@(I64# x), b@(I# y)) <- int64Shifts]

int64Rows :: [String]
int64Rows =
  concat
    [ [row "int64ToInt#" [show a] [showI (int64ToInt# x)] | a@(I64# x) <- ints64]
    , [row "intToInt64#" [show a] [showJ (intToInt64# x)] | a@(I# x) <- ints]
    , [row "negateInt64#" [show a] [showJ (negateInt64# x)] | a@(I64# x) <- ints64]
    , jj_j "plusInt64#" plusInt64# ints64x2
    , jj_j "subInt64#" subInt64# ints64x2
    , jj_j "timesInt64#" timesInt64# ints64x2
    , jj_j "quotInt64#" quotInt64# int64Divs
    , jj_j "remInt64#" remInt64# int64Divs
    , ji_j "uncheckedIShiftL64#" uncheckedIShiftL64#
    , ji_j "uncheckedIShiftRA64#" uncheckedIShiftRA64#
    , ji_j "uncheckedIShiftRL64#" uncheckedIShiftRL64#
    , [ row "int64ToWord64#" [show a] [show (W64# (int64ToWord64# x))]
      | a@(I64# x) <- ints64 ]
    , jj_i "eqInt64#" eqInt64#
    , jj_i "geInt64#" geInt64#
    , jj_i "gtInt64#" gtInt64#
    , jj_i "leInt64#" leInt64#
    , jj_i "ltInt64#" ltInt64#
    , jj_i "neInt64#" neInt64#
    ]

-- Word64# --------------------------------------------------------------

showV :: Word64# -> String
showV x = show (W64# x)

{-# NOINLINE words64 #-}
words64 :: [Word64]
words64 = map fromIntegral wordList

{-# NOINLINE words64x2 #-}
words64x2 :: [(Word64, Word64)]
words64x2 = [(fromIntegral a, fromIntegral b) | (a, b) <- pairs words2]

word64Divs :: [(Word64, Word64)]
word64Divs = [(fromIntegral a, fromIntegral b) | (a, b) <- wordDivs]

word64Shifts :: [(Word64, Int)]
word64Shifts = [(fromIntegral a, n) | (a, n) <- wordShifts]

vv_v :: String -> (Word64# -> Word64# -> Word64#) -> [(Word64, Word64)] -> [String]
vv_v occ f xs =
  [row occ [show a, show b] [showV (f x y)] | (a@(W64# x), b@(W64# y)) <- xs]

vv_i :: String -> (Word64# -> Word64# -> Int#) -> [String]
vv_i occ f =
  [row occ [show a, show b] [showI (f x y)] | (a@(W64# x), b@(W64# y)) <- words64x2]

vi_v :: String -> (Word64# -> Int# -> Word64#) -> [String]
vi_v occ f =
  [row occ [show a, show b] [showV (f x y)] | (a@(W64# x), b@(I# y)) <- word64Shifts]

word64Rows :: [String]
word64Rows =
  concat
    [ [row "word64ToWord#" [show a] [showW (word64ToWord# x)] | a@(W64# x) <- words64]
    , [row "wordToWord64#" [show a] [showV (wordToWord64# x)] | a@(W# x) <- wordList]
    , vv_v "plusWord64#" plusWord64# words64x2
    , vv_v "subWord64#" subWord64# words64x2
    , vv_v "timesWord64#" timesWord64# words64x2
    , vv_v "quotWord64#" quotWord64# word64Divs
    , vv_v "remWord64#" remWord64# word64Divs
    , vv_v "and64#" and64# words64x2
    , vv_v "or64#" or64# words64x2
    , vv_v "xor64#" xor64# words64x2
    , [row "not64#" [show a] [showV (not64# x)] | a@(W64# x) <- words64]
    , vi_v "uncheckedShiftL64#" uncheckedShiftL64#
    , vi_v "uncheckedShiftRL64#" uncheckedShiftRL64#
    , [ row "word64ToInt64#" [show a] [showJ (word64ToInt64# x)]
      | a@(W64# x) <- words64 ]
    , vv_i "eqWord64#" eqWord64#
    , vv_i "geWord64#" geWord64#
    , vv_i "gtWord64#" gtWord64#
    , vv_i "leWord64#" leWord64#
    , vv_i "ltWord64#" ltWord64#
    , vv_i "neWord64#" neWord64#
    ]

-- Carry and double-word -----------------------------------------------

-- Products at the edge of 64 bits: 2^31 * 2^31 fits, 2^32 * 2^31 is
-- 2^63 (too big), -2^32 * 2^31 is -2^63 (fits), 3037000499^2 is the
-- biggest square that fits.
{-# NOINLINE intMuls #-}
intMuls :: [(Int, Int)]
intMuls =
  pairs ints2
    ++ [ (p 31, p 31), (p 32, p 31), (-p 32, p 31), (3037000499, 3037000499)
       , (3037000500, 3037000500), (minBound, -1), (-1, minBound), (minBound, 1)
       , (minBound, 2) ]

-- Word pairs for the carry ops: products at the edge of 64 bits too.
{-# NOINLINE wordMuls #-}
wordMuls :: [(Word, Word)]
wordMuls = pairs words2 ++ [(pw 32, pw 32), (pw 32 - 1, pw 32 + 1), (pw 63, 2)]

-- quotRemWord2# hi lo d: only hi < d. d = 0 and hi >= d are undefined
-- (Note [Undefined primops]). (d - 1, maxBound, d) gives the biggest
-- quotient.
{-# NOINLINE wordDivs2 #-}
wordDivs2 :: [(Word, Word, Word)]
wordDivs2 =
  [ (h, l, d)
  | d <- filter (/= 0) words2
  , h <- nub (filter (< d) [0, 1, d `div` 2, d - 1])
  , l <- [0, 1, pw 63, maxBound] ]

-- An op with three Int# results: timesInt2#.
ii_iii
  :: String -> (Int# -> Int# -> (# Int#, Int#, Int# #)) -> [(Int, Int)] -> [String]
ii_iii occ f xs =
  [ case f x y of (# c, h, l #) -> row occ [show a, show b] [showI c, showI h, showI l]
  | (a@(I# x), b@(I# y)) <- xs ]

-- An op with a Word# and an Int# result: addWordC#, subWordC#.
ww_wi :: String -> (Word# -> Word# -> (# Word#, Int# #)) -> [(Word, Word)] -> [String]
ww_wi occ f xs =
  [ case f x y of (# r, c #) -> row occ [show a, show b] [showW r, showI c]
  | (a@(W# x), b@(W# y)) <- xs ]

-- An op on three Word#s with two results: quotRemWord2#.
www_ww
  :: String -> (Word# -> Word# -> Word# -> (# Word#, Word# #))
  -> [(Word, Word, Word)] -> [String]
www_ww occ f xs =
  [ case f x y z of (# q, r #) -> row occ [show a, show b, show c] [showW q, showW r]
  | (a@(W# x), b@(W# y), c@(W# z)) <- xs ]

-- The carry and double-word ops.
carryRows :: [String]
carryRows =
  concat
    [ ii_ii "addIntC#" addIntC# intMuls
    , ii_ii "subIntC#" subIntC# intMuls
    , ii_iii "timesInt2#" timesInt2# intMuls
    , ii_i "mulIntMayOflo#" mulIntMayOflo# intMuls
    , ww_wi "addWordC#" addWordC# wordMuls
    , ww_wi "subWordC#" subWordC# wordMuls
    , ww_ww "plusWord2#" plusWord2# wordMuls
    , ww_ww "timesWord2#" timesWord2# wordMuls
    , www_ww "quotRemWord2#" quotRemWord2# wordDivs2
    ]

-- Bit ops --------------------------------------------------------------

-- wordList, plus garbage above 8, 16 and 32 bits, and zero low parts
-- (so clz and ctz give N).
{-# NOINLINE bitWords #-}
bitWords :: [Word]
bitWords =
  wordList
    ++ [ 0x100, 0x1ff, 0xff00, 0x1ffff, 0xffff0000, 0x100000000, 0x1ffffffff
       , 0x12345678abcdef01, 0xffffffff00000001, 0xa55ac33c5aa53cc3 ]

-- bitWords as Word64#, for the 64 forms.
{-# NOINLINE bitWords64 #-}
bitWords64 :: [Word64]
bitWords64 = map fromIntegral bitWords

-- pdep and pext: full masks for each width, and masks with garbage.
{-# NOINLINE depPairs #-}
depPairs :: [(Word, Word)]
depPairs =
  [ (src, mask)
  | src <- [0, 1, 0x1ff, 0xff00, 0x12345678abcdef01, pw 63, maxBound]
  , mask <-
      [ 0, 1, 0xff, 0x101, 0xf0f0, 0xffff, 0xffff0000, 0xffffffff
      , 0x5555555555555555, 0xaaaaaaaaaaaaaaaa, 0x8000000000000001, maxBound ] ]

-- depPairs as Word64#, for pdep64# and pext64#.
{-# NOINLINE depPairs64 #-}
depPairs64 :: [(Word64, Word64)]
depPairs64 = [(fromIntegral a, fromIntegral b) | (a, b) <- depPairs]

-- A Word64# op with a Word# result: popCnt64#, clz64#, ctz64#.
v_w :: String -> (Word64# -> Word#) -> [Word64] -> [String]
v_w occ f xs = [row occ [show a] [showW (f x)] | a@(W64# x) <- xs]

-- A unary Word64# op: byteSwap64#, bitReverse64#.
v_v :: String -> (Word64# -> Word64#) -> [Word64] -> [String]
v_v occ f xs = [row occ [show a] [showV (f x)] | a@(W64# x) <- xs]

-- byteSwap16/32# and bitReverse8/16/32#: GHC leaves the bits above N
-- undefined, and the NCG does leave garbage there (bitReverse16#).
-- We give 0 there, so the GHC side drops them with narrow.
w_wn :: (Word# -> Word#) -> String -> (Word# -> Word#) -> [Word] -> [String]
w_wn narrow occ f = w_w occ (\x -> narrow (f x))

-- The bit ops.
bitRows :: [String]
bitRows =
  concat
    [ w_w "popCnt8#" popCnt8# bitWords
    , w_w "popCnt16#" popCnt16# bitWords
    , w_w "popCnt32#" popCnt32# bitWords
    , v_w "popCnt64#" popCnt64# bitWords64
    , w_w "popCnt#" popCnt# bitWords
    , w_w "clz8#" clz8# bitWords
    , w_w "clz16#" clz16# bitWords
    , w_w "clz32#" clz32# bitWords
    , v_w "clz64#" clz64# bitWords64
    , w_w "clz#" clz# bitWords
    , w_w "ctz8#" ctz8# bitWords
    , w_w "ctz16#" ctz16# bitWords
    , w_w "ctz32#" ctz32# bitWords
    , v_w "ctz64#" ctz64# bitWords64
    , w_w "ctz#" ctz# bitWords
    , w_wn narrow16Word# "byteSwap16#" byteSwap16# bitWords
    , w_wn narrow32Word# "byteSwap32#" byteSwap32# bitWords
    , v_v "byteSwap64#" byteSwap64# bitWords64
    , w_w "byteSwap#" byteSwap# bitWords
    , w_wn narrow8Word# "bitReverse8#" bitReverse8# bitWords
    , w_wn narrow16Word# "bitReverse16#" bitReverse16# bitWords
    , w_wn narrow32Word# "bitReverse32#" bitReverse32# bitWords
    , v_v "bitReverse64#" bitReverse64# bitWords64
    , w_w "bitReverse#" bitReverse# bitWords
    , ww_w "pdep8#" pdep8# depPairs
    , ww_w "pdep16#" pdep16# depPairs
    , ww_w "pdep32#" pdep32# depPairs
    , vv_v "pdep64#" pdep64# depPairs64
    , ww_w "pdep#" pdep# depPairs
    , ww_w "pext8#" pext8# depPairs
    , ww_w "pext16#" pext16# depPairs
    , ww_w "pext32#" pext32# depPairs
    , vv_v "pext64#" pext64# depPairs64
    , ww_w "pext#" pext# depPairs
    ]

-- IntN# and WordN# -----------------------------------------------------

-- The narrow ops go through Int# and Word#: the args are turned into
-- IntN#/WordN# with intToIntN#/wordToWordN#, and the result back with
-- intNToInt#/wordNToWord#. So the Int# and Word# helpers above do the
-- rest. Inputs are the edges of N bits: both bounds, 2^(N-1) (the sign
-- bit of a word) and their neighbours. Words also get one value with
-- mixed bits, for and/or/xor.
--
-- Keep these in range: the lifts would wrap a value that isn't, and
-- our side would get it raw.

narrowInts :: Int -> [Int]
narrowInts n = [-h, -h + 1, -(h `div` 2), -2, -1, 0, 1, 2, h `div` 2, h - 2, h - 1]
  where h = p (n - 1)

narrowWords :: Int -> [Word]
narrowWords n = [0, 1, 2, h - 1, h, h + 1, 0xA55AC33C `mod` m, m - 2, m - 1]
  where
    h = pw (n - 1)
    m = pw n

-- No division by 0, no minBound quot -1.
narrowIntDivs :: [Int] -> [(Int, Int)]
narrowIntDivs xs = [(a, b) | (a, b) <- pairs xs, b /= 0, not (a == minimum xs && b == -1)]

narrowWordDivs :: [Word] -> [(Word, Word)]
narrowWordDivs xs = [(a, b) | (a, b) <- pairs xs, b /= 0]

-- Shift counts in [0, N). Other counts are undefined.
narrowCounts :: Int -> [Int]
narrowCounts n = filter (< n) [0, 1, 2, 3, 5, 7, 8, 9, 13, 15, 16, 17, 29, 30, 31]

-- Int8# and Word8#

{-# NOINLINE int8s #-}
int8s :: [Int]
int8s = narrowInts 8

{-# NOINLINE word8s #-}
word8s :: [Word]
word8s = narrowWords 8

-- Int8# ops as Int# ops: binary, quotRem, compare, unary, shift.
bI8 :: (Int8# -> Int8# -> Int8#) -> Int# -> Int# -> Int#
bI8 f x y = int8ToInt# (f (intToInt8# x) (intToInt8# y))

qI8 :: (Int8# -> Int8# -> (# Int8#, Int8# #)) -> Int# -> Int# -> (# Int#, Int# #)
qI8 f x y =
  case f (intToInt8# x) (intToInt8# y) of
    (# q, r #) -> (# int8ToInt# q, int8ToInt# r #)

cI8 :: (Int8# -> Int8# -> Int#) -> Int# -> Int# -> Int#
cI8 f x y = f (intToInt8# x) (intToInt8# y)

uI8 :: (Int8# -> Int8#) -> Int# -> Int#
uI8 f x = int8ToInt# (f (intToInt8# x))

sI8 :: (Int8# -> Int# -> Int8#) -> Int# -> Int# -> Int#
sI8 f x k = int8ToInt# (f (intToInt8# x) k)

-- Word8# ops as Word# ops, the same way.
bW8 :: (Word8# -> Word8# -> Word8#) -> Word# -> Word# -> Word#
bW8 f x y = word8ToWord# (f (wordToWord8# x) (wordToWord8# y))

qW8
  :: (Word8# -> Word8# -> (# Word8#, Word8# #))
  -> Word# -> Word# -> (# Word#, Word# #)
qW8 f x y =
  case f (wordToWord8# x) (wordToWord8# y) of
    (# q, r #) -> (# word8ToWord# q, word8ToWord# r #)

cW8 :: (Word8# -> Word8# -> Int#) -> Word# -> Word# -> Int#
cW8 f x y = f (wordToWord8# x) (wordToWord8# y)

uW8 :: (Word8# -> Word8#) -> Word# -> Word#
uW8 f x = word8ToWord# (f (wordToWord8# x))

sW8 :: (Word8# -> Int# -> Word8#) -> Word# -> Int# -> Word#
sW8 f x k = word8ToWord# (f (wordToWord8# x) k)

int8Rows :: [String]
int8Rows =
  concat
    [ i_i "int8ToInt#" (\x -> int8ToInt# (intToInt8# x)) int8s
    , i_i "intToInt8#" (\x -> int8ToInt# (intToInt8# x)) ints
    , i_i "negateInt8#" (uI8 negateInt8#) int8s
    , ii_i "plusInt8#" (bI8 plusInt8#) (pairs int8s)
    , ii_i "subInt8#" (bI8 subInt8#) (pairs int8s)
    , ii_i "timesInt8#" (bI8 timesInt8#) (pairs int8s)
    , ii_i "quotInt8#" (bI8 quotInt8#) (narrowIntDivs int8s)
    , ii_i "remInt8#" (bI8 remInt8#) (narrowIntDivs int8s)
    , ii_ii "quotRemInt8#" (qI8 quotRemInt8#) (narrowIntDivs int8s)
    , ii_i "uncheckedShiftLInt8#" (sI8 uncheckedShiftLInt8#) shifts
    , ii_i "uncheckedShiftRAInt8#" (sI8 uncheckedShiftRAInt8#) shifts
    , ii_i "uncheckedShiftRLInt8#" (sI8 uncheckedShiftRLInt8#) shifts
    , i_w "int8ToWord8#" (\x -> word8ToWord# (int8ToWord8# (intToInt8# x))) int8s
    , ii_i "eqInt8#" (cI8 eqInt8#) (pairs int8s)
    , ii_i "geInt8#" (cI8 geInt8#) (pairs int8s)
    , ii_i "gtInt8#" (cI8 gtInt8#) (pairs int8s)
    , ii_i "leInt8#" (cI8 leInt8#) (pairs int8s)
    , ii_i "ltInt8#" (cI8 ltInt8#) (pairs int8s)
    , ii_i "neInt8#" (cI8 neInt8#) (pairs int8s)
    ]
  where shifts = [(a, k) | a <- int8s, k <- narrowCounts 8]

word8Rows :: [String]
word8Rows =
  concat
    [ w_w "word8ToWord#" (\x -> word8ToWord# (wordToWord8# x)) word8s
    , w_w "wordToWord8#" (\x -> word8ToWord# (wordToWord8# x)) wordList
    , ww_w "plusWord8#" (bW8 plusWord8#) (pairs word8s)
    , ww_w "subWord8#" (bW8 subWord8#) (pairs word8s)
    , ww_w "timesWord8#" (bW8 timesWord8#) (pairs word8s)
    , ww_w "quotWord8#" (bW8 quotWord8#) (narrowWordDivs word8s)
    , ww_w "remWord8#" (bW8 remWord8#) (narrowWordDivs word8s)
    , ww_ww "quotRemWord8#" (qW8 quotRemWord8#) (narrowWordDivs word8s)
    , ww_w "andWord8#" (bW8 andWord8#) (pairs word8s)
    , ww_w "orWord8#" (bW8 orWord8#) (pairs word8s)
    , ww_w "xorWord8#" (bW8 xorWord8#) (pairs word8s)
    , w_w "notWord8#" (uW8 notWord8#) word8s
    , wi_w "uncheckedShiftLWord8#" (sW8 uncheckedShiftLWord8#) shifts
    , wi_w "uncheckedShiftRLWord8#" (sW8 uncheckedShiftRLWord8#) shifts
    , w_i "word8ToInt8#" (\x -> int8ToInt# (word8ToInt8# (wordToWord8# x))) word8s
    , ww_i "eqWord8#" (cW8 eqWord8#) (pairs word8s)
    , ww_i "geWord8#" (cW8 geWord8#) (pairs word8s)
    , ww_i "gtWord8#" (cW8 gtWord8#) (pairs word8s)
    , ww_i "leWord8#" (cW8 leWord8#) (pairs word8s)
    , ww_i "ltWord8#" (cW8 ltWord8#) (pairs word8s)
    , ww_i "neWord8#" (cW8 neWord8#) (pairs word8s)
    ]
  where shifts = [(a, k) | a <- word8s, k <- narrowCounts 8]

-- Int16# and Word16#

{-# NOINLINE int16s #-}
int16s :: [Int]
int16s = narrowInts 16

{-# NOINLINE word16s #-}
word16s :: [Word]
word16s = narrowWords 16

-- Int16# ops as Int# ops: binary, quotRem, compare, unary, shift.
bI16 :: (Int16# -> Int16# -> Int16#) -> Int# -> Int# -> Int#
bI16 f x y = int16ToInt# (f (intToInt16# x) (intToInt16# y))

qI16 :: (Int16# -> Int16# -> (# Int16#, Int16# #)) -> Int# -> Int# -> (# Int#, Int# #)
qI16 f x y =
  case f (intToInt16# x) (intToInt16# y) of
    (# q, r #) -> (# int16ToInt# q, int16ToInt# r #)

cI16 :: (Int16# -> Int16# -> Int#) -> Int# -> Int# -> Int#
cI16 f x y = f (intToInt16# x) (intToInt16# y)

uI16 :: (Int16# -> Int16#) -> Int# -> Int#
uI16 f x = int16ToInt# (f (intToInt16# x))

sI16 :: (Int16# -> Int# -> Int16#) -> Int# -> Int# -> Int#
sI16 f x k = int16ToInt# (f (intToInt16# x) k)

-- Word16# ops as Word# ops, the same way.
bW16 :: (Word16# -> Word16# -> Word16#) -> Word# -> Word# -> Word#
bW16 f x y = word16ToWord# (f (wordToWord16# x) (wordToWord16# y))

qW16
  :: (Word16# -> Word16# -> (# Word16#, Word16# #))
  -> Word# -> Word# -> (# Word#, Word# #)
qW16 f x y =
  case f (wordToWord16# x) (wordToWord16# y) of
    (# q, r #) -> (# word16ToWord# q, word16ToWord# r #)

cW16 :: (Word16# -> Word16# -> Int#) -> Word# -> Word# -> Int#
cW16 f x y = f (wordToWord16# x) (wordToWord16# y)

uW16 :: (Word16# -> Word16#) -> Word# -> Word#
uW16 f x = word16ToWord# (f (wordToWord16# x))

sW16 :: (Word16# -> Int# -> Word16#) -> Word# -> Int# -> Word#
sW16 f x k = word16ToWord# (f (wordToWord16# x) k)

int16Rows :: [String]
int16Rows =
  concat
    [ i_i "int16ToInt#" (\x -> int16ToInt# (intToInt16# x)) int16s
    , i_i "intToInt16#" (\x -> int16ToInt# (intToInt16# x)) ints
    , i_i "negateInt16#" (uI16 negateInt16#) int16s
    , ii_i "plusInt16#" (bI16 plusInt16#) (pairs int16s)
    , ii_i "subInt16#" (bI16 subInt16#) (pairs int16s)
    , ii_i "timesInt16#" (bI16 timesInt16#) (pairs int16s)
    , ii_i "quotInt16#" (bI16 quotInt16#) (narrowIntDivs int16s)
    , ii_i "remInt16#" (bI16 remInt16#) (narrowIntDivs int16s)
    , ii_ii "quotRemInt16#" (qI16 quotRemInt16#) (narrowIntDivs int16s)
    , ii_i "uncheckedShiftLInt16#" (sI16 uncheckedShiftLInt16#) shifts
    , ii_i "uncheckedShiftRAInt16#" (sI16 uncheckedShiftRAInt16#) shifts
    , ii_i "uncheckedShiftRLInt16#" (sI16 uncheckedShiftRLInt16#) shifts
    , i_w "int16ToWord16#" (\x -> word16ToWord# (int16ToWord16# (intToInt16# x))) int16s
    , ii_i "eqInt16#" (cI16 eqInt16#) (pairs int16s)
    , ii_i "geInt16#" (cI16 geInt16#) (pairs int16s)
    , ii_i "gtInt16#" (cI16 gtInt16#) (pairs int16s)
    , ii_i "leInt16#" (cI16 leInt16#) (pairs int16s)
    , ii_i "ltInt16#" (cI16 ltInt16#) (pairs int16s)
    , ii_i "neInt16#" (cI16 neInt16#) (pairs int16s)
    ]
  where shifts = [(a, k) | a <- int16s, k <- narrowCounts 16]

word16Rows :: [String]
word16Rows =
  concat
    [ w_w "word16ToWord#" (\x -> word16ToWord# (wordToWord16# x)) word16s
    , w_w "wordToWord16#" (\x -> word16ToWord# (wordToWord16# x)) wordList
    , ww_w "plusWord16#" (bW16 plusWord16#) (pairs word16s)
    , ww_w "subWord16#" (bW16 subWord16#) (pairs word16s)
    , ww_w "timesWord16#" (bW16 timesWord16#) (pairs word16s)
    , ww_w "quotWord16#" (bW16 quotWord16#) (narrowWordDivs word16s)
    , ww_w "remWord16#" (bW16 remWord16#) (narrowWordDivs word16s)
    , ww_ww "quotRemWord16#" (qW16 quotRemWord16#) (narrowWordDivs word16s)
    , ww_w "andWord16#" (bW16 andWord16#) (pairs word16s)
    , ww_w "orWord16#" (bW16 orWord16#) (pairs word16s)
    , ww_w "xorWord16#" (bW16 xorWord16#) (pairs word16s)
    , w_w "notWord16#" (uW16 notWord16#) word16s
    , wi_w "uncheckedShiftLWord16#" (sW16 uncheckedShiftLWord16#) shifts
    , wi_w "uncheckedShiftRLWord16#" (sW16 uncheckedShiftRLWord16#) shifts
    , w_i "word16ToInt16#" (\x -> int16ToInt# (word16ToInt16# (wordToWord16# x))) word16s
    , ww_i "eqWord16#" (cW16 eqWord16#) (pairs word16s)
    , ww_i "geWord16#" (cW16 geWord16#) (pairs word16s)
    , ww_i "gtWord16#" (cW16 gtWord16#) (pairs word16s)
    , ww_i "leWord16#" (cW16 leWord16#) (pairs word16s)
    , ww_i "ltWord16#" (cW16 ltWord16#) (pairs word16s)
    , ww_i "neWord16#" (cW16 neWord16#) (pairs word16s)
    ]
  where shifts = [(a, k) | a <- word16s, k <- narrowCounts 16]

-- Int32# and Word32#

{-# NOINLINE int32s #-}
int32s :: [Int]
int32s = narrowInts 32

{-# NOINLINE word32s #-}
word32s :: [Word]
word32s = narrowWords 32

-- Int32# ops as Int# ops: binary, quotRem, compare, unary, shift.
bI32 :: (Int32# -> Int32# -> Int32#) -> Int# -> Int# -> Int#
bI32 f x y = int32ToInt# (f (intToInt32# x) (intToInt32# y))

qI32 :: (Int32# -> Int32# -> (# Int32#, Int32# #)) -> Int# -> Int# -> (# Int#, Int# #)
qI32 f x y =
  case f (intToInt32# x) (intToInt32# y) of
    (# q, r #) -> (# int32ToInt# q, int32ToInt# r #)

cI32 :: (Int32# -> Int32# -> Int#) -> Int# -> Int# -> Int#
cI32 f x y = f (intToInt32# x) (intToInt32# y)

uI32 :: (Int32# -> Int32#) -> Int# -> Int#
uI32 f x = int32ToInt# (f (intToInt32# x))

sI32 :: (Int32# -> Int# -> Int32#) -> Int# -> Int# -> Int#
sI32 f x k = int32ToInt# (f (intToInt32# x) k)

-- Word32# ops as Word# ops, the same way.
bW32 :: (Word32# -> Word32# -> Word32#) -> Word# -> Word# -> Word#
bW32 f x y = word32ToWord# (f (wordToWord32# x) (wordToWord32# y))

qW32
  :: (Word32# -> Word32# -> (# Word32#, Word32# #))
  -> Word# -> Word# -> (# Word#, Word# #)
qW32 f x y =
  case f (wordToWord32# x) (wordToWord32# y) of
    (# q, r #) -> (# word32ToWord# q, word32ToWord# r #)

cW32 :: (Word32# -> Word32# -> Int#) -> Word# -> Word# -> Int#
cW32 f x y = f (wordToWord32# x) (wordToWord32# y)

uW32 :: (Word32# -> Word32#) -> Word# -> Word#
uW32 f x = word32ToWord# (f (wordToWord32# x))

sW32 :: (Word32# -> Int# -> Word32#) -> Word# -> Int# -> Word#
sW32 f x k = word32ToWord# (f (wordToWord32# x) k)

int32Rows :: [String]
int32Rows =
  concat
    [ i_i "int32ToInt#" (\x -> int32ToInt# (intToInt32# x)) int32s
    , i_i "intToInt32#" (\x -> int32ToInt# (intToInt32# x)) ints
    , i_i "negateInt32#" (uI32 negateInt32#) int32s
    , ii_i "plusInt32#" (bI32 plusInt32#) (pairs int32s)
    , ii_i "subInt32#" (bI32 subInt32#) (pairs int32s)
    , ii_i "timesInt32#" (bI32 timesInt32#) (pairs int32s)
    , ii_i "quotInt32#" (bI32 quotInt32#) (narrowIntDivs int32s)
    , ii_i "remInt32#" (bI32 remInt32#) (narrowIntDivs int32s)
    , ii_ii "quotRemInt32#" (qI32 quotRemInt32#) (narrowIntDivs int32s)
    , ii_i "uncheckedShiftLInt32#" (sI32 uncheckedShiftLInt32#) shifts
    , ii_i "uncheckedShiftRAInt32#" (sI32 uncheckedShiftRAInt32#) shifts
    , ii_i "uncheckedShiftRLInt32#" (sI32 uncheckedShiftRLInt32#) shifts
    , i_w "int32ToWord32#" (\x -> word32ToWord# (int32ToWord32# (intToInt32# x))) int32s
    , ii_i "eqInt32#" (cI32 eqInt32#) (pairs int32s)
    , ii_i "geInt32#" (cI32 geInt32#) (pairs int32s)
    , ii_i "gtInt32#" (cI32 gtInt32#) (pairs int32s)
    , ii_i "leInt32#" (cI32 leInt32#) (pairs int32s)
    , ii_i "ltInt32#" (cI32 ltInt32#) (pairs int32s)
    , ii_i "neInt32#" (cI32 neInt32#) (pairs int32s)
    ]
  where shifts = [(a, k) | a <- int32s, k <- narrowCounts 32]

word32Rows :: [String]
word32Rows =
  concat
    [ w_w "word32ToWord#" (\x -> word32ToWord# (wordToWord32# x)) word32s
    , w_w "wordToWord32#" (\x -> word32ToWord# (wordToWord32# x)) wordList
    , ww_w "plusWord32#" (bW32 plusWord32#) (pairs word32s)
    , ww_w "subWord32#" (bW32 subWord32#) (pairs word32s)
    , ww_w "timesWord32#" (bW32 timesWord32#) (pairs word32s)
    , ww_w "quotWord32#" (bW32 quotWord32#) (narrowWordDivs word32s)
    , ww_w "remWord32#" (bW32 remWord32#) (narrowWordDivs word32s)
    , ww_ww "quotRemWord32#" (qW32 quotRemWord32#) (narrowWordDivs word32s)
    , ww_w "andWord32#" (bW32 andWord32#) (pairs word32s)
    , ww_w "orWord32#" (bW32 orWord32#) (pairs word32s)
    , ww_w "xorWord32#" (bW32 xorWord32#) (pairs word32s)
    , w_w "notWord32#" (uW32 notWord32#) word32s
    , wi_w "uncheckedShiftLWord32#" (sW32 uncheckedShiftLWord32#) shifts
    , wi_w "uncheckedShiftRLWord32#" (sW32 uncheckedShiftRLWord32#) shifts
    , w_i "word32ToInt32#" (\x -> int32ToInt# (word32ToInt32# (wordToWord32# x))) word32s
    , ww_i "eqWord32#" (cW32 eqWord32#) (pairs word32s)
    , ww_i "geWord32#" (cW32 geWord32#) (pairs word32s)
    , ww_i "gtWord32#" (cW32 gtWord32#) (pairs word32s)
    , ww_i "leWord32#" (cW32 leWord32#) (pairs word32s)
    , ww_i "ltWord32#" (cW32 ltWord32#) (pairs word32s)
    , ww_i "neWord32#" (cW32 neWord32#) (pairs word32s)
    ]
  where shifts = [(a, k) | a <- word32s, k <- narrowCounts 32]

-- Double# and Float# ---------------------------------------------------

-- x as n hex digits, lower case.
hexN :: Integral a => Int -> a -> String
hexN n x = replicate (n - length h) '0' ++ h
  where h = showHex (toInteger x) ""

-- Args keep their bits; a NaN result is just nan (NaN bits differ by
-- origin, Note [Undefined float primops]).
argD :: Double -> String
argD d = "d:" ++ hexN 16 (castDoubleToWord64 d)

argF :: Float -> String
argF f = "f:" ++ hexN 8 (castFloatToWord32 f)

showD :: Double# -> String
showD x = if isNaN (D# x) then "d:nan" else argD (D# x)

showF :: Float# -> String
showF x = if isNaN (F# x) then "f:nan" else argF (F# x)

pd :: Int -> Double
pd n = 2 ^ n

pf :: Int -> Float
pf n = 2 ^ n

nan, inf :: Double
nan = 0 / 0
inf = 1 / 0

nanF, infF :: Float
nanF = 0 / 0
infF = 1 / 0

-- Signed zeros, ties for truncation, the edges of the Int# range,
-- the largest and smallest doubles, infinities and NaN.
{-# NOINLINE doubles #-}
doubles :: [Double]
doubles =
  [ 0, negate 0, 1, -1, 0.5, -0.5, 1.5, -1.5, 2.5, -2.75, 1.7, -1.7, 0.1, 1 / 3
  , pd 52 + 0.5, pd 53, pd 53 + 2, pd 60 - 128, pd 60, negate (pd 60)
  , negate (pd 60) - 256, pd 62, pd 63 - 1024, negate (pd 63), pd 63
  , negate (pd 63) - 2048, 1e19, 1e308, 1.7976931348623157e308, 2.2250738585072014e-308
  , 5e-324, inf, negate inf, nan ]

-- The doubles for binary ops: each pair is one line.
{-# NOINLINE doubles2 #-}
doubles2 :: [Double]
doubles2 =
  [ 0, negate 0, 1, -1, 0.5, -1.5, 0.1, 1 / 3, 3, pd 53, 1e308, 5e-324, inf
  , negate inf, nan ]

-- Doubles that round in binary32: ties (also between subnormals), the
-- edges of its range.
{-# NOINLINE toFloats #-}
toFloats :: [Double]
toFloats =
  doubles
    ++ [ pd 24 + 1, pd 24 + 3, 1 + 1 / pd 24, 1 + 1 / pd 24 + 1 / pd 52
       , 3.4028235677973366e38, 3.4028235677973362e38, 3.402823669209385e38
       , 1.401298464324817e-45, 7.006492321624085e-46, 7.006492321624087e-46
       , 1e-46, 1.1754942e-38, 3 / pd 150, 5 / pd 150 ]

{-# NOINLINE floats #-}
floats :: [Float]
floats =
  [ 0, negate 0, 1, -1, 0.5, -0.5, 1.5, -1.5, 2.5, -2.75, 1.7, -1.7, 0.1, 1 / 3
  , pf 23 + 0.5, pf 24, pf 24 + 2, pf 31, pf 60, negate (pf 60), pf 63 - pf 39
  , negate (pf 63), pf 63, 1e10, 3.4028235e38, 1.17549435e-38, 1.4e-45, infF
  , negate infF, nanF ]

{-# NOINLINE floats2 #-}
floats2 :: [Float]
floats2 =
  [ 0, negate 0, 1, -1, 0.5, -1.5, 0.1, 1 / 3, 3, pf 24, 3.4028235e38, 1.4e-45
  , infF, negate infF, nanF ]

-- double2Int# of NaN, +-inf and out of [-2^63, 2^63) is undefined.
toIntD :: [Double]
toIntD = filter (\d -> d >= negate (pd 63) && d < pd 63) doubles

toIntF :: [Float]
toIntF = filter (\f -> f >= negate (pf 63) && f < pf 63) floats

dd_d :: String -> (Double# -> Double# -> Double#) -> [String]
dd_d occ f =
  [row occ [argD a, argD b] [showD (f x y)] | (a@(D# x), b@(D# y)) <- pairs doubles2]

dd_i :: String -> (Double# -> Double# -> Int#) -> [String]
dd_i occ f =
  [row occ [argD a, argD b] [showI (f x y)] | (a@(D# x), b@(D# y)) <- pairs doubles2]

d_d :: String -> (Double# -> Double#) -> [String]
d_d occ f = [row occ [argD a] [showD (f x)] | a@(D# x) <- doubles]

ff_f :: String -> (Float# -> Float# -> Float#) -> [String]
ff_f occ f =
  [row occ [argF a, argF b] [showF (f x y)] | (a@(F# x), b@(F# y)) <- pairs floats2]

ff_i :: String -> (Float# -> Float# -> Int#) -> [String]
ff_i occ f =
  [row occ [argF a, argF b] [showI (f x y)] | (a@(F# x), b@(F# y)) <- pairs floats2]

f_f :: String -> (Float# -> Float#) -> [String]
f_f occ f = [row occ [argF a] [showF (f x)] | a@(F# x) <- floats]

doubleRows :: [String]
doubleRows =
  concat
    [ dd_i "==##" (==##)
    , dd_i "/=##" (/=##)
    , dd_i "<##" (<##)
    , dd_i "<=##" (<=##)
    , dd_i ">##" (>##)
    , dd_i ">=##" (>=##)
    , dd_d "+##" (+##)
    , dd_d "-##" (-##)
    , dd_d "*##" (*##)
    , dd_d "/##" (/##)
    , d_d "negateDouble#" negateDouble#
    , d_d "fabsDouble#" fabsDouble#
    , d_d "sqrtDouble#" sqrtDouble#
    , [row "double2Int#" [argD a] [showI (double2Int# x)] | a@(D# x) <- toIntD]
    , [row "double2Float#" [argD a] [showF (double2Float# x)] | a@(D# x) <- toFloats]
    ]

floatRows :: [String]
floatRows =
  concat
    [ ff_i "eqFloat#" eqFloat#
    , ff_i "neFloat#" neFloat#
    , ff_i "ltFloat#" ltFloat#
    , ff_i "leFloat#" leFloat#
    , ff_i "gtFloat#" gtFloat#
    , ff_i "geFloat#" geFloat#
    , ff_f "plusFloat#" plusFloat#
    , ff_f "minusFloat#" minusFloat#
    , ff_f "timesFloat#" timesFloat#
    , ff_f "divideFloat#" divideFloat#
    , f_f "negateFloat#" negateFloat#
    , f_f "fabsFloat#" fabsFloat#
    , f_f "sqrtFloat#" sqrtFloat#
    , [row "float2Int#" [argF a] [showI (float2Int# x)] | a@(F# x) <- toIntF]
    , [row "float2Double#" [argF a] [showD (float2Double# x)] | a@(F# x) <- floats]
    ]

-- Conversions ----------------------------------------------------------

-- Ints and words that round twice if done naively (Note [Float#] in
-- primops-float.sls): x = 2^k + 2^(k-24) + 1 is just above a binary32
-- tie, but its double is the tie. Plus odd values above 2^53.
{-# NOINLINE convInts #-}
convInts :: [Int]
convInts =
  ints
    ++ [ p 24 + 1, p 24 + 3, p 53 + 3, p 55 + p 31 + 1, negate (p 55 + p 31 + 1)
       , p 60 + p 36 + 1, negate (p 60 + p 36 + 1), p 62 + p 38 + 1, p 60 + p 36
       , p 60 + p 37 ]

{-# NOINLINE convWords #-}
convWords :: [Word]
convWords =
  wordList
    ++ [ pw 24 + 1, pw 53 + 3, pw 55 + pw 31 + 1, pw 60 + pw 36 + 1
       , pw 63 + pw 39 + 1, pw 63 + pw 39, maxBound - pw 39 ]

convRows :: [String]
convRows =
  concat
    [ [row "int2Double#" [show a] [showD (int2Double# x)] | a@(I# x) <- convInts]
    , [row "int2Float#" [show a] [showF (int2Float# x)] | a@(I# x) <- convInts]
    , [row "word2Double#" [show a] [showD (word2Double# x)] | a@(W# x) <- convWords]
    , [row "word2Float#" [show a] [showF (word2Float# x)] | a@(W# x) <- convWords]
    ]

-- Float and Double math ------------------------------------------------

-- The RTS entries base calls by ccall. Their lines have rts:NAME as
-- the occ.

-- Rounds to an integer, ties to even (ghc-internal's cbits).
foreign import ccall unsafe "rintDouble" c_rintDouble :: Double -> Double

-- The same for Float.
foreign import ccall unsafe "rintFloat" c_rintFloat :: Float -> Float

-- j * 2^e, as a Double (rts/StgPrimFloat.c).
foreign import ccall unsafe "__int_encodeDouble"
  c_intEncodeDouble :: Int -> Int -> Double

-- The same for a Word mantissa.
foreign import ccall unsafe "__word_encodeDouble"
  c_wordEncodeDouble :: Word -> Int -> Double

-- Inputs for the transcendentals: the edges of the domains of asin,
-- acos, atanh, acosh and log1p (+-1, below -1), exp overflow and
-- underflow, small x for expm1 and log1p, big x for the argument
-- reduction.
{-# NOINLINE transD #-}
transD :: [Double]
transD =
  doubles
    ++ [ 2, -2, 3, 10, -10, 20, 709.78, 709.79, 710, -708, -745.1, -745.2, 1e-5
       , -1e-5, 1e-20, 1e-300, 0.999, -0.999, 1 - 1 / pd 53, 1 + 1 / pd 52
       , negate (1 - 1 / pd 53), pi, pi / 2, 100, 1e5, 1e22 ]

-- The same for Float#, at Float's edges.
{-# NOINLINE transF #-}
transF :: [Float]
transF =
  floats
    ++ [ 2, -2, 3, 10, -10, 20, 88, 88.7, 89, -87, -103, -104, 1e-5, -1e-5, 1e-20
       , 0.999, -0.999, 0.9999999, 1.0000001, 3.1415927, 1.5707964, 100, 1e5, 1e30
       , -0.99999994 ]

-- pow's special cases: (-1, +-inf), (-0, -3), (nan, 0), (1, nan),
-- (-2, 1/3), and overflow and underflow.
{-# NOINLINE powD #-}
powD :: [Double]
powD =
  [ 0, negate 0, 1, -1, 2, -2, 0.5, 3, -3, 1 / 3, 10, inf, negate inf, nan, 1e308
  , 5e-324, 1.1, 0.7, 25, -0.5 ]

-- The same for powerFloat#.
{-# NOINLINE powF #-}
powF :: [Float]
powF =
  [ 0, negate 0, 1, -1, 2, -2, 0.5, 3, -3, 1 / 3, 10, infF, negate infF, nanF
  , 3.4028235e38, 1.4e-45, 1.1, 0.7, 25, -0.5 ]

-- Denormals, the largest fraction, a NaN payload and a signalling
-- NaN (a double sNaN keeps its bits on our side).
{-# NOINLINE decodeD #-}
decodeD :: [Double]
decodeD =
  doubles
    ++ [ -5e-324 ]
    ++ map castWord64ToDouble
         [0x000fffffffffffff, 0x0008000000000000, 0x7ff8000000000001, 0xfff0000000000001]

-- No float sNaN: it turns quiet on our side, even as an arg (Note
-- [Undefined float primops] in primops-float.sls).
{-# NOINLINE decodeF #-}
decodeF :: [Float]
decodeF = floats ++ [-1.4e-45] ++ map castWord32ToFloat [0x007fffff, 0x7fc00001]

-- Word64s for castWord64ToDouble#: inf, -0.0, the smallest denormal
-- and a NaN payload.
{-# NOINLINE castW64s #-}
castW64s :: [Word64]
castW64s =
  words64
    ++ [0x7ff0000000000000, 0x8000000000000000, 0x0000000000000001, 0x7ff8000000000001]

-- Is w the bits of a binary32 signalling NaN?
isSNaN32 :: Word32 -> Bool
isSNaN32 w =
  w .&. 0x7f800000 == 0x7f800000 && w .&. 0x007fffff /= 0 && w .&. 0x00400000 == 0

{-# NOINLINE castW32s #-}
castW32s :: [Word32]
castW32s =
  filter (not . isSNaN32)
    (map fromIntegral word32s ++ [0x7f800000, 0x80000000, 1, 0x7fc00001])

-- fma: every triple of a few values (signed zeros, inf, NaN, a
-- denormal), plus cancellations, underflow to a signed zero, overflow
-- against -inf, and a sum that rounds twice through double.
fmaVals :: [Double]
fmaVals = [0, negate 0, 1, -1, 0.1, 3, inf, nan, 5e-324]

{-# NOINLINE fmaD #-}
fmaD :: [(Double, Double, Double)]
fmaD =
  [(x, y, z) | x <- fmaVals, y <- fmaVals, z <- fmaVals]
    ++ [ (1 + 1 / pd 52, 1 - 1 / pd 52, -1), (1 / pd 600, 1 / pd 600, 0)
       , (negate (1 / pd 600), 1 / pd 600, 0), (1e300, 1e300, negate inf)
       , (1e308, 10, negate inf), (0.1, 10, -1), (1 / pd 537, 1 / pd 537, 5e-324) ]

-- fmaVals as Floats.
fmaValsF :: [Float]
fmaValsF = [0, negate 0, 1, -1, 0.1, 3, infF, nanF, 1.4e-45]

-- The same for Float#, with a sum that rounds twice through double.
{-# NOINLINE fmaF #-}
fmaF :: [(Float, Float, Float)]
fmaF =
  [(x, y, z) | x <- fmaValsF, y <- fmaValsF, z <- fmaValsF]
    ++ [ (1 + 1 / pf 23, 1 - 1 / pf 23, -1), (1 + 1 / pf 12, 1 + 1 / pf 12, 1 / pf 50)
       , (3e38, 10, negate infF), (0.1, 10, -1) ]

-- rint: ties go to even, |x| <= 0.5 gives +0.0.
{-# NOINLINE rintD #-}
rintD :: [Double]
rintD =
  doubles
    ++ [ 0.49999999999999994, -0.3, -0.5, -0.7, 3.5, -2.5, pd 52 - 0.5
       , negate (pd 52 - 0.5), pd 52 + 1 ]

-- The same for rintFloat.
{-# NOINLINE rintF #-}
rintF :: [Float]
rintF = floats ++ [-0.3, -0.7, -2.5, pf 23 - 0.5]

-- encode: exponents at the edges of the double range and past a C
-- int, mantissas that round when made a double.
encodeEs :: [Int]
encodeEs =
  [ 0, 1, -1, 52, -52, 1023, 1024, 2000, -1074, -1075, -1076, -1100, -1130, maxBound
  , minBound ]

-- The Int mantissas for __int_encodeDouble.
{-# NOINLINE encodeJs #-}
encodeJs :: [Int]
encodeJs = ints ++ [p 53 + 1, p 62 + p 9 + 1]

-- The Word mantissas for __word_encodeDouble.
{-# NOINLINE encodeWs #-}
encodeWs :: [Word]
encodeWs = wordList ++ [pw 63 + pw 10 + 1]

-- A unary Double# op on an explicit list.
d_d' :: String -> (Double# -> Double#) -> [Double] -> [String]
d_d' occ f xs = [row occ [argD a] [showD (f x)] | a@(D# x) <- xs]

-- A unary Float# op on an explicit list.
f_f' :: String -> (Float# -> Float#) -> [Float] -> [String]
f_f' occ f xs = [row occ [argF a] [showF (f x)] | a@(F# x) <- xs]

-- An fma op of Double#, on fmaD.
ddd_d :: String -> (Double# -> Double# -> Double# -> Double#) -> [String]
ddd_d occ f =
  [ row occ [argD a, argD b, argD c] [showD (f x y z)]
  | (a@(D# x), b@(D# y), c@(D# z)) <- fmaD ]

-- An fma op of Float#, on fmaF.
fff_f :: String -> (Float# -> Float# -> Float# -> Float#) -> [String]
fff_f occ f =
  [ row occ [argF a, argF b, argF c] [showF (f x y z)]
  | (a@(F# x), b@(F# y), c@(F# z)) <- fmaF ]

-- The transcendentals, pow, min/max, decode, casts, fma and the
-- float RTS entries.
floatMathRows :: [String]
floatMathRows =
  concat
    [ d_d' "expDouble#" expDouble# transD
    , d_d' "logDouble#" logDouble# transD
    , d_d' "sinDouble#" sinDouble# transD
    , d_d' "cosDouble#" cosDouble# transD
    , d_d' "tanDouble#" tanDouble# transD
    , d_d' "asinDouble#" asinDouble# transD
    , d_d' "acosDouble#" acosDouble# transD
    , d_d' "atanDouble#" atanDouble# transD
    , d_d' "sinhDouble#" sinhDouble# transD
    , d_d' "coshDouble#" coshDouble# transD
    , d_d' "tanhDouble#" tanhDouble# transD
    , d_d' "asinhDouble#" asinhDouble# transD
    , d_d' "acoshDouble#" acoshDouble# transD
    , d_d' "atanhDouble#" atanhDouble# transD
    , d_d' "expm1Double#" expm1Double# transD
    , d_d' "log1pDouble#" log1pDouble# transD
    , [ row "**##" [argD a, argD b] [showD (x **## y)]
      | (a@(D# x), b@(D# y)) <- pairs powD ]
    -- The Float# libm ops are compared within 1 ulp (Note [Float#] in
    -- primops-float.sls).
    , f_f' "expFloat#" expFloat# transF
    , f_f' "logFloat#" logFloat# transF
    , f_f' "sinFloat#" sinFloat# transF
    , f_f' "cosFloat#" cosFloat# transF
    , f_f' "tanFloat#" tanFloat# transF
    , f_f' "asinFloat#" asinFloat# transF
    , f_f' "acosFloat#" acosFloat# transF
    , f_f' "atanFloat#" atanFloat# transF
    , f_f' "sinhFloat#" sinhFloat# transF
    , f_f' "coshFloat#" coshFloat# transF
    , f_f' "tanhFloat#" tanhFloat# transF
    , f_f' "asinhFloat#" asinhFloat# transF
    , f_f' "acoshFloat#" acoshFloat# transF
    , f_f' "atanhFloat#" atanhFloat# transF
    , f_f' "expm1Float#" expm1Float# transF
    , f_f' "log1pFloat#" log1pFloat# transF
    , [ row "powerFloat#" [argF a, argF b] [showF (powerFloat# x y)]
      | (a@(F# x), b@(F# y)) <- pairs powF ]
    , dd_d "minDouble#" minDouble#
    , dd_d "maxDouble#" maxDouble#
    , ff_f "minFloat#" minFloat#
    , ff_f "maxFloat#" maxFloat#
    -- decodeDouble_2Int# of +-0.0 leaves the sign word unset: no zeros
    -- (Note [Undefined float primops]).
    , [ case decodeDouble_2Int# x of
          (# s, h, l, e #) ->
            row "decodeDouble_2Int#" [argD a] [showI s, showW h, showW l, showI e]
      | a@(D# x) <- filter (/= 0) decodeD ]
    , [ case decodeDouble_Int64# x of
          (# m, e #) -> row "decodeDouble_Int64#" [argD a] [showJ m, showI e]
      | a@(D# x) <- decodeD ]
    , [ case decodeFloat_Int# x of
          (# m, e #) -> row "decodeFloat_Int#" [argF a] [showI m, showI e]
      | a@(F# x) <- decodeF ]
    , [ row "castDoubleToWord64#" [argD a] [showV (castDoubleToWord64# x)]
      | a@(D# x) <- decodeD ]
    , [ row "castWord64ToDouble#" [show a] [showD (castWord64ToDouble# x)]
      | a@(W64# x) <- castW64s ]
    , [ row "castFloatToWord32#" [argF a] [show (W32# (castFloatToWord32# x))]
      | a@(F# x) <- decodeF ]
    , [ row "castWord32ToFloat#" [show a] [showF (castWord32ToFloat# x)]
      | a@(W32# x) <- castW32s ]
    , ddd_d "fmaddDouble#" fmaddDouble#
    , ddd_d "fmsubDouble#" fmsubDouble#
    , ddd_d "fnmaddDouble#" fnmaddDouble#
    , ddd_d "fnmsubDouble#" fnmsubDouble#
    , fff_f "fmaddFloat#" fmaddFloat#
    , fff_f "fmsubFloat#" fmsubFloat#
    , fff_f "fnmaddFloat#" fnmaddFloat#
    , fff_f "fnmsubFloat#" fnmsubFloat#
    , [row "rts:rintDouble" [argD a] [showD' (c_rintDouble a)] | a <- rintD]
    , [row "rts:rintFloat" [argF a] [showF' (c_rintFloat a)] | a <- rintF]
    , [ row "rts:__int_encodeDouble" [show j, show e] [showD' (c_intEncodeDouble j e)]
      | j <- encodeJs, e <- encodeEs ]
    , [ row "rts:__word_encodeDouble" [show w, show e] [showD' (c_wordEncodeDouble w e)]
      | w <- encodeWs, e <- encodeEs ]
    ]
  where
    showD' (D# x) = showD x
    showF' (F# x) = showF x

-- Addr# arithmetic -----------------------------------------------------

-- An Addr# token is its value as a Word#.
showA :: Addr# -> String
showA a = show (W# (int2Word# (addr2Int# a)))

toAddr :: Word# -> Addr#
toAddr w = int2Addr# (word2Int# w)

{-# NOINLINE addrs #-}
addrs :: [Word]
addrs =
  [ 0, 1, 7, 255, pw 32, pw 47, pw 63 - 1, pw 63, pw 63 + 1, maxBound - 1
  , maxBound ]

aa_i :: String -> (Addr# -> Addr# -> Int#) -> [String]
aa_i occ f =
  [ row occ [show a, show b] [showI (f (toAddr x) (toAddr y))]
  | (a@(W# x), b@(W# y)) <- pairs addrs ]

addrRows :: [String]
addrRows =
  concat
    [ [ row "plusAddr#" [show a, show i] [showA (plusAddr# (toAddr x) j)]
      | a@(W# x) <- addrs, i@(I# j) <- ints2 ]
    , aa_i "minusAddr#" minusAddr#
    , [ row "remAddr#" [show a, show i] [showI (remAddr# (toAddr x) j)]
      | a@(W# x) <- addrs, i@(I# j) <- ints2, i /= 0 ]
    , [row "addr2Int#" [show a] [showI (addr2Int# (toAddr x))] | a@(W# x) <- addrs]
    , [row "int2Addr#" [show i] [showA (int2Addr# j)] | i@(I# j) <- ints]
    , aa_i "gtAddr#" gtAddr#
    , aa_i "geAddr#" geAddr#
    , aa_i "eqAddr#" eqAddr#
    , aa_i "neAddr#" neAddr#
    , aa_i "ltAddr#" ltAddr#
    , aa_i "leAddr#" leAddr#
    ]

-- Memory ---------------------------------------------------------------

-- P, 32 bytes: 00 01 7f 80 ff, the sign bit at each width, 'A' and a
-- Latin-1 byte, 1.5 as a double at offset 8 and as a float at 16,
-- Int32 minBound at 20, Int64 maxBound at 24 (little endian). As a
-- literal it has a trailing NUL at 32.
patternPtr :: Ptr Word8
patternPtr =
  Ptr "\x00\x01\x7f\x80\xff\xfe\x41\xe9\x00\x00\x00\x00\x00\x00\xf8\x3f\
      \\x00\x00\xc0\x3f\x00\x00\x00\x80\xff\xff\xff\xff\xff\xff\xff\x7f"#

hexBytes :: [Word8] -> String
hexBytes = concatMap (hexN 2)

data MBA = MBA (MutableByteArray# RealWorld)

data A = A Addr#

data SP = SP (StablePtr# ())

-- A run on fresh buffers: the op's result tokens, and the x: tokens
-- of the buffers in arg order.
type Run = IO ([String], [String])

-- The end of a run: result tokens r, no buffer of its own.
done :: [String] -> Run
done r = return (r, [])

-- The tokens of a run: the results, then the x: tokens.
flat :: Run -> IO [String]
flat m = do
  (r, xs) <- m
  return (r ++ xs)

-- Runs k on the address of a fresh pinned copy of pat. Puts x:HEX,
-- the buffer after, in front of k's x: tokens, so they come in arg
-- order when calls nest. k must evaluate what it reads before it
-- returns: the buffer is freed after.
withAddr :: [Word8] -> (Addr# -> Run) -> Run
withAddr pat k =
  allocaBytes 32 $ \buf@(Ptr a) -> do
    pokeArray buf pat
    (r, xs) <- k a
    bs <- peekArray 32 buf
    return (r, ("x:" ++ hexBytes bs) : xs)

-- The same with a fresh MutableByteArray# copy of pat.
withMba :: [Word8] -> (MutableByteArray# RealWorld -> Run) -> Run
withMba pat k = do
  MBA m <- IO (\s -> case newByteArray# 32# s of (# s1, m0 #) -> (# s1, MBA m0 #))
  mapM_ (\(I# i, W8# w) -> IO (\s -> (# writeWord8Array# m i w s, () #))) (zip [0 ..] pat)
  (r, xs) <- k m
  bs <- forM [0 .. 31] $ \(I# i) ->
    IO (\s -> case readWord8Array# m i s of (# s1, w #) -> (# s1, W8# w #))
  return (r, ("x:" ++ hexBytes bs) : xs)

-- One fresh pinned copy of pat: k's tokens, then x:HEX.
withA :: [Word8] -> (Addr# -> IO [String]) -> IO [String]
withA pat k = flat (withAddr pat (\a -> k a >>= done))

-- One fresh MutableByteArray# copy of pat: k's tokens, then x:HEX.
withB :: [Word8] -> (MutableByteArray# RealWorld -> IO [String]) -> IO [String]
withB pat k = flat (withMba pat (\m -> k m >>= done))

-- Runs k on the array frozen (the same memory).
frozen :: MutableByteArray# RealWorld -> (ByteArray# -> IO a) -> IO a
frozen m k =
  IO (\s -> case unsafeFreezeByteArray# m s of (# s1, b #) -> case k b of IO f -> f s1)

-- One element type T: its name in the occs, its size, its tokens as
-- an arg and as a result, the values to write, and its six ops.
data Elem = forall b. Elem
  String Int (b -> String) (b -> String) [b]
  (Addr# -> Int# -> b)
  (Addr# -> Int# -> IO b)
  (Addr# -> Int# -> b -> IO ())
  (ByteArray# -> Int# -> b)
  (MutableByteArray# RealWorld -> Int# -> IO b)
  (MutableByteArray# RealWorld -> Int# -> b -> IO ())

elems :: [Elem]
elems =
  [ Elem "Char" 1 showC showC [C# (chr# 0#), 'A', '\xff', '\x141']
      (\a i -> C# (indexCharOffAddr# a i))
      (\a i -> IO (\s -> case readCharOffAddr# a i s of (# s1, x #) -> (# s1, C# x #)))
      (\a i (C# x) -> IO (\s -> (# writeCharOffAddr# a i x s, () #)))
      (\b i -> C# (indexCharArray# b i))
      (\b i -> IO (\s -> case readCharArray# b i s of (# s1, x #) -> (# s1, C# x #)))
      (\b i (C# x) -> IO (\s -> (# writeCharArray# b i x s, () #)))
  , Elem "WideChar" 4 showC showC [C# (chr# 0#), 'A', '\xd800', '\x10ffff']
      (\a i -> C# (indexWideCharOffAddr# a i))
      (\a i -> IO (\s -> case readWideCharOffAddr# a i s of (# s1, x #) -> (# s1, C# x #)))
      (\a i (C# x) -> IO (\s -> (# writeWideCharOffAddr# a i x s, () #)))
      (\b i -> C# (indexWideCharArray# b i))
      (\b i -> IO (\s -> case readWideCharArray# b i s of (# s1, x #) -> (# s1, C# x #)))
      (\b i (C# x) -> IO (\s -> (# writeWideCharArray# b i x s, () #)))
  , Elem "Int" 8 show show [minBound, -1, 0, maxBound, 0x123456789abcdef :: Int]
      (\a i -> I# (indexIntOffAddr# a i))
      (\a i -> IO (\s -> case readIntOffAddr# a i s of (# s1, x #) -> (# s1, I# x #)))
      (\a i (I# x) -> IO (\s -> (# writeIntOffAddr# a i x s, () #)))
      (\b i -> I# (indexIntArray# b i))
      (\b i -> IO (\s -> case readIntArray# b i s of (# s1, x #) -> (# s1, I# x #)))
      (\b i (I# x) -> IO (\s -> (# writeIntArray# b i x s, () #)))
  , Elem "Word" 8 show show [0, 1, pw 63, maxBound]
      (\a i -> W# (indexWordOffAddr# a i))
      (\a i -> IO (\s -> case readWordOffAddr# a i s of (# s1, x #) -> (# s1, W# x #)))
      (\a i (W# x) -> IO (\s -> (# writeWordOffAddr# a i x s, () #)))
      (\b i -> W# (indexWordArray# b i))
      (\b i -> IO (\s -> case readWordArray# b i s of (# s1, x #) -> (# s1, W# x #)))
      (\b i (W# x) -> IO (\s -> (# writeWordArray# b i x s, () #)))
  , Elem "Addr" 8 showAB showAB
      [A nullAddr#, A (int2Addr# -1#), A (int2Addr# 0x123456789abcdef#)]
      (\a i -> A (indexAddrOffAddr# a i))
      (\a i -> IO (\s -> case readAddrOffAddr# a i s of (# s1, x #) -> (# s1, A x #)))
      (\a i (A x) -> IO (\s -> (# writeAddrOffAddr# a i x s, () #)))
      (\b i -> A (indexAddrArray# b i))
      (\b i -> IO (\s -> case readAddrArray# b i s of (# s1, x #) -> (# s1, A x #)))
      (\b i (A x) -> IO (\s -> (# writeAddrArray# b i x s, () #)))
  , Elem "StablePtr" 8 showSP showSP
      [ SP (unsafeCoerceAddr nullAddr#), SP (unsafeCoerceAddr (int2Addr# 1#))
      , SP (unsafeCoerceAddr (int2Addr# -1#)) ]
      (\a i -> SP (indexStablePtrOffAddr# a i))
      (\a i -> IO (\s -> case readStablePtrOffAddr# a i s of (# s1, x #) -> (# s1, SP x #)))
      (\a i (SP x) -> IO (\s -> (# writeStablePtrOffAddr# a i x s, () #)))
      (\b i -> SP (indexStablePtrArray# b i))
      (\b i -> IO (\s -> case readStablePtrArray# b i s of (# s1, x #) -> (# s1, SP x #)))
      (\b i (SP x) -> IO (\s -> (# writeStablePtrArray# b i x s, () #)))
  , Elem "Float" 4 argF (\(F# x) -> showF x)
      [0, negate 0, 1.5, negate infF, 1.4e-45, 3.4028235e38]
      (\a i -> F# (indexFloatOffAddr# a i))
      (\a i -> IO (\s -> case readFloatOffAddr# a i s of (# s1, x #) -> (# s1, F# x #)))
      (\a i (F# x) -> IO (\s -> (# writeFloatOffAddr# a i x s, () #)))
      (\b i -> F# (indexFloatArray# b i))
      (\b i -> IO (\s -> case readFloatArray# b i s of (# s1, x #) -> (# s1, F# x #)))
      (\b i (F# x) -> IO (\s -> (# writeFloatArray# b i x s, () #)))
  , Elem "Double" 8 argD (\(D# x) -> showD x)
      [0, negate 0, 1.5, inf, 5e-324, -1.7976931348623157e308]
      (\a i -> D# (indexDoubleOffAddr# a i))
      (\a i -> IO (\s -> case readDoubleOffAddr# a i s of (# s1, x #) -> (# s1, D# x #)))
      (\a i (D# x) -> IO (\s -> (# writeDoubleOffAddr# a i x s, () #)))
      (\b i -> D# (indexDoubleArray# b i))
      (\b i -> IO (\s -> case readDoubleArray# b i s of (# s1, x #) -> (# s1, D# x #)))
      (\b i (D# x) -> IO (\s -> (# writeDoubleArray# b i x s, () #)))
  , Elem "Int8" 1 show show [minBound, -1, 0, maxBound :: Int8]
      (\a i -> I8# (indexInt8OffAddr# a i))
      (\a i -> IO (\s -> case readInt8OffAddr# a i s of (# s1, x #) -> (# s1, I8# x #)))
      (\a i (I8# x) -> IO (\s -> (# writeInt8OffAddr# a i x s, () #)))
      (\b i -> I8# (indexInt8Array# b i))
      (\b i -> IO (\s -> case readInt8Array# b i s of (# s1, x #) -> (# s1, I8# x #)))
      (\b i (I8# x) -> IO (\s -> (# writeInt8Array# b i x s, () #)))
  , Elem "Word8" 1 show show [0, 1, 128, maxBound :: Word8]
      (\a i -> W8# (indexWord8OffAddr# a i))
      (\a i -> IO (\s -> case readWord8OffAddr# a i s of (# s1, x #) -> (# s1, W8# x #)))
      (\a i (W8# x) -> IO (\s -> (# writeWord8OffAddr# a i x s, () #)))
      (\b i -> W8# (indexWord8Array# b i))
      (\b i -> IO (\s -> case readWord8Array# b i s of (# s1, x #) -> (# s1, W8# x #)))
      (\b i (W8# x) -> IO (\s -> (# writeWord8Array# b i x s, () #)))
  , Elem "Int16" 2 show show [minBound, -1, 1, maxBound :: Int16]
      (\a i -> I16# (indexInt16OffAddr# a i))
      (\a i -> IO (\s -> case readInt16OffAddr# a i s of (# s1, x #) -> (# s1, I16# x #)))
      (\a i (I16# x) -> IO (\s -> (# writeInt16OffAddr# a i x s, () #)))
      (\b i -> I16# (indexInt16Array# b i))
      (\b i -> IO (\s -> case readInt16Array# b i s of (# s1, x #) -> (# s1, I16# x #)))
      (\b i (I16# x) -> IO (\s -> (# writeInt16Array# b i x s, () #)))
  , Elem "Word16" 2 show show [0, 0x1234, 0x8000, maxBound :: Word16]
      (\a i -> W16# (indexWord16OffAddr# a i))
      (\a i -> IO (\s -> case readWord16OffAddr# a i s of (# s1, x #) -> (# s1, W16# x #)))
      (\a i (W16# x) -> IO (\s -> (# writeWord16OffAddr# a i x s, () #)))
      (\b i -> W16# (indexWord16Array# b i))
      (\b i -> IO (\s -> case readWord16Array# b i s of (# s1, x #) -> (# s1, W16# x #)))
      (\b i (W16# x) -> IO (\s -> (# writeWord16Array# b i x s, () #)))
  , Elem "Int32" 4 show show [minBound, -1, 1, maxBound :: Int32]
      (\a i -> I32# (indexInt32OffAddr# a i))
      (\a i -> IO (\s -> case readInt32OffAddr# a i s of (# s1, x #) -> (# s1, I32# x #)))
      (\a i (I32# x) -> IO (\s -> (# writeInt32OffAddr# a i x s, () #)))
      (\b i -> I32# (indexInt32Array# b i))
      (\b i -> IO (\s -> case readInt32Array# b i s of (# s1, x #) -> (# s1, I32# x #)))
      (\b i (I32# x) -> IO (\s -> (# writeInt32Array# b i x s, () #)))
  , Elem "Word32" 4 show show [0, 0x12345678, 0x80000000, maxBound :: Word32]
      (\a i -> W32# (indexWord32OffAddr# a i))
      (\a i -> IO (\s -> case readWord32OffAddr# a i s of (# s1, x #) -> (# s1, W32# x #)))
      (\a i (W32# x) -> IO (\s -> (# writeWord32OffAddr# a i x s, () #)))
      (\b i -> W32# (indexWord32Array# b i))
      (\b i -> IO (\s -> case readWord32Array# b i s of (# s1, x #) -> (# s1, W32# x #)))
      (\b i (W32# x) -> IO (\s -> (# writeWord32Array# b i x s, () #)))
  , Elem "Int64" 8 show show [minBound, -1, 0, maxBound, 0x123456789abcdef :: Int64]
      (\a i -> I64# (indexInt64OffAddr# a i))
      (\a i -> IO (\s -> case readInt64OffAddr# a i s of (# s1, x #) -> (# s1, I64# x #)))
      (\a i (I64# x) -> IO (\s -> (# writeInt64OffAddr# a i x s, () #)))
      (\b i -> I64# (indexInt64Array# b i))
      (\b i -> IO (\s -> case readInt64Array# b i s of (# s1, x #) -> (# s1, I64# x #)))
      (\b i (I64# x) -> IO (\s -> (# writeInt64Array# b i x s, () #)))
  , Elem "Word64" 8 show show [0, 1, 2 ^ (63 :: Int), maxBound :: Word64]
      (\a i -> W64# (indexWord64OffAddr# a i))
      (\a i -> IO (\s -> case readWord64OffAddr# a i s of (# s1, x #) -> (# s1, W64# x #)))
      (\a i (W64# x) -> IO (\s -> (# writeWord64OffAddr# a i x s, () #)))
      (\b i -> W64# (indexWord64Array# b i))
      (\b i -> IO (\s -> case readWord64Array# b i s of (# s1, x #) -> (# s1, W64# x #)))
      (\b i (W64# x) -> IO (\s -> (# writeWord64Array# b i x s, () #)))
  ]

-- Show helpers for the Elem tables.
showC :: Char -> String
showC c = show (ord c)

showAB :: A -> String
showAB (A x) = showA x

showSP :: SP -> String
showSP (SP x) = showA (unsafeCoerceAddr x)

-- The same types for the Word8As ops: a byte offset, no alignment.
-- Int8 and Word8 have none. The values are the aligned ones.
unalignedElems :: [Elem]
unalignedElems =
  [ Elem "Char" 1 showC showC [C# (chr# 0#), 'A', '\xff', '\x141']
      (\a i -> C# (indexWord8OffAddrAsChar# a i))
      (\a i -> IO (\s -> case readWord8OffAddrAsChar# a i s of
          (# s1, x #) -> (# s1, C# x #)))
      (\a i (C# x) -> IO (\s -> (# writeWord8OffAddrAsChar# a i x s, () #)))
      (\b i -> C# (indexWord8ArrayAsChar# b i))
      (\b i -> IO (\s -> case readWord8ArrayAsChar# b i s of
          (# s1, x #) -> (# s1, C# x #)))
      (\b i (C# x) -> IO (\s -> (# writeWord8ArrayAsChar# b i x s, () #)))
  , Elem "WideChar" 4 showC showC [C# (chr# 0#), 'A', '\xd800', '\x10ffff']
      (\a i -> C# (indexWord8OffAddrAsWideChar# a i))
      (\a i -> IO (\s -> case readWord8OffAddrAsWideChar# a i s of
          (# s1, x #) -> (# s1, C# x #)))
      (\a i (C# x) -> IO (\s -> (# writeWord8OffAddrAsWideChar# a i x s, () #)))
      (\b i -> C# (indexWord8ArrayAsWideChar# b i))
      (\b i -> IO (\s -> case readWord8ArrayAsWideChar# b i s of
          (# s1, x #) -> (# s1, C# x #)))
      (\b i (C# x) -> IO (\s -> (# writeWord8ArrayAsWideChar# b i x s, () #)))
  , Elem "Int" 8 show show [minBound, -1, 0, maxBound, 0x123456789abcdef :: Int]
      (\a i -> I# (indexWord8OffAddrAsInt# a i))
      (\a i -> IO (\s -> case readWord8OffAddrAsInt# a i s of
          (# s1, x #) -> (# s1, I# x #)))
      (\a i (I# x) -> IO (\s -> (# writeWord8OffAddrAsInt# a i x s, () #)))
      (\b i -> I# (indexWord8ArrayAsInt# b i))
      (\b i -> IO (\s -> case readWord8ArrayAsInt# b i s of
          (# s1, x #) -> (# s1, I# x #)))
      (\b i (I# x) -> IO (\s -> (# writeWord8ArrayAsInt# b i x s, () #)))
  , Elem "Word" 8 show show [0, 1, pw 63, maxBound]
      (\a i -> W# (indexWord8OffAddrAsWord# a i))
      (\a i -> IO (\s -> case readWord8OffAddrAsWord# a i s of
          (# s1, x #) -> (# s1, W# x #)))
      (\a i (W# x) -> IO (\s -> (# writeWord8OffAddrAsWord# a i x s, () #)))
      (\b i -> W# (indexWord8ArrayAsWord# b i))
      (\b i -> IO (\s -> case readWord8ArrayAsWord# b i s of
          (# s1, x #) -> (# s1, W# x #)))
      (\b i (W# x) -> IO (\s -> (# writeWord8ArrayAsWord# b i x s, () #)))
  , Elem "Addr" 8 showAB showAB
      [A nullAddr#, A (int2Addr# -1#), A (int2Addr# 0x123456789abcdef#)]
      (\a i -> A (indexWord8OffAddrAsAddr# a i))
      (\a i -> IO (\s -> case readWord8OffAddrAsAddr# a i s of
          (# s1, x #) -> (# s1, A x #)))
      (\a i (A x) -> IO (\s -> (# writeWord8OffAddrAsAddr# a i x s, () #)))
      (\b i -> A (indexWord8ArrayAsAddr# b i))
      (\b i -> IO (\s -> case readWord8ArrayAsAddr# b i s of
          (# s1, x #) -> (# s1, A x #)))
      (\b i (A x) -> IO (\s -> (# writeWord8ArrayAsAddr# b i x s, () #)))
  , Elem "StablePtr" 8 showSP showSP
      [ SP (unsafeCoerceAddr nullAddr#), SP (unsafeCoerceAddr (int2Addr# 1#))
      , SP (unsafeCoerceAddr (int2Addr# -1#)) ]
      (\a i -> SP (indexWord8OffAddrAsStablePtr# a i))
      (\a i -> IO (\s -> case readWord8OffAddrAsStablePtr# a i s of
          (# s1, x #) -> (# s1, SP x #)))
      (\a i (SP x) -> IO (\s -> (# writeWord8OffAddrAsStablePtr# a i x s, () #)))
      (\b i -> SP (indexWord8ArrayAsStablePtr# b i))
      (\b i -> IO (\s -> case readWord8ArrayAsStablePtr# b i s of
          (# s1, x #) -> (# s1, SP x #)))
      (\b i (SP x) -> IO (\s -> (# writeWord8ArrayAsStablePtr# b i x s, () #)))
  , Elem "Float" 4 argF (\(F# x) -> showF x)
      [0, negate 0, 1.5, negate infF, 1.4e-45, 3.4028235e38]
      (\a i -> F# (indexWord8OffAddrAsFloat# a i))
      (\a i -> IO (\s -> case readWord8OffAddrAsFloat# a i s of
          (# s1, x #) -> (# s1, F# x #)))
      (\a i (F# x) -> IO (\s -> (# writeWord8OffAddrAsFloat# a i x s, () #)))
      (\b i -> F# (indexWord8ArrayAsFloat# b i))
      (\b i -> IO (\s -> case readWord8ArrayAsFloat# b i s of
          (# s1, x #) -> (# s1, F# x #)))
      (\b i (F# x) -> IO (\s -> (# writeWord8ArrayAsFloat# b i x s, () #)))
  , Elem "Double" 8 argD (\(D# x) -> showD x)
      [0, negate 0, 1.5, inf, 5e-324, -1.7976931348623157e308]
      (\a i -> D# (indexWord8OffAddrAsDouble# a i))
      (\a i -> IO (\s -> case readWord8OffAddrAsDouble# a i s of
          (# s1, x #) -> (# s1, D# x #)))
      (\a i (D# x) -> IO (\s -> (# writeWord8OffAddrAsDouble# a i x s, () #)))
      (\b i -> D# (indexWord8ArrayAsDouble# b i))
      (\b i -> IO (\s -> case readWord8ArrayAsDouble# b i s of
          (# s1, x #) -> (# s1, D# x #)))
      (\b i (D# x) -> IO (\s -> (# writeWord8ArrayAsDouble# b i x s, () #)))
  , Elem "Int16" 2 show show [minBound, -1, 1, maxBound :: Int16]
      (\a i -> I16# (indexWord8OffAddrAsInt16# a i))
      (\a i -> IO (\s -> case readWord8OffAddrAsInt16# a i s of
          (# s1, x #) -> (# s1, I16# x #)))
      (\a i (I16# x) -> IO (\s -> (# writeWord8OffAddrAsInt16# a i x s, () #)))
      (\b i -> I16# (indexWord8ArrayAsInt16# b i))
      (\b i -> IO (\s -> case readWord8ArrayAsInt16# b i s of
          (# s1, x #) -> (# s1, I16# x #)))
      (\b i (I16# x) -> IO (\s -> (# writeWord8ArrayAsInt16# b i x s, () #)))
  , Elem "Word16" 2 show show [0, 0x1234, 0x8000, maxBound :: Word16]
      (\a i -> W16# (indexWord8OffAddrAsWord16# a i))
      (\a i -> IO (\s -> case readWord8OffAddrAsWord16# a i s of
          (# s1, x #) -> (# s1, W16# x #)))
      (\a i (W16# x) -> IO (\s -> (# writeWord8OffAddrAsWord16# a i x s, () #)))
      (\b i -> W16# (indexWord8ArrayAsWord16# b i))
      (\b i -> IO (\s -> case readWord8ArrayAsWord16# b i s of
          (# s1, x #) -> (# s1, W16# x #)))
      (\b i (W16# x) -> IO (\s -> (# writeWord8ArrayAsWord16# b i x s, () #)))
  , Elem "Int32" 4 show show [minBound, -1, 1, maxBound :: Int32]
      (\a i -> I32# (indexWord8OffAddrAsInt32# a i))
      (\a i -> IO (\s -> case readWord8OffAddrAsInt32# a i s of
          (# s1, x #) -> (# s1, I32# x #)))
      (\a i (I32# x) -> IO (\s -> (# writeWord8OffAddrAsInt32# a i x s, () #)))
      (\b i -> I32# (indexWord8ArrayAsInt32# b i))
      (\b i -> IO (\s -> case readWord8ArrayAsInt32# b i s of
          (# s1, x #) -> (# s1, I32# x #)))
      (\b i (I32# x) -> IO (\s -> (# writeWord8ArrayAsInt32# b i x s, () #)))
  , Elem "Word32" 4 show show [0, 0x12345678, 0x80000000, maxBound :: Word32]
      (\a i -> W32# (indexWord8OffAddrAsWord32# a i))
      (\a i -> IO (\s -> case readWord8OffAddrAsWord32# a i s of
          (# s1, x #) -> (# s1, W32# x #)))
      (\a i (W32# x) -> IO (\s -> (# writeWord8OffAddrAsWord32# a i x s, () #)))
      (\b i -> W32# (indexWord8ArrayAsWord32# b i))
      (\b i -> IO (\s -> case readWord8ArrayAsWord32# b i s of
          (# s1, x #) -> (# s1, W32# x #)))
      (\b i (W32# x) -> IO (\s -> (# writeWord8ArrayAsWord32# b i x s, () #)))
  , Elem "Int64" 8 show show [minBound, -1, 0, maxBound, 0x123456789abcdef :: Int64]
      (\a i -> I64# (indexWord8OffAddrAsInt64# a i))
      (\a i -> IO (\s -> case readWord8OffAddrAsInt64# a i s of
          (# s1, x #) -> (# s1, I64# x #)))
      (\a i (I64# x) -> IO (\s -> (# writeWord8OffAddrAsInt64# a i x s, () #)))
      (\b i -> I64# (indexWord8ArrayAsInt64# b i))
      (\b i -> IO (\s -> case readWord8ArrayAsInt64# b i s of
          (# s1, x #) -> (# s1, I64# x #)))
      (\b i (I64# x) -> IO (\s -> (# writeWord8ArrayAsInt64# b i x s, () #)))
  , Elem "Word64" 8 show show [0, 1, 2 ^ (63 :: Int), maxBound :: Word64]
      (\a i -> W64# (indexWord8OffAddrAsWord64# a i))
      (\a i -> IO (\s -> case readWord8OffAddrAsWord64# a i s of
          (# s1, x #) -> (# s1, W64# x #)))
      (\a i (W64# x) -> IO (\s -> (# writeWord8OffAddrAsWord64# a i x s, () #)))
      (\b i -> W64# (indexWord8ArrayAsWord64# b i))
      (\b i -> IO (\s -> case readWord8ArrayAsWord64# b i s of
          (# s1, x #) -> (# s1, W64# x #)))
      (\b i (W64# x) -> IO (\s -> (# writeWord8ArrayAsWord64# b i x s, () #)))
  ]

-- How an Elem's ops are named in the occs and which offsets to try.
data Shape = Shape
  { offAddrOcc :: String -> String -> String   -- op, type
  , arrayOcc :: String -> String -> String
  , offsets :: Int -> [Int]                    -- from the size
  }

-- The element ops: the offset counts elements, so every index in
-- [0, 32/size).
aligned :: Shape
aligned = Shape
  { offAddrOcc = \op t -> op ++ t ++ "OffAddr#"
  , arrayOcc = \op t -> op ++ t ++ "Array#"
  , offsets = \size -> [0 .. 32 `div` size - 1]
  }

-- The Word8As ops: a byte offset. 1, 3, 5 and 7 are odd, and some
-- cross an 8-byte boundary; the last two are at the end of P.
unaligned :: Shape
unaligned = Shape
  { offAddrOcc = \op t -> op ++ "Word8OffAddrAs" ++ t ++ "#"
  , arrayOcc = \op t -> op ++ "Word8ArrayAs" ++ t ++ "#"
  , offsets = \size -> nub [1, 3, 5, 7, 31 - size, 32 - size]
  }

-- The lines of one element type T: index on L (and the NUL at 32 for
-- 1-byte types), index, read and write on A, the same on B. Every
-- offset of the shape, every write value at each.
elemRows :: Shape -> [Word8] -> Elem -> IO [String]
elemRows shape pat (Elem t size arg res vals idxA rdA wrA idxB rdB wrB) = do
  aIdx <- forM is $ \i@(I# j) ->
    row (offAddr "index") ["A", show i]
      <$> withA pat (\a -> do v <- evaluate (idxA a j); return [res v])
  aRd <- forM is $ \i@(I# j) ->
    row (offAddr "read") ["A", show i] <$> withA pat (\a -> do v <- rdA a j; return [res v])
  aWr <- forM writes $ \(i@(I# j), v) ->
    row (offAddr "write") ["A", show i, arg v] <$> withA pat (\a -> wrA a j v >> return ["_"])
  bIdx <- forM is $ \i@(I# j) ->
    row (array "index") ["B", show i]
      <$> withB pat (\m -> frozen m (\b -> do v <- evaluate (idxB b j); return [res v]))
  bRd <- forM is $ \i@(I# j) ->
    row (array "read") ["B", show i] <$> withB pat (\m -> do v <- rdB m j; return [res v])
  bWr <- forM writes $ \(i@(I# j), v) ->
    row (array "write") ["B", show i, arg v] <$> withB pat (\m -> wrB m j v >> return ["_"])
  return (onL ++ aIdx ++ aRd ++ aWr ++ bIdx ++ bRd ++ bWr)
  where
    is = offsets shape size
    lis = if size == 1 then is ++ [32] else is
    writes = [(i, v) | i <- is, v <- vals]
    offAddr op = offAddrOcc shape op t
    array op = arrayOcc shape op t
    onL =
      [ case patternPtr of Ptr a -> row (offAddr "index") ["L", show i] [res (idxA a j)]
      | i@(I# j) <- lis ]

-- The sizes of a B.
sizeRows :: [Word8] -> IO [String]
sizeRows pat = do
  a <- row "sizeofByteArray#" ["B"]
    <$> withB pat (\m -> frozen m (\b -> return [show (I# (sizeofByteArray# b))]))
  b <- row "sizeofMutableByteArray#" ["B"]
    <$> withB pat (\m -> return [show (I# (sizeofMutableByteArray# m))])
  c <- row "getSizeofMutableByteArray#" ["B"]
    <$> withB pat (\m ->
          IO (\s -> case getSizeofMutableByteArray# m s of
                      (# s1, n #) -> (# s1, [show (I# n)] #)))
  return [a, b, c]

-- Copy, compare, set -------------------------------------------------

-- A State#-only primop call as an IO action.
st :: (State# RealWorld -> State# RealWorld) -> IO ()
st f = IO (\s -> (# f s, () #))

-- (src offset, dst offset, n) for the copies. n = 0 lines check that
-- nothing is written.
copyTriples :: [(Int, Int, Int)]
copyTriples =
  [(0, 0, 32), (0, 5, 8), (3, 0, 13), (31, 0, 1), (8, 24, 8), (0, 0, 0), (32, 32, 0)]

-- Copies within one buffer: overlaps both ways, and onto itself.
overlapTriples :: [(Int, Int, Int)]
overlapTriples = [(0, 3, 20), (3, 0, 20), (5, 5, 10), (0, 1, 31)]

-- A MutableByteArray# of the IO state thread.
type Mba = MutableByteArray# RealWorld

-- A copy between two arrays, as a function of the source array.
type MbaCopy = Mba -> Int# -> Mba -> Int# -> Int# -> IO ()

-- B so Bq d n for each triple, and B so =B d n for each overlap if
-- overlaps is set.
mbaCopyRows :: [Word8] -> [Word8] -> String -> Bool -> MbaCopy -> IO [String]
mbaCopyRows pat patq occ overlaps f = do
  two <- forM copyTriples $ \(so@(I# so#), d@(I# d#), n@(I# n#)) ->
    row occ ["B", show so, "Bq", show d, show n]
      <$> flat (withMba pat $ \m1 -> withMba patq $ \m2 ->
                  f m1 so# m2 d# n# >> done ["_"])
  one <- forM (if overlaps then overlapTriples else []) $
    \(so@(I# so#), d@(I# d#), n@(I# n#)) ->
      row occ ["B", show so, "=B", show d, show n]
        <$> flat (withMba pat $ \m -> f m so# m d# n# >> done ["_"])
  return (two ++ one)

-- The copies to an address: B so Aq+d n.
toAddrRows
  :: [Word8] -> [Word8] -> String -> (ByteArray# -> Int# -> Addr# -> Int# -> IO ())
  -> IO [String]
toAddrRows pat patq occ f =
  forM copyTriples $ \(so@(I# so#), d@(I# d#), n@(I# n#)) ->
    row occ ["B", show so, "Aq+" ++ show d, show n]
      <$> flat (withMba pat $ \m -> withAddr patq $ \a ->
                  frozen m (\b -> f b so# (plusAddr# a d#) n#) >> done ["_"])

-- The Addr# to Addr# copies: A+s Aq+d n, and A+s =A+d n for each
-- overlap if overlaps is set.
addrCopyRows :: [Word8] -> [Word8] -> String -> Bool -> (Addr# -> Addr# -> Int# -> IO ())
             -> IO [String]
addrCopyRows pat patq occ overlaps f = do
  two <- forM copyTriples $ \(so@(I# so#), d@(I# d#), n@(I# n#)) ->
    row occ ["A+" ++ show so, "Aq+" ++ show d, show n]
      <$> flat (withAddr pat $ \a1 -> withAddr patq $ \a2 ->
                  f (plusAddr# a1 so#) (plusAddr# a2 d#) n# >> done ["_"])
  one <- forM (if overlaps then overlapTriples else []) $
    \(so@(I# so#), d@(I# d#), n@(I# n#)) ->
      row occ ["A+" ++ show so, "=A+" ++ show d, show n]
        <$> flat (withAddr pat $ \a ->
                    f (plusAddr# a so#) (plusAddr# a d#) n# >> done ["_"])
  return (two ++ one)

-- compareByteArrays#, printed as its sign: GHC gives memcmp's int,
-- whose value is not promised, only its sign. Equal copies (B o1 B o2 n), byte pairs
-- in one array (B o1 =B o2 n: 7f against 80 tests unsigned order), P
-- against Q, and n = 0.
compareRows :: [Word8] -> [Word8] -> IO [String]
compareRows pat patq = do
  let cmp b1 o1 b2 o2 n = show (I# (compareByteArrays# b1 o1 b2 o2 n))
      sign r = show (signum (read r :: Int))
  equalCopies <- forM [(0, 0, 32), (5, 5, 10), (8, 8, 1)] $
    \(o1@(I# o1#), o2@(I# o2#), n@(I# n#)) ->
      row "compareByteArrays#" ["B", show o1, "B", show o2, show n]
        <$> flat (withMba pat $ \m1 -> withMba pat $ \m2 ->
                    frozen m1 $ \b1 -> frozen m2 $ \b2 ->
                      done [sign (cmp b1 o1# b2 o2# n#)])
  oneArray <- forM [ (2, 3, 1), (3, 2, 1), (0, 1, 4), (1, 0, 4), (4, 5, 1), (5, 4, 1)
                   , (0, 0, 32), (24, 25, 7) ] $
    \(o1@(I# o1#), o2@(I# o2#), n@(I# n#)) ->
      row "compareByteArrays#" ["B", show o1, "=B", show o2, show n]
        <$> flat (withMba pat $ \m -> frozen m $ \b -> done [sign (cmp b o1# b o2# n#)])
  pq <- forM [ ("B", "Bq", pat, patq, 0, 0, 1), ("B", "Bq", pat, patq, 0, 0, 32)
             , ("Bq", "B", patq, pat, 0, 0, 32), ("B", "Bq", pat, patq, 4, 4, 1)
             , ("B", "Bq", pat, patq, 3, 7, 0) ] $
    \(t1, t2, pat1, pat2, o1@(I# o1#), o2@(I# o2#), n@(I# n#)) ->
      row "compareByteArrays#" [t1, show o1, t2, show o2, show n]
        <$> flat (withMba pat1 $ \m1 -> withMba pat2 $ \m2 ->
                    frozen m1 $ \b1 -> frozen m2 $ \b2 ->
                      done [sign (cmp b1 o1# b2 o2# n#)])
  return (equalCopies ++ oneArray ++ pq)

-- The (offset, n) ranges to set.
setRanges :: [(Int, Int)]
setRanges = [(0, 32), (5, 3), (31, 1), (0, 0)]

-- The bytes c to set: only the low 8 bits count.
setBytes :: [Int]
setBytes = [0, 65, 255, 321, -1]

-- setByteArray# B off n c and setAddrRange# A+off n c.
setRows :: [Word8] -> IO [String]
setRows pat = do
  arr <- forM [(r, c) | r <- setRanges, c <- setBytes] $
    \((off@(I# off#), n@(I# n#)), c@(I# c#)) ->
      row "setByteArray#" ["B", show off, show n, show c]
        <$> flat (withMba pat $ \m -> st (setByteArray# m off# n# c#) >> done ["_"])
  addr <- forM [(r, c) | r <- setRanges, c <- setBytes] $
    \((off@(I# off#), n@(I# n#)), c@(I# c#)) ->
      row "setAddrRange#" ["A+" ++ show off, show n, show c]
        <$> flat (withAddr pat $ \a ->
                    st (setAddrRange# (plusAddr# a off#) n# c#) >> done ["_"])
  return (arr ++ addr)

-- The copy, compare and set lines.
bulkRows :: [Word8] -> [Word8] -> IO [String]
bulkRows pat patq =
  concat
    <$> sequence
      [ mbaCopyRows pat patq "copyByteArray#" False $ \m1 so m2 d n ->
          frozen m1 (\b -> st (copyByteArray# b so m2 d n))
      , mbaCopyRows pat patq "copyMutableByteArray#" True $ \m1 so m2 d n ->
          st (copyMutableByteArray# m1 so m2 d n)
      , mbaCopyRows pat patq "copyMutableByteArrayNonOverlapping#" False $
          \m1 so m2 d n -> st (copyMutableByteArrayNonOverlapping# m1 so m2 d n)
      , toAddrRows pat patq "copyByteArrayToAddr#" $ \b so a n ->
          st (copyByteArrayToAddr# b so a n)
      , toAddrRows pat patq "copyMutableByteArrayToAddr#" $ \b so a n ->
          IO (\s -> case unsafeThawByteArray# b s of
                      (# s1, m #) -> (# copyMutableByteArrayToAddr# m so a n s1, () #))
      , forM copyTriples $ \(s@(I# s#), d@(I# d#), n@(I# n#)) ->
          row "copyAddrToByteArray#" ["A+" ++ show s, "Bq", show d, show n]
            <$> flat (withAddr pat $ \a -> withMba patq $ \m ->
                        st (copyAddrToByteArray# (plusAddr# a s#) m d# n#) >> done ["_"])
      , addrCopyRows pat patq "copyAddrToAddr#" True $ \a1 a2 n ->
          st (copyAddrToAddr# a1 a2 n)
      , addrCopyRows pat patq "copyAddrToAddrNonOverlapping#" False $ \a1 a2 n ->
          st (copyAddrToAddrNonOverlapping# a1 a2 n)
      , compareRows pat patq
      , setRows pat
      ]

-- Atomics -------------------------------------------------------------

-- The unsigned element i of n bytes in pat, little endian.
elemU :: [Word8] -> Int -> Int -> Integer
elemU pat n i =
  sum [ fromIntegral b * 256 ^ k
      | (k, b) <- zip [0 :: Int ..] (take n (drop (i * n) pat)) ]

-- The unsigned u as a signed n-byte value.
signedN :: Int -> Integer -> Integer
signedN n u = if u >= 2 ^ (8 * n - 1) then u - 2 ^ (8 * n) else u

-- The cases of a cas op on elements of n bytes: (index, old, new). Per
-- element two successes (new = lo, new = hi) and one failure (old is
-- the element xor 1, new = lo).
casCases :: [Word8] -> Int -> Bool -> (Integer, Integer) -> [(Int, Integer, Integer)]
casCases pat n signed (lo, hi) =
  [ (i, old, new)
  | i <- [0 .. 32 `div` n - 1]
  , let cur = elemU pat n i
        fix = if signed then signedN n else id
  , (old, new) <- [(fix cur, nw) | nw <- [lo, hi]] ++ [(fix (xor cur 1), lo)] ]

-- The two edges of an n-byte type.
signedEdges, unsignedEdges :: Int -> (Integer, Integer)
signedEdges n = (negate (2 ^ (8 * n - 1)), 2 ^ (8 * n - 1) - 1)
unsignedEdges n = (0, 2 ^ (8 * n) - 1)

-- A cas on an array: B i old new.
arrCas
  :: [Word8] -> String -> Int -> (Mba -> Int# -> Integer -> Integer -> IO String)
  -> IO [String]
arrCas pat occ n f =
  forM (casCases pat n True (signedEdges n)) $ \(i@(I# j), old, new) ->
    row occ ["B", show i, show old, show new]
      <$> withB pat (\m -> (: []) <$> f m j old new)

-- A cas on an address: A+o old new.
addrCas
  :: [Word8] -> String -> Int -> (Addr# -> Integer -> Integer -> IO String)
  -> IO [String]
addrCas pat occ n f =
  forM (casCases pat n False (unsignedEdges n)) $ \(i, old, new) ->
    case i * n of
      o@(I# o#) ->
        row occ ["A+" ++ show o, show old, show new]
          <$> withA pat (\a -> (: []) <$> f (plusAddr# a o#) old new)

-- An Addr# as a Word, and back.
addrWord :: Addr# -> Word
addrWord a = W# (int2Word# (addr2Int# a))

-- A Word as an Addr#.
wordAddr :: Word -> Addr#
wordAddr (W# w) = int2Addr# (word2Int# w)

-- The result tokens of an op that gives one Int#, Word# or Addr#.
ioInt :: (State# RealWorld -> (# State# RealWorld, Int# #)) -> IO [String]
ioInt r = IO (\s -> case r s of (# s1, x #) -> (# s1, [show (I# x)] #))

-- The same for a Word#.
ioWord :: (State# RealWorld -> (# State# RealWorld, Word# #)) -> IO [String]
ioWord r = IO (\s -> case r s of (# s1, x #) -> (# s1, [show (W# x)] #))

-- The same for an Addr#.
ioAddr :: (State# RealWorld -> (# State# RealWorld, Addr# #)) -> IO [String]
ioAddr r = IO (\s -> case r s of (# s1, x #) -> (# s1, [show (addrWord x)] #))

-- Word values: the edges and a mixed one.
atomWords :: [Word]
atomWords = [0, 1, 2 ^ (63 :: Int), maxBound, 0x123456789abcdef0]

-- Int values: the edges and a mixed one.
atomInts :: [Int]
atomInts = [minBound, -1, 0, 1, maxBound, 0x123456789abcdef]

-- The atomic ops: on B at every index, on A+o at every offset the width
-- allows (0, 8, 16, 24 for the word ops).
atomicRows :: [Word8] -> IO [String]
atomicRows pat = do
  let offs = [0, 8, 16, 24] :: [Int]
  arrRead <- forM [0 .. 3] $ \i@(I# j) ->
    row "atomicReadIntArray#" ["B", show i]
      <$> withB pat (\m -> ioInt (atomicReadIntArray# m j))
  arrWrite <- forM [(i, v) | i <- [0 .. 3 :: Int], v <- atomInts] $
    \(i@(I# j), v@(I# v#)) ->
      row "atomicWriteIntArray#" ["B", show i, show v]
        <$> withB pat (\m -> st (atomicWriteIntArray# m j v#) >> return ["_"])
  cas8 <- arrCas pat "casInt8Array#" 1 $ \m j old new ->
    case (fromInteger old, fromInteger new) of
      (I8# o, I8# n) ->
        IO (\s -> case casInt8Array# m j o n s of
                     (# s1, r #) -> (# s1, show (I8# r) #))
  cas16 <- arrCas pat "casInt16Array#" 2 $ \m j old new ->
    case (fromInteger old, fromInteger new) of
      (I16# o, I16# n) ->
        IO (\s -> case casInt16Array# m j o n s of
                     (# s1, r #) -> (# s1, show (I16# r) #))
  cas32 <- arrCas pat "casInt32Array#" 4 $ \m j old new ->
    case (fromInteger old, fromInteger new) of
      (I32# o, I32# n) ->
        IO (\s -> case casInt32Array# m j o n s of
                     (# s1, r #) -> (# s1, show (I32# r) #))
  cas64 <- arrCas pat "casInt64Array#" 8 $ \m j old new ->
    case (fromInteger old, fromInteger new) of
      (I64# o, I64# n) ->
        IO (\s -> case casInt64Array# m j o n s of
                     (# s1, r #) -> (# s1, show (I64# r) #))
  casInt <- arrCas pat "casIntArray#" 8 $ \m j old new ->
    case (fromInteger old, fromInteger new) of
      (I# o, I# n) ->
        IO (\s -> case casIntArray# m j o n s of
                     (# s1, r #) -> (# s1, show (I# r) #))
  let fetchInt occ op =
        forM [(i, v) | i <- [0 .. 3 :: Int], v <- atomInts] $ \(i@(I# j), v@(I# v#)) ->
          row occ ["B", show i, show v]
            <$> withB pat (\m -> ioInt (op m j v#))
  fetchI <- sequence
    [ fetchInt "fetchAddIntArray#" fetchAddIntArray#
    , fetchInt "fetchSubIntArray#" fetchSubIntArray#
    , fetchInt "fetchAndIntArray#" fetchAndIntArray#
    , fetchInt "fetchNandIntArray#" fetchNandIntArray#
    , fetchInt "fetchOrIntArray#" fetchOrIntArray#
    , fetchInt "fetchXorIntArray#" fetchXorIntArray# ]
  aRead <- forM offs $ \o@(I# o#) ->
    row "atomicReadWordAddr#" ["A+" ++ show o]
      <$> withA pat (\a -> ioWord (atomicReadWordAddr# (plusAddr# a o#)))
  aWrite <- forM [(o, v) | o <- offs, v <- atomWords] $ \(o@(I# o#), v@(W# v#)) ->
    row "atomicWriteWordAddr#" ["A+" ++ show o, show v]
      <$> withA pat (\a -> st (atomicWriteWordAddr# (plusAddr# a o#) v#) >> return ["_"])
  xchgW <- forM [(o, v) | o <- offs, v <- atomWords] $ \(o@(I# o#), v@(W# v#)) ->
    row "atomicExchangeWordAddr#" ["A+" ++ show o, show v]
      <$> withA pat (\a ->
            ioWord (atomicExchangeWordAddr# (plusAddr# a o#) v#))
  xchgA <- forM [(o, v) | o <- offs, v <- atomWords] $ \(o@(I# o#), v) ->
    row "atomicExchangeAddrAddr#" ["A+" ++ show o, show v]
      <$> withA pat (\a ->
            ioAddr (atomicExchangeAddrAddr# (plusAddr# a o#) (wordAddr v)))
  casW <- addrCas pat "atomicCasWordAddr#" 8 $ \a old new ->
    case (fromInteger old, fromInteger new) of
      (W# o, W# n) ->
        IO (\s -> case atomicCasWordAddr# a o n s of (# s1, r #) -> (# s1, show (W# r) #))
  casA <- addrCas pat "atomicCasAddrAddr#" 8 $ \a old new ->
    IO (\s -> case atomicCasAddrAddr# a (wordAddr (fromInteger old))
                                       (wordAddr (fromInteger new)) s of
                 (# s1, r #) -> (# s1, show (addrWord r) #))
  casW64 <- addrCas pat "atomicCasWord64Addr#" 8 $ \a old new ->
    case (fromInteger old, fromInteger new) of
      (W64# o, W64# n) ->
        IO (\s -> case atomicCasWord64Addr# a o n s of
                     (# s1, r #) -> (# s1, show (W64# r) #))
  casW8 <- addrCas pat "atomicCasWord8Addr#" 1 $ \a old new ->
    case (fromInteger old, fromInteger new) of
      (W8# o, W8# n) ->
        IO (\s -> case atomicCasWord8Addr# a o n s of
                     (# s1, r #) -> (# s1, show (W8# r) #))
  casW16 <- addrCas pat "atomicCasWord16Addr#" 2 $ \a old new ->
    case (fromInteger old, fromInteger new) of
      (W16# o, W16# n) ->
        IO (\s -> case atomicCasWord16Addr# a o n s of
                     (# s1, r #) -> (# s1, show (W16# r) #))
  casW32 <- addrCas pat "atomicCasWord32Addr#" 4 $ \a old new ->
    case (fromInteger old, fromInteger new) of
      (W32# o, W32# n) ->
        IO (\s -> case atomicCasWord32Addr# a o n s of
                     (# s1, r #) -> (# s1, show (W32# r) #))
  let fetchWord occ op =
        forM [(o, v) | o <- offs, v <- atomWords] $ \(o@(I# o#), v@(W# v#)) ->
          row occ ["A+" ++ show o, show v]
            <$> withA pat (\a -> ioWord (op (plusAddr# a o#) v#))
  fetchW <- sequence
    [ fetchWord "fetchAddWordAddr#" fetchAddWordAddr#
    , fetchWord "fetchSubWordAddr#" fetchSubWordAddr#
    , fetchWord "fetchAndWordAddr#" fetchAndWordAddr#
    , fetchWord "fetchNandWordAddr#" fetchNandWordAddr#
    , fetchWord "fetchOrWordAddr#" fetchOrWordAddr#
    , fetchWord "fetchXorWordAddr#" fetchXorWordAddr# ]
  return
    ( arrRead ++ arrWrite ++ cas8 ++ cas16 ++ cas32 ++ cas64 ++ casInt
        ++ concat fetchI ++ aRead ++ aWrite ++ xchgW ++ xchgA ++ casW ++ casA
        ++ casW64 ++ casW8 ++ casW16 ++ casW32 ++ concat fetchW )

memRows :: IO [String]
memRows = do
  pat <- peekArray 32 patternPtr
  let patq = map complement pat
  rows <- mapM (elemRows aligned pat) elems
  urows <- mapM (elemRows unaligned pat) unalignedElems
  sizes <- sizeRows pat
  bulk <- bulkRows pat patq
  atomics <- atomicRows pat
  return
    ( ("pattern\t" ++ hexBytes pat) : ("patternq\t" ++ hexBytes patq)
        : concat rows ++ concat urows ++ sizes ++ bulk ++ atomics )
