-- b-mtl (P/S03.T10): our Mini grammar (lang/, written against
-- MonadParsec + MonadState, INLINABLE) at two concrete stacks:
--   A: ParsecT PErr Text (State Env)   state under the parser
--   B: StateT Env (Parsec PErr Text)   state over the parser
-- P generated programs (1 in 8 has one fault), parsed per round at both
-- stacks. The results must agree, and a program fails iff it is bad.
-- Bad ones are rendered with errorBundlePretty. Ids start at a base
-- set by the round, so rounds share nothing. Prints counts and a hash.
module Main (main) where

import Control.Monad (foldM, when)
import Control.Monad.State.Strict (State, StateT, evalState, evalStateT)
import Data.Bits (xor)
import Data.Either (isLeft)
import qualified Data.List.NonEmpty as NE
import Data.Text (Text)
import qualified Data.Text as T
import Data.Word (Word64)
import Numeric (showHex)
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.IO (hPutStrLn, stderr)
import Text.Megaparsec hiding (State)
import Mini.Gen (pool)
import Mini.Parser (env0, program)
import Mini.Syntax

type A = ParsecT PErr Text (State Env)

type B = StateT Env (Parsec PErr Text)

type Out = Either (ParseErrorBundle Text PErr) [Stmt]

runA, runB :: Int -> String -> Text -> Out
runA r f t = evalState (runParserT (program :: A [Stmt]) f t) (env0 r)
runB r f t = runParser (evalStateT (program :: B [Stmt]) (env0 r)) f t

-- FNV-1a over Ints, and a node count
data H = H !Int !Word64

mix :: Word64 -> Int -> Word64
mix h x = (h `xor` fromIntegral x) * 0x100000001b3

node :: Int -> H -> H
node t (H n h) = H (n + 1) (mix h t)

int :: Int -> H -> H
int x (H n h) = H n (mix h x)

txt :: Text -> H -> H
txt s (H n h) = H n (T.foldl' (\a c -> mix a (fromEnum c)) h s)

exprs :: [Expr] -> H -> H
exprs es h = foldl' (flip expr) (int (length es) h) es

expr :: Expr -> H -> H
expr e h = case e of
  ENum i -> int i (node 1 h)
  EStr s -> txt s (node 2 h)
  EBool b -> int (fromEnum b) (node 3 h)
  EVar i -> int i (node 4 h)
  ECall f as -> exprs as (txt f (node 5 h))
  EList as -> exprs as (node 6 h)
  EUn c a -> expr a (int (fromEnum c) (node 7 h))
  EBin o a b -> expr b (expr a (txt o (node 8 h)))

stmts :: [Stmt] -> H -> H
stmts ss h = foldl' (flip stmt) (int (length ss) h) ss

stmt :: Stmt -> H -> H
stmt s h = case s of
  SLet i e -> expr e (int i (node 11 h))
  SSet i e -> expr e (int i (node 12 h))
  SCall f as -> exprs as (txt f (node 13 h))
  SIf c t el -> stmts el (stmts t (expr c (node 14 h)))
  SWhile c b -> stmts b (expr c (node 15 h))
  SRet me -> maybe id expr me (node 16 h)
  SPrint es -> exprs es (node 17 h)
  SFun f ps b -> stmts b (foldr int (txt f (node 18 h)) ps)
  SBad -> node 19 h

-- Right: statements, nodes, hash. Left: errors, fancy errors, length
-- and hash of the pretty text.
data Res = Good !Int !Int !Word64 | Bad !Int !Int !Int !Word64
  deriving (Eq, Show)

res :: Out -> Res
res (Right ss) = let H n h = stmts ss (H 0 0xcbf29ce484222325) in Good (length ss) n h
res (Left b) = Bad (length es) (length [() | FancyError {} <- es]) (length s)
                   (foldl' (\a c -> mix a (fromEnum c)) 0xcbf29ce484222325 s)
  where
    es = NE.toList (bundleErrors b)
    s = errorBundlePretty b

-- ok, bad, errs, fancy, stmts, nodes, pretty length, hash
data Acc = Acc !Int !Int !Int !Int !Int !Int !Int !Word64

add :: Acc -> Res -> Acc
add (Acc o b e f s n l h) r = case r of
  Good s' n' h' -> Acc (o + 1) b e f (s + s') (n + n') l (mix h (fromIntegral h'))
  Bad e' f' l' h' -> Acc o (b + 1) (e + e') (f + f') s n (l + l') (mix h (fromIntegral h'))

die :: String -> IO a
die m = hPutStrLn stderr m >> exitFailure

step :: [(Int, (Bool, Text))] -> Acc -> Int -> IO Acc
step progs acc0 r = foldM go acc0 progs
  where
    go acc (k, (bad, t)) = do
      let f = "p" ++ show k ++ ".mini"
          oa = runA r f t
          a = res oa
          b = res (runB r f t)
      when (a /= b) $ die ("stack mismatch " ++ f ++ ": " ++ show a ++ " /= " ++ show b)
      when (isLeft oa /= bad) $ do
        either (hPutStrLn stderr . errorBundlePretty) (const (pure ())) oa
        die ("grammar/generator mismatch " ++ f)
      return $! add acc a

main :: IO ()
main = do
  args <- getArgs
  case args of
    [a, b] | [(p, "")] <- reads a, [(rounds, "")] <- reads b, p >= 1, rounds >= (1 :: Int) -> do
      let progs = zip [0 ..] (pool p)
      Acc o bd e f s n l h <- foldM (step progs) (Acc 0 0 0 0 0 0 0 0xcbf29ce484222325) [1 .. rounds]
      putStrLn $ unwords
        [ "programs", show p, "rounds", show rounds, "ok", show o, "bad", show bd
        , "errs", show e, "fancy", show f, "stmts", show s, "nodes", show n
        , "pretty", show l, "fnv", showHex h "" ]
    _ -> die "usage: b-mtl PROGRAMS ROUNDS"
