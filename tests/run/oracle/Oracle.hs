{-# LANGUAGE MagicHash, UnboxedTuples #-}
-- The GHC side of tests/unit/rt-primops-oracle.ss. Prints one line
-- per primop call, fields split by tabs:
--
--   OCC  arg ...  =  result ...
--
-- Tokens: an Int#, Word#, Char# (its code point) or IntN#/WordN# is
-- decimal. A new kind of token needs a case in the .ss file too.
--
-- Built with -O0, and the inputs are NOINLINE, so GHC folds nothing:
-- each result comes from the primop at run time. Inputs that GHC
-- leaves undefined are filtered out (Note [Undefined primops] in
-- vhc/runtime/primops-int.sls); rt-primops.ss tests those.
--
-- One section per family. A new family is a new section and an entry
-- in main.
module Main (main) where

import Data.Char (ord)
import Data.List (intercalate)
import GHC.Exts
import GHC.Int (Int64 (..))
import GHC.Word (Word64 (..))

-- One output line.
row :: String -> [String] -> [String] -> String
row occ args res = intercalate "\t" (occ : args ++ "=" : res)

main :: IO ()
main =
  mapM_ putStrLn
    (concat [intRows, wordRows, charRows, narrowRows, int64Rows, word64Rows])

-- Inputs ---------------------------------------------------------------

p :: Int -> Int
p n = 2 ^ n

pw :: Int -> Word
pw n = 2 ^ n

{-# NOINLINE ints #-}
ints :: [Int]
ints =
  [ minBound, minBound + 1, -p 62, -p 60 - 1, -p 60, -p 31 - 1, -p 31
  , -p 16 - 1, -p 16, -p 15 - 1, -p 15, -129, -128, -1, 0, 1, 2, 7, 127
  , 128, 255, p 15 - 1, p 15, p 16 - 1, p 16, p 31 - 1, p 32, p 53 + 1
  , p 60 - 1, p 60, p 60 + 1, p 62, maxBound ]

-- The ints for binary ops: each pair is one line.
{-# NOINLINE ints2 #-}
ints2 :: [Int]
ints2 =
  [ minBound, minBound + 1, -p 60 - 1, -p 31, -129, -1, 0, 1, 2, 7, 255
  , p 32, p 60 - 1, p 60, p 62, maxBound ]

{-# NOINLINE wordList #-}
wordList :: [Word]
wordList =
  [ 0, 1, 2, 7, 255, 256, pw 16 - 1, pw 16, pw 31, pw 32 - 1, pw 32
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
