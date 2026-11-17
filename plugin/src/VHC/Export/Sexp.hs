-- | S-expressions and their printer. All output goes through here.
module VHC.Export.Sexp
  ( Sexp (..)
  , render
  , renderLine
  ) where

import Data.ByteString.Builder (Builder, charUtf8, integerDec, stringUtf8, wordHex)
import Data.Char (ord)

import GHC.Utils.Panic (GhcException (ProgramError), throwGhcException)

-- | A datum as Chez reads it.
data Sexp
  = Sym String
  | Str String
  | Int Integer
  | List [Sexp]

-- | One line, single spaces, no newline at the end.
render :: Sexp -> Builder
render (Sym s) = stringUtf8 s
render (Str s) = charUtf8 '"' <> foldMap escape s <> charUtf8 '"'
render (Int n) = integerDec n
render (List xs) = charUtf8 '(' <> spaced xs <> charUtf8 ')'

-- | render plus a newline: one top-level form of a file.
renderLine :: Sexp -> Builder
renderLine x = render x <> charUtf8 '\n'

-- | Items with one space between them.
spaced :: [Sexp] -> Builder
spaced [] = mempty
spaced (x : xs) = render x <> foldMap (\y -> charUtf8 ' ' <> render y) xs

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
