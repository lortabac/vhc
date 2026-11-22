-- b-modules (P/S03.T08): Cabal-syntax and Cabal on real .cabal files.
-- Reads upstream.tsv (cwd = bench/b/b-modules) and each row's
-- upstream/P-V/P.cabal. Per round: parse, checkPackage, print and
-- re-parse, finalizePD for one platform/compiler, check the result.
-- Prints counts and an FNV-1a hash of all printed text.
module Main (main) where

import Control.Exception (IOException, try)
import Data.Bits (xor)
import qualified Data.ByteString as B
import qualified Data.ByteString.Char8 as B8
import qualified Data.Map.Strict as M
import Data.Word (Word64)
import Distribution.Compiler (AbiTag (NoAbiTag), CompilerFlavor (GHC), CompilerId (..), CompilerInfo, unknownCompilerInfo)
import Distribution.PackageDescription.Check (checkConfiguredPackage, checkPackage, ppPackageCheck)
import Distribution.PackageDescription.Configuration (finalizePD)
import Distribution.PackageDescription.Parsec (parseGenericPackageDescription, runParseResult)
import Distribution.PackageDescription.PrettyPrint (showGenericPackageDescription, showPackageDescription)
import Distribution.Parsec (simpleParsec)
import Distribution.Pretty (prettyShow)
import Distribution.System (Arch (..), OS (..), Platform (..))
import Distribution.Types.ComponentRequestedSpec (ComponentRequestedSpec (..))
import Distribution.Types.Dependency (Dependency, depPkgName, depVerRange)
import Distribution.Types.DependencySatisfaction (DependencySatisfaction (..))
import Distribution.Types.Flag (mkFlagAssignment, showFlagAssignment)
import Distribution.Types.MissingDependencyReason (MissingDependencyReason (..))
import Distribution.Types.PackageName (PackageName, mkPackageName)
import Distribution.Utils.Generic (toUTF8BS)
import Distribution.Version (Version, withinRange)
import Numeric (showHex)
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.IO (hPutStrLn, stderr)

data Acc = Acc
  { warns, errs, checks, unstable, reparseFail, finalOk, missing, cchecks, chars :: !Int,
    hash :: !Word64
  }

-- FNV-1a 64 over the chars.
fnv :: Word64 -> String -> Word64
fnv = foldl' step
  where
    step h c = (h `xor` fromIntegral (fromEnum c)) * 1099511628211

-- addS: count and hash a string, with a 0 as separator.
addS :: Acc -> String -> Acc
addS a s = a {chars = chars a + length s, hash = fnv (hash a) (s ++ "\0")}

type Avail = M.Map PackageName [Version]

-- A subset of GHC 9.14.1's global db.
boot :: [(String, String)]
boot =
  [ ("base", "4.22.0.0"), ("ghc-prim", "0.13.1"), ("ghc-internal", "9.1401.0"),
    ("ghc-bignum", "1.4"), ("integer-gmp", "1.1"), ("array", "0.5.8.0"),
    ("binary", "0.8.9.3"), ("bytestring", "0.12.2.0"), ("containers", "0.8"),
    ("deepseq", "1.5.1.0"), ("directory", "1.3.10.0"), ("exceptions", "0.10.11"),
    ("file-io", "0.1.5"), ("filepath", "1.5.4.0"), ("ghc-boot-th", "9.14.1"),
    ("haskeline", "0.8.3.0"), ("mtl", "2.3.1"), ("os-string", "2.0.8"),
    ("parsec", "3.1.18.0"), ("pretty", "1.1.3.6"), ("process", "1.6.26.1"),
    ("stm", "2.5.3.1"), ("template-haskell", "2.24.0.0"), ("terminfo", "0.4.1.7"),
    ("text", "2.1.3"), ("time", "1.15"), ("transformers", "0.6.1.2"),
    ("unix", "2.8.8.0"), ("rts", "1.0.3")
  ]

ver :: String -> Version
ver s = maybe (error ("bad version " ++ s)) id (simpleParsec s)

-- The hackage rows of upstream.tsv: (pkg, ver).
rows :: B.ByteString -> [(String, String)]
rows t = [(p, v) | l <- lines (B8.unpack t), ("hackage" : p : v : _) <- [words l]]

