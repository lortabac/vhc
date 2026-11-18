-- | S-expressions and their printer. All output goes through here.
module VHC.Export.Sexp
  ( Sexp (..)
  , absent
  , render
  , renderLine
  , decimal
  ) where

import Data.ByteString (ByteString)
import qualified Data.ByteString as BS
import Data.ByteString.Builder
  ( Builder
  , charUtf8
  , integerDec
  , stringUtf8
  , toLazyByteString
  , word8Dec
  , wordHex
  )
import qualified Data.ByteString.Lazy.Char8 as BLC
import Data.Char (ord)
import Data.Ratio (denominator, numerator)
import Data.Word (Word8)

import GHC.Utils.Panic (GhcException (ProgramError), throwGhcException)

-- | A datum as Chez reads it.
data Sexp
  = Sym String
  | Str String
  | Int Integer
  | Bool Bool
  | Rat Rational
  | Bytes ByteString
  | List [Sexp]

-- | #f: an absent opt field.
absent :: Sexp
absent = Bool False

-- | One line, single spaces, no newline at the end.
render :: Sexp -> Builder
render (Sym s) = stringUtf8 s
render (Str s) = charUtf8 '"' <> foldMap escape s <> charUtf8 '"'
render (Int n) = integerDec n
render (Bool b) = stringUtf8 (if b then "#t" else "#f")
render (Rat r) = renderRat r
render (Bytes bs) = stringUtf8 "#vu8(" <> spacedBytes (BS.unpack bs) <> charUtf8 ')'
render (List xs) = charUtf8 '(' <> spaced xs <> charUtf8 ')'

-- | render plus a newline: one top-level form of a file.
renderLine :: Sexp -> Builder
renderLine x = render x <> charUtf8 '\n'

-- | Items with one space between them.
spaced :: [Sexp] -> Builder
spaced [] = mempty
spaced (x : xs) = render x <> foldMap (\y -> charUtf8 ' ' <> render y) xs

-- | N, or N/D when D is not 1. A Rational is in lowest terms and D > 0,
-- so the sign is on N, as Chez prints it.
renderRat :: Rational -> Builder
renderRat r
  | d == 1 = integerDec n
  | otherwise = integerDec n <> charUtf8 '/' <> integerDec d
  where
    n = numerator r
    d = denominator r

-- | Decimal bytes with one space between them.
spacedBytes :: [Word8] -> Builder
spacedBytes [] = mempty
spacedBytes (b : bs) = word8Dec b <> foldMap (\c -> charUtf8 ' ' <> word8Dec c) bs

-- | One string char, as in spec 6.1: \" \\ \n \t, other chars outside
-- 0x20-0x7E as R6RS \xH; (the code point, lowercase hex). A lone
-- surrogate has no code point Chez takes, so it is an error.
escape :: Char -> Builder
escape '"' = stringUtf8 "\\\""
escape '\\' = stringUtf8 "\\\\"
escape '\n' = stringUtf8 "\\n"
escape '\t' = stringUtf8 "\\t"
escape c
  | n >= 0x20 && n <= 0x7e = charUtf8 c
  | n >= 0xd800 && n <= 0xdfff =
      throwGhcException (ProgramError "vhc-export: lone surrogate in a string")
  | otherwise = stringUtf8 "\\x" <> wordHex (fromIntegral n) <> charUtf8 ';'
  where
    n = ord c

-- | An integer in decimal, as render writes it, for text that goes
-- into a string (an occ's _N suffix).
decimal :: Integer -> String
decimal = BLC.unpack . toLazyByteString . integerDec
