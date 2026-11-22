{-# LANGUAGE OverloadedStrings #-}
-- Mini program generator. Own splitmix64, fixed seeds. Good programs
-- are well scoped. Program k is bad iff k mod 8 == 7, with one fault:
-- F1 undeclared variable, F2 redeclaration, F3 wrong arity, F4 missing
-- ";", F5 junk in an expression, F6 cut inside the last block.
-- Comments and strings never hold ';' or '}' (recovery skips to them).
module Mini.Gen (pool, genProgram) where

import Control.Monad (forM, replicateM)
import Control.Monad.State.Strict (State, evalState, get, gets, modify', put)
import Data.Bits (shiftR, xor)
import qualified Data.Text as T
import qualified Data.Text.Lazy as TL
import Data.Text.Lazy.Builder (Builder, fromString, fromText, singleton, toLazyText)
import Data.Word (Word64)

data G = G
  { gRng :: !Word64
  , gVars :: [[T.Text]] -- scopes, innermost first
  , gFuns :: [(T.Text, Int)]
  , gNext :: !Int -- makes names unique
  }

type Gen = State G

-- splitmix64
rand :: Gen Word64
rand = do
  g <- get
  let s = gRng g + 0x9e3779b97f4a7c15
      z1 = (s `xor` (s `shiftR` 30)) * 0xbf58476d1ce4e5b9
      z2 = (z1 `xor` (z1 `shiftR` 27)) * 0x94d049bb133111eb
  put g { gRng = s }
  pure (z2 `xor` (z2 `shiftR` 31))

-- in [lo, hi]
int :: Int -> Int -> Gen Int
int lo hi = do
  w <- rand
  pure (lo + fromIntegral (w `mod` fromIntegral (hi - lo + 1)))

pick :: [a] -> Gen a
pick xs = (xs !!) <$> int 0 (length xs - 1)

chance :: Int -> Gen Bool
chance n = (== 0) <$> int 0 (n - 1)

syllables :: [T.Text]
syllables = ["ka", "lo", "mi", "zé", "λa", "tu", "ri", "no", "be", "sa", "gu", "xo"]

-- syllables, then a counter: unique and never a keyword
newName :: Gen T.Text
newName = do
  k <- int 1 2
  ss <- replicateM k (pick syllables)
  g <- get
  put g { gNext = gNext g + 1 }
  under <- chance 5
  pure (T.concat ss <> (if under then "_" else "") <> T.pack (show (gNext g)))

declare :: T.Text -> Gen ()
declare n = modify' $ \g -> case gVars g of
  s : ss -> g { gVars = (n : s) : ss }
  [] -> g { gVars = [[n]] }

scoped :: Gen a -> Gen a
scoped m = do
  modify' (\g -> g { gVars = [] : gVars g })
  x <- m
  modify' (\g -> g { gVars = drop 1 (gVars g) })
  pure x

sep :: [Builder] -> Builder
sep [] = ""
sep (x : xs) = x <> mconcat [", " <> y | y <- xs]

strChars :: [Builder]
strChars = ["a", "b", "z", " ", "é", "λ", "Ω", "7", "\\n", "\\t", "\\\\", "\\\"", "x", "!"]

-- an expression and whether it is compound (needs parens as an operand)
expr :: Int -> Gen (Builder, Bool)
expr d = do
  vs <- gets (concat . gVars)
  fs <- gets gFuns
  k <- int 0 (if d <= 0 then 3 else 9)
  case k of
    0 -> atom . fromString . show <$> int 0 99999
    1 | not (null vs) -> atom . fromText <$> pick vs
    2 -> do n <- int 0 8
            cs <- replicateM n (pick strChars)
            pure (atom ("\"" <> mconcat cs <> "\""))
    3 -> atom <$> pick ["true", "false"]
    4 -> do n <- int 2 4
            t <- operand d
            ts <- replicateM (n - 1) (operand d)
            ops <- replicateM (n - 1) (pick [" + ", " - ", " * ", " / ", " % ", "+", "*"])
            pure (mconcat (t : zipWith (<>) ops ts), True)
    5 -> do a <- operand d; b <- operand d
            o <- pick [" < ", " <= ", " > ", " >= ", " == ", " != ", " && ", " || "]
            pure (a <> o <> b, True)
    6 -> do o <- pick ["-", "!", "- ", "!!"]
            a <- operand d
            pure (o <> a, True)
    7 | not (null fs) -> do (f, n) <- pick fs
                            as <- replicateM n (fst <$> expr (d - 1))
                            pure (atom (fromText f <> "(" <> sep as <> ")"))
    8 -> do n <- int 0 4
            as <- replicateM n (fst <$> expr (d - 1))
            pure (atom ("[" <> sep as <> "]"))
    _ -> expr (d - 1)
  where atom b = (b, False)

operand :: Int -> Gen Builder
operand d = do
  (b, c) <- expr (d - 1)
  pure (if c then "(" <> b <> ")" else b)

ex :: Gen Builder
ex = fst <$> expr 2

ind :: Int -> Builder
ind d = fromText (T.replicate d "  ")

-- ends with the next line's indent
comment :: Int -> Gen Builder
comment d = do
  ws <- replicateM 3 (pick ["note", "λ", "todo", "x = y", "é", "(ok)", "[1]", "*"])
  b <- chance 2
  pure $ if b then "// " <> mconcat ws <> "\n" <> ind d else "/* " <> mconcat ws <> " */ "

-- one statement at depth d (d > 0: inside a function or block)
stmt :: Int -> Gen Builder
stmt d = do
  vs <- gets (concat . gVars)
  fs <- gets gFuns
  k <- int 0 (if d >= 3 then 5 else 8)
  c <- chance 12
  pre <- if c then comment d else pure ""
  body <- case k of
    0 -> letS
    1 | not (null vs) -> do v <- pick vs; e <- ex; pure (fromText v <> " = " <> e <> ";\n")
    2 | not (null fs) -> do (f, n) <- pick fs
                            as <- replicateM n ex
                            pure (fromText f <> "(" <> sep as <> ");\n")
    3 -> do n <- int 1 3; es <- replicateM n ex; pure ("print " <> sep es <> ";\n")
    4 | d > 0 -> do b <- chance 3
                    if b then pure "return;\n" else (\e -> "return " <> e <> ";\n") <$> ex
    6 -> ifS
    7 -> do e <- ex; b <- block; pure ("while (" <> e <> ") " <> b <> "\n")
    _ -> letS
  pure (ind d <> pre <> body)
  where
    letS = do
      e <- ex
      n <- newName
      declare n
      pure ("let " <> fromText n <> " = " <> e <> ";\n")
    block = do
      n <- int 1 4
      ss <- scoped (replicateM n (stmt (d + 1)))
      pure ("{\n" <> mconcat ss <> ind d <> "}")
    ifS = do
      e <- ex
      t <- block
      k <- int 0 2
      el <- case k of
        0 -> pure ""
        1 -> (" else " <>) <$> block
        _ -> (\e2 b -> " else if (" <> e2 <> ") " <> b) <$> ex <*> block
      pure ("if (" <> e <> ") " <> t <> el <> "\n")

fnDecl :: Gen Builder
fnDecl = do
  f <- newName
  k <- int 0 3
  ps <- replicateM k newName
  modify' (\g -> g { gFuns = (f, k) : gFuns g })
  n <- int 3 10
  ss <- scoped (mapM_ declare ps >> replicateM n (stmt 1))
  pure ("fn " <> fromText f <> "(" <> sep (map fromText ps) <> ") {\n" <> mconcat ss <> "}\n\n")

-- the faulty statement, at top level
fault :: Int -> Gen Builder
fault f = do
  fs <- gets gFuns
  n <- newName
  x <- int 1 999
  let num = fromString (show x)
  case f of
    1 -> pure ("print " <> fromText n <> " + " <> num <> ";\n")
    2 -> do declare n
            pure ("let " <> fromText n <> " = " <> num <> ";\nlet " <> fromText n <> " = 2;\n")
    3 -> do (g, k) <- pick fs
            pure (fromText g <> "(" <> sep (replicate (k + 1) num) <> ");\n")
    -- F4, F5: then use n, so a stack that keeps n after the failed let
    -- gives one error less than one that drops it
    4 -> pure ("let " <> fromText n <> " = " <> num <> "\nprint 1;\nprint " <> fromText n <> ";\n")
    _ -> pure ("let " <> fromText n <> " = " <> num <> " @# 2;\nprint " <> fromText n <> ";\n")

genProgram :: Int -> (Bool, T.Text)
genProgram k = (bad, txt)
  where
    bad = k `mod` 8 == 7
    txt = evalState gen (G (0x5eed + fromIntegral k) [[]] [] 0)
    gen = do
      nf <- int 3 6
      fns <- replicateM nf fnDecl
      nt <- int 20 60
      f <- int 1 6
      at <- int 0 (nt - 1)
      top <- forM [0 .. nt - 1] $ \i ->
        if bad && f <= 5 && i == at then fault f else stmt 0
      let t = TL.toStrict (toLazyText (mconcat fns <> mconcat top <> singleton '\n'))
      -- F6: drop the last "}" and all after it
      pure $ if bad && f == 6 then T.dropEnd 1 (fst (T.breakOnEnd "}" t)) else t

-- P programs: (bad, text)
pool :: Int -> [(Bool, T.Text)]
pool p = map genProgram [0 .. p - 1]