sat :: Avail -> Dependency -> DependencySatisfaction
sat av d = case M.lookup (depPkgName d) av of
  Nothing -> Unsatisfied MissingPackage
  Just vs
    | any (`withinRange` depVerRange d) vs -> Satisfied
    | otherwise -> Unsatisfied (WrongVersion vs)

-- Round r picks one of four platform/compiler pairs.
target :: Int -> (Platform, CompilerInfo, ComponentRequestedSpec)
target r = (Platform a o, unknownCompilerInfo (CompilerId GHC (ver v)) NoAbiTag, ComponentRequestedSpec (odd r) (even r))
  where
    (a, o, v) = case r `mod` 4 of
      0 -> (X86_64, Linux, "9.14.1")
      1 -> (AArch64, OSX, "9.6.7")
      2 -> (X86_64, Windows, "9.2.8")
      _ -> (I386, FreeBSD, "8.10.7")

-- One file in round r. The round comment at the end keeps rounds from
-- sharing work; the parser ignores it.
one :: Avail -> Int -> Acc -> B.ByteString -> Acc
one av r a0 bs = case runParseResult (parseGenericPackageDescription inp) of
  (ws, Left (_, es)) -> a0 {warns = warns a0 + length ws, errs = errs a0 + length es}
  (ws, Right gpd) ->
    let cs = map ppPackageCheck (checkPackage gpd)
        s = showGenericPackageDescription gpd
        a1 = foldl' addS a0 {warns = warns a0 + length ws, checks = checks a0 + length cs} (cs ++ [s])
        a2 = case snd (runParseResult (parseGenericPackageDescription (toUTF8BS s))) of
          Left _ -> a1 {reparseFail = reparseFail a1 + 1}
          Right g
            | showGenericPackageDescription g /= s -> a1 {unstable = unstable a1 + 1}
            | otherwise -> a1
        (plat, comp, spec) = target r
     in case finalizePD (mkFlagAssignment []) spec (sat av) plat comp [] gpd of
          Right (pd, fa) ->
            let cc = map ppPackageCheck (checkConfiguredPackage pd)
                a3 = a2 {finalOk = finalOk a2 + 1, cchecks = cchecks a2 + length cc}
             in foldl' addS a3 (cc ++ [showPackageDescription pd, showFlagAssignment fa])
          Left ms -> foldl' addS a2 {missing = missing a2 + length ms} (map prettyShow ms)
  where
    inp = bs <> B8.pack ("\n-- round " ++ show r ++ "\n")

die' :: String -> IO a
die' msg = hPutStrLn stderr msg >> exitFailure

readOr :: FilePath -> IO B.ByteString
readOr f = do
  r <- try (B.readFile f) :: IO (Either IOException B.ByteString)
  either (const (die' (f ++ ": missing; run from bench/b/b-modules after make bench-import GROUP=b"))) pure r

main :: IO ()
main = do
  args <- getArgs
  n <- case args of
    [a] | [(x, "")] <- reads a, x >= 1 -> pure (x :: Int)
    _ -> die' "usage: b-modules R"
  rs <- rows <$> readOr "upstream.tsv"
  files <- mapM (\(p, v) -> readOr ("upstream/" ++ p ++ "-" ++ v ++ "/" ++ p ++ ".cabal")) rs
  let av = M.fromListWith (++) [(mkPackageName p, [ver v]) | (p, v) <- boot ++ rs]
      acc0 = Acc 0 0 0 0 0 0 0 0 0 14695981039346656037
      acc = foldl' (\a r -> foldl' (one av r) a files) acc0 [1 .. n]
  putStrLn $
    unwords
      [ k ++ " " ++ v
      | (k, v) <-
          [ ("files", show (length files)),
            ("rounds", show n),
            ("warnings", show (warns acc)),
            ("errors", show (errs acc)),
            ("checks", show (checks acc)),
            ("unstable", show (unstable acc)),
            ("reparse-fail", show (reparseFail acc)),
            ("final-ok", show (finalOk acc)),
            ("missing", show (missing acc)),
            ("cchecks", show (cchecks acc)),
            ("chars", show (chars acc)),
            ("fnv", showHex (hash acc) "")
          ]
      ]
