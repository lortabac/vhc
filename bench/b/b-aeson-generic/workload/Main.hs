{-# LANGUAGE ExistentialQuantification, OverloadedStrings #-}
-- b-aeson-generic (P/S03.T09): our Generic aeson types on 12 files of
-- aeson's benchmark JSON. Per round, per file: decode to our type,
-- change a few fields by round, encode (toEncoding), decode again and
-- check it's equal. Round 1 also checks via Value: toJSON against the
-- input (nulls dropped), and the encoding against toJSON.
-- Prints counts, bytes and an FNV-1a hash.
-- cwd must be bench/b/b-aeson-generic (files from upstream/).
module Main (main) where

import Control.Exception (IOException, try)
import Control.Monad (foldM, when)
import Data.Aeson (FromJSON, ToJSON, Value (..), eitherDecode, eitherDecodeStrict,
                   encode, toJSON)
import qualified Data.Aeson.KeyMap as KM
import Data.Bits (xor)
import qualified Data.ByteString as B
import qualified Data.ByteString.Lazy as BL
import qualified Data.Text as Tx
import qualified Data.Vector as V
import Data.Word (Word64)
import Numeric (showHex)
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.IO (hPutStrLn, stderr)
import qualified AesonGeneric.Geometry as G
import qualified AesonGeneric.GitHub as GH
import qualified AesonGeneric.People as P
import qualified AesonGeneric.Twitter as Tw
import qualified AesonGeneric.WebApp as W

-- file, change by round, record count
data Job = forall a. (FromJSON a, ToJSON a, Eq a) => Job FilePath (Int -> a -> a) (a -> Int)

jobs :: [Job]
jobs = [ Job f bumpSearch (length . Tw.searchResults)
       | f <- [ "twitter1", "twitter10", "twitter20", "twitter50", "twitter100"
              , "jp10", "jp50", "jp100" ] ]
  ++ [ Job "github-issues" bumpIssues length
     , Job "buffer-builder" bumpPeople length
     , Job "geometry" bumpGeo points
     , Job "example" bumpExample (length . W.servlet . W.webApp) ]

dir :: FilePath
dir = "upstream/aeson-2.3.2.0/benchmarks/json-data/"

dropNulls :: Value -> Value
dropNulls (Object o) = Object (KM.map dropNulls (KM.filter (/= Null) o))
dropNulls (Array a) = Array (fmap dropNulls a)
dropNulls v = v

tag :: Int -> Tx.Text
tag r = Tx.pack (" #" ++ show r)

bumpSearch :: Int -> Tw.Search -> Tw.Search
bumpSearch r s = s
  { Tw.searchPage = r
  , Tw.searchCompletedIn = Tw.searchCompletedIn s + fromIntegral r / 1000
  , Tw.searchResults = map (\x -> x { Tw.resText = Tw.resText x <> tag r })
                           (Tw.searchResults s) }

bumpIssues :: Int -> [GH.Issue] -> [GH.Issue]
bumpIssues r = map $ \i -> i { GH.issueComments = GH.issueComments i + r
                             , GH.issueTitle = GH.issueTitle i <> tag r }

bumpPeople :: Int -> [P.Person] -> [P.Person]
bumpPeople r = map $ \p -> p { P.pAge = P.pAge p + r
                             , P.pLatitude = P.pLatitude p + fromIntegral r / 1000
                             , P.pTags = V.snoc (P.pTags p) (tag r) }

bumpGeo :: Int -> G.GeometryDoc -> G.GeometryDoc
bumpGeo r (G.GeometryDoc g) = G.GeometryDoc $ case g of
  G.Point c -> G.Point (map f c)
  G.LineString c -> G.LineString (map (map f) c)
  G.Polygon c -> G.Polygon (map (map (map f)) c)
  G.MultiPolygon c -> G.MultiPolygon (map (map (map (map f))) c)
  where f x = x + fromIntegral r * 1e-6

-- positions
points :: G.GeometryDoc -> Int
points (G.GeometryDoc g) = case g of
  G.Point _ -> 1
  G.LineString c -> length c
  G.Polygon c -> sum (map length c)
  G.MultiPolygon c -> sum (map (sum . map length) c)

bumpExample :: Int -> W.Example -> W.Example
bumpExample r (W.Example w) = W.Example w {
  W.taglib = t { W.taglibLocation = W.taglibLocation t <> tag r } }
  where t = W.taglib w

check :: Bool -> String -> Either String ()
check ok msg = if ok then Right () else Left msg

-- one round of one file: records and the encoding.
-- The Value checks run in round 1 only, so rounds time the generic code.
one :: Int -> Job -> B.ByteString -> Either String (Int, BL.ByteString)
one r (Job _ bump count) raw = do
  let inp = B.replicate (1 + r `mod` 4) 32 <> raw
  t <- eitherDecodeStrict inp
  when (r == 1) $ do
    v0 <- eitherDecodeStrict inp
    check (dropNulls (toJSON t) == dropNulls v0) "toJSON differs from the input"
  let t' = bump r t
      b = encode t'
  t2 <- eitherDecode b
  check (t2 == t') "decode . encode differs"
  when (r == 1) $ do
    v1 <- eitherDecode b
    check (v1 == toJSON t') "toEncoding differs from toJSON"
  return (count t', b)

fnv :: Word64 -> BL.ByteString -> Word64
fnv = BL.foldl' (\h w -> (h `xor` fromIntegral w) * 0x100000001b3)

-- records, bytes in, bytes out, hash
data Acc = Acc !Int !Int !Int !Word64

step :: [(Job, B.ByteString)] -> Acc -> Int -> IO Acc
step js acc0 r = foldM go acc0 js
  where
    go (Acc n i o h) (j@(Job f _ _), raw) = case one r j raw of
      Left e -> hPutStrLn stderr (f ++ ": " ++ e) >> exitFailure
      Right (k, b) -> return $! Acc (n + k) (i + B.length raw)
                                    (o + fromIntegral (BL.length b)) (fnv h b)

load :: Job -> IO B.ByteString
load (Job f _ _) = do
  e <- try (B.readFile (dir ++ f ++ ".json"))
  case e of
    Right b -> return b
    Left err -> do
      hPutStrLn stderr (show (err :: IOException))
      hPutStrLn stderr "run from bench/b/b-aeson-generic after make bench-import GROUP=b"
      exitFailure

main :: IO ()
main = do
  args <- getArgs
  case args of
    [a] | [(rounds, "")] <- reads a, rounds >= (1 :: Int) -> do
      raws <- mapM load jobs
      Acc n i o h <- foldM (step (zip jobs raws)) (Acc 0 0 0 0xcbf29ce484222325) [1 .. rounds]
      putStrLn $ unwords
        [ "files", show (length jobs), "rounds", show rounds, "records", show n
        , "in", show i, "out", show o, "fnv", showHex h "" ]
    _ -> hPutStrLn stderr "usage: b-aeson-generic ROUNDS" >> exitFailure
