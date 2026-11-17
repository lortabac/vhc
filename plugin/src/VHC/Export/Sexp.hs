-- | S-expressions and their printer. All output goes through here.
module VHC.Export.Sexp
  ( Sexp (..)
  , render
  , renderLine
  ) where

import Data.ByteString.Builder (Builder, charUtf8, integerDec, stringUtf8, word8HexFixed)
import Data.Char (ord)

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

-- | One string char. Control chars become R6RS \xH; escapes. A lone
-- surrogate comes out as bad UTF-8; S03 fixes the escape set.
escape :: Char -> Builder
escape '\\' = stringUtf8 "\\\\"
escape '"' = stringUtf8 "\\\""
escape c
  | ord c < 0x20 || ord c == 0x7f =
      stringUtf8 "\\x" <> word8HexFixed (fromIntegral (ord c)) <> charUtf8 ';'
  | otherwise = charUtf8 c
