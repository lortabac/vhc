-- b-monomorphic (P/S03.T06): YCHR's library (spec §2.4 category 3).
-- Reads the imported upstream/ychr/{libraries,typechecker,examples} (cwd =
-- bench/b/b-monomorphic, as the runner sets it). A: parse the stdlib,
-- compile the CHR type checker. B (C times): compile typechecker/*.chr and
-- type-check it with itself. C: compile and type-check every example.
-- D (K rounds): type-check and run goals on each example, sized by round.
-- Prints counts and an FNV-1a hash of all warning, error and binding texts.
module Main (main) where

import Control.Exception (evaluate, try)
import Control.Monad (foldM, when)
import Data.Bits (xor)
import Data.Char (ord)
import Data.List (intercalate)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Word (Word64)
import Numeric (showHex)
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.IO (hPutStrLn, stderr)
import YCHR.Internal.Compile.Pipeline (CompiledProgram (..))
import YCHR.Internal.Pretty (prettyBindings)
import YCHR.Internal.ProgramCheck (ProgramCheck (..), checkProgram)
import YCHR.Internal.Resources (Resources (..), loadResourcesAt, readChrDir)
import YCHR.Internal.Runtime.Search (defaultHostCallRegistry)
import YCHR.Run (Error, compileModules, displayError, displayWarning, runProgramWithQuery)

root :: FilePath
root = "upstream/ychr"

data Acc = Acc
  { progs, checks, errs, warns, goals, failed, bytes :: !Int,
    hash :: !Word64
  }

-- FNV-1a 64 over the chars, then a 0 as separator.
fnv :: Word64 -> String -> Word64
fnv = foldl' step
  where
    step h c = (h `xor` fromIntegral (ord c)) * 1099511628211

addText :: String -> Acc -> Acc
addText s a = a {bytes = a.bytes + length s, hash = fnv a.hash (s ++ "\0")}

die' :: String -> IO a
die' msg = hPutStrLn stderr msg >> exitFailure

readDir :: FilePath -> IO [(FilePath, Text)]
readDir d = readChrDir (root ++ "/" ++ d) >>= either (die' . T.unpack) pure

-- Compile and check one program, as `ychr check` does.
compileCheck :: Resources -> Acc -> [(FilePath, Text)] -> IO (CompiledProgram, Acc)
compileCheck res acc srcs = case compileModules res.stdlib False srcs of
  Left e -> die' (displayError e)
  Right (cp, ws) -> do
    pc <- checkProgram res.typeCheckerProgram cp.desugaredProgram
    let ws' = map displayWarning (ws ++ pc.warnings)
        a = foldl' (flip addText) acc (ws' ++ pc.errors)
    pure
      ( cp,
        a
          { progs = a.progs + 1,
            checks = a.checks + 1,
            errs = a.errs + length pc.errors,
            warns = a.warns + length ws'
          }
      )

-- Type-check and run one query. Errors are hashed too.
runGoal :: Bool -> Resources -> Acc -> (CompiledProgram, Text) -> IO Acc
runGoal sh res acc (cp, q) = do
  r <- try @Error $ do
    b <- runProgramWithQuery res.typeCheckerProgram cp defaultHostCallRegistry q
    let s = prettyBindings b
    _ <- evaluate (length s)
    pure s
  let (out, bad) = either (\e -> ("E" ++ displayError e, 1)) (\s -> (s, 0)) r
  when sh $ putStrLn ("?- " ++ T.unpack q ++ "\n" ++ out)
  let a = addText out (addText (T.unpack q) acc)
  pure a {goals = a.goals + 1, failed = a.failed + bad}

baseName :: FilePath -> String
baseName p = takeWhile (/= '.') (reverse (takeWhile (/= '/') (reverse p)))

conj :: [String] -> Text
conj = T.pack . intercalate ", "

-- The goals for one example file in round r.
goalsFor :: String -> Int -> [Text]
goalsFor name r = case name of
  "fib" ->
    [ conj ["fib:compute(" ++ show (14 + r `mod` 6) ++ ", R)"],
      -- the deliberate type error
      "fib:compute(\"abc\", R)"
    ]
  "factorial" -> [conj ["factorial:compute(" ++ show (40 + r `mod` 40) ++ ", R)"]]
  "fib_memo" -> [conj ["fib_memo:fib(" ++ show (60 + (7 * r) `mod` 90) ++ ", R)"]]
  "gcd" -> [conj ["gcd:gcd(" ++ show v ++ ")" | v <- [1000 + 37 * r, 600 + 23 * r]]]
  "leq" ->
    let n = 8 + r `mod` 8
        x i = "X" ++ show (i `mod` n + 1)
     in [conj ["order:leq(" ++ x i ++ ", " ++ x (i + 1) ++ ")" | i <- [0 .. n - 1]]]
  "bakery" -> [conj (map ("bakery:" ++) ["egg", "egg", "milk", "flour", "sugar", "bake"])]
  "clamp" -> [conj ["clamp:clamp(" ++ show (r `mod` 10) ++ ", 5, R)"]]
  "closures" -> ["callables:by_ref(A), callables:lambda(B), callables:closure(C)"]
  "traffic" ->
    [ conj
        [ "traffic:intensity_of(" ++ c ++ ", " ++ v ++ ")"
        | (c, v) <- [("red", "A"), ("green", "B"), ("yellow", "C")]
        ]
    ]
  "shortest_path" ->
    let n = 6 + r `mod` 6
        edge a b w = "shortest_path:edge(" ++ show a ++ ", " ++ show b ++ ", " ++ show w ++ ")"
        ring = [edge i (i `mod` n + 1) (1 + (7 * i + 3 * r) `mod` 9) | i <- [1 .. n]]
        chords = [edge i (i + 2) (1 + (5 * i + r) `mod` 13) | i <- [2, 4 .. n - 2]]
     in [conj (ring ++ chords ++ ["shortest_path:shortest_path(1, " ++ show n ++ ", P, D)"])]
  "stlc" ->
    let k = r `mod` 7
        body = iterate (\e -> "app(evar(\"f\"), " ++ e ++ ")") "evar(\"x\")" !! k
        church = "lam(\"f\", lam(\"x\", " ++ body ++ "))"
        inc = "lam(\"y\", add(evar(\"y\"), lit_int(1)))"
        term = "app(app(" ++ church ++ ", " ++ inc ++ "), lit_int(" ++ show r ++ "))"
     in [ conj ["stlc:typecheck(" ++ term ++ ", R)"],
          conj ["stlc:typecheck(app(lit_int(" ++ show r ++ "), lit_int(1)), R)"]
        ]
  _ -> []

usage :: IO a
usage = die' "usage: b-monomorphic C K [show]"

main :: IO ()
main = do
  args <- getArgs
  let num :: String -> [Int]
      num s = [x | (x, "") <- reads s, x >= 0]
  (c, k, sh) <- case args of
    [a, b] | [x] <- num a, [y] <- num b -> pure (x, y, False)
    [a, b, "show"] | [x] <- num a, [y] <- num b -> pure (x, y, True)
    _ -> usage
  res <- loadResourcesAt root >>= either (die' . T.unpack) pure
  checker <- readDir "typechecker"
  examples <- (++) <$> readDir "examples" <*> readDir "examples/stlc"
  let acc0 = Acc 0 0 0 0 0 0 0 14695981039346656037
  -- B: a comment that names i keeps GHC from sharing the compile.
  let tag i = [(p, t <> T.pack ("\n% " ++ show i ++ "\n")) | (p, t) <- checker]
  acc1 <- foldM (\a i -> snd <$> compileCheck res a (tag (i :: Int))) acc0 [1 .. c]
  -- C
  (cps, acc2) <-
    foldM
      ( \(ps, a) src -> do
          (cp, a') <- compileCheck res a [src]
          pure (ps ++ [(baseName (fst src), cp)], a')
      )
      ([], acc1)
      examples
  -- D
  let jobs r = [(cp, q) | (name, cp) <- cps, q <- goalsFor name r]
  acc <- foldM (\a r -> foldM (runGoal sh res) a (jobs r)) acc2 [1 .. k]
  let out ws = putStrLn (unwords [n ++ " " ++ v | (n, v) <- ws])
  out
    [ ("programs", show acc.progs),
      ("checks", show acc.checks),
      ("errors", show acc.errs),
      ("warnings", show acc.warns)
    ]
  out
    [ ("goals", show acc.goals),
      ("failed", show acc.failed),
      ("bytes", show acc.bytes),
      ("fnv", showHex acc.hash "")
    ]
