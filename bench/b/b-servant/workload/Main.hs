{-# LANGUAGE OverloadedStrings #-}
-- b-servant (P/S03.T05): servant-server's routing, parsing and rendering.
-- Each round makes a fresh Api.app and sends it N requests made from a
-- seed, in process (Network.Wai.Test, no sockets). Prints counts,
-- bytes, the count per status and an FNV-1a hash of statuses, headers
-- and bodies.
module Main (main) where

import Api.Server (app)
import Control.Monad (foldM)
import Data.Bits (shiftR, xor)
import qualified Data.ByteString as B
import qualified Data.ByteString.Char8 as B8
import qualified Data.ByteString.Lazy as BL
import qualified Data.CaseInsensitive as CI
import qualified Data.Map.Strict as M
import Data.Word (Word64, Word8)
import Network.HTTP.Types (Header, statusCode)
import Network.Wai (defaultRequest, requestHeaders, requestMethod)
import Network.Wai.Test (SRequest (..), SResponse (..), runSession, setPath, srequest)
import Numeric (showHex)
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.IO (hPutStrLn, stderr)
import Text.Read (readMaybe)

-- rnd s i k: a number from seed s, request i, field k (splitmix64's
-- finaliser, no state).
rnd :: Word64 -> Int -> Int -> Word64
rnd s i k = mix (s * 0x9e3779b97f4a7c15 + fromIntegral i * 0xbf58476d1ce4e5b9
                 + fromIntegral k * 0x94d049bb133111eb)

mix :: Word64 -> Word64
mix z0 = z3
  where z1 = (z0 `xor` (z0 `shiftR` 30)) * 0xbf58476d1ce4e5b9
        z2 = (z1 `xor` (z1 `shiftR` 27)) * 0x94d049bb133111eb
        z3 = z2 `xor` (z2 `shiftR` 31)

-- in [0, n)
pick :: Word64 -> Int -> Int -> Int -> Int
pick s i k n = fromIntegral (rnd s i k `mod` fromIntegral n)

-- method, path with query, headers, body
data Req = Req B.ByteString B.ByteString [Header] B.ByteString

toS :: Req -> SRequest
toS (Req m p hs b) =
  SRequest (setPath defaultRequest { requestMethod = m, requestHeaders = hs } p) (BL.fromStrict b)

-- One of 57 templates, with numbers from the seed. Most are valid
-- calls over every endpoint; the last 11 are bad on purpose (404, 405,
-- 400, 415, 406, 401, 500). Ids hit both existing and missing items.
reqFor :: Word64 -> Int -> Req
reqFor s i = case pick s i 0 57 of
  0 -> get "/items"
  1 -> get ("/items?sort=name&limit=" <> num 1 25)
  2 -> get ("/items?sort=price&offset=" <> num 1 50 <> "&limit=5")
  3 -> get "/items/count"
  4 -> get "/items/stats"
  5 -> get ("/items/search?q=item-" <> num 1 10 <> "&tag=red")
  6 -> get ("/items/search?q=" <> num 1 10 <> "&tag=red&tag=small")
  7 -> send "POST" "/items" newItem
  8 -> get ("/items/" <> itemId)
  9 -> send "PUT" ("/items/" <> itemId) newItem
  10 -> Req "DELETE" ("/items/" <> num 1 100 <> "0") json ""
  11 -> get ("/items/" <> itemId <> "/tags")
  12 -> send "POST" ("/items/" <> itemId <> "/tags") ("[\"t" <> num 2 9 <> "\",\"new\"]")
  13 -> Req "GET" ("/items/" <> itemId <> "/price") plain ""
  14 -> send "PATCH" ("/items/" <> itemId <> "/price") (num 2 2000)
  15 -> get ("/items/" <> itemId <> "/lookup")
  16 -> get ("/users?role=" <> oneOf 1 ["admin", "staff", "guest", "root"])
  17 -> get ("/users/" <> num 1 10)
  18 -> Req "GET" ("/users/" <> num 1 10 <> "/name") plain ""
  19 -> get ("/users/" <> num 1 10 <> "/friends?limit=" <> num 2 25)
  20 -> Req "GET" "/users/me" (("X-User", num 1 10) : json) ""
  21 -> Req "GET" "/users/login" (auth : json) ""
  22 -> Req "GET" ("/users/secret/" <> num 2 1000) (auth : json) ""
  23 -> get ("/math/add/" <> num 1 100000 <> "/-" <> num 2 1000)
  24 -> get ("/math/mul/" <> num 1 100000 <> "/" <> num 2 100000)
  25 -> get ("/math/gcd/" <> num 1 100000 <> "/" <> num 2 100000)
  26 -> get ("/math/fib/" <> num 1 95)
  27 -> get ("/math/collatz/" <> num 1 2000)
  28 -> get ("/math/primes?upto=" <> num 1 300)
  29 -> get ("/math/range?from=" <> num 1 100 <> "&to=" <> num 2 400 <> "&step=" <> num 3 8)
  30 -> send "POST" "/math/sum" ("[1,2," <> num 1 1000 <> ",-7]")
  31 -> Req "GET" ("/text/reverse/h%C3%A9llo%20" <> num 1 1000) plain ""
  32 -> get ("/text/upper?s=caf%C3%A9+" <> num 1 1000)
  33 -> Req "GET" ("/text/repeat/ab" <> num 1 10 <> "/" <> num 2 55) plain ""
  34 -> Req "POST" "/text/words" (("Content-Type", "text/plain;charset=utf-8") : json)
          ("the quick  brown fox " <> num 1 100)
  35 -> send "POST" "/text/count" ("\"a b A c b a " <> num 1 5 <> "\"")
  36 -> get ("/text/echo/a/b%20c/" <> num 1 100)
  37 -> Req "GET" "/health" plain ""
  38 -> get "/version"
  39 -> get (oneOf 1 ["/flags", "/flags?verbose", "/flags?verbose&dry", "/flags?dry=true"])
  40 -> Req "GET" "/headers" (("X-Req", "v" <> num 1 100) : json) ""
  41 -> get ("/status/" <> oneOf 1 ["200", "302", "402", "409", "418", "422", "503", "999"])
  42 -> send "POST" "/echo" ("{\"a\":[1,2,{\"b\":null}],\"n\":" <> num 1 1000 <> ",\"s\":\"x\"}")
  43 -> get "/v2/notes"
  44 -> get ("/v2/notes/" <> num 1 30)
  45 -> send "POST" "/v2/notes" ("\"note " <> num 1 1000 <> "\"")
  46 -> get ("/nope/" <> num 1 10)
  47 -> Req "DELETE" "/health" plain ""
  48 -> get "/items/abc"
  49 -> send "POST" "/items" "{\"name\":"
  50 -> Req "POST" "/math/sum" json "[1,2]"
  51 -> Req "GET" "/version" [("Accept", "text/html")] ""
  52 -> get "/math/primes"
  53 -> get "/headers"
  54 -> get "/users/login"
  55 -> get "/fail"
  _ -> get "/math/primes?upto=5000"
  where
    get p = Req "GET" p json ""
    send m p b = Req m p (("Content-Type", "application/json") : json) b
    json = [("Accept", "application/json")]
    plain = [("Accept", "text/plain")]
    num k n = B8.pack (show (pick s i k n))
    oneOf k xs = xs !! pick s i k (length xs)
    itemId = num 1 120
    newItem = "{\"name\":\"w" <> num 3 100 <> "\",\"tags\":[\"x\",\"y\"],\"price\":"
              <> num 4 1000 <> ",\"qty\":" <> num 5 10 <> "}"
    auth = ("Authorization", oneOf 6 [ "Basic YWxpY2U6c2VjcmV0", "Basic Ym9iOmh1bnRlcjI="
                                     , "Basic YWxpY2U6d3Jvbmc=", "Basic Y2Fyb2w6eA==" ])

-- requests, body bytes, hash, count per status
data Acc = Acc !Int !Int !Word64 !(M.Map Int Int)

byte :: Word64 -> Word8 -> Word64
byte h w = (h `xor` fromIntegral w) * 0x100000001b3

fnvB :: Word64 -> B.ByteString -> Word64
fnvB = B.foldl' byte

-- hash: the code, 0, each header (name, ':', value, 0), the body, 0xff
add :: Acc -> SResponse -> Acc
add (Acc n b h m) (SResponse st hs body) =
  Acc (n + 1) (b + fromIntegral (BL.length body)) h3 (M.insertWith (+) c 1 m)
  where c = statusCode st
        h1 = byte (fnvB h (B8.pack (show c))) 0
        h2 = foldl (\x (k, v) -> byte (fnvB (byte (fnvB x (CI.original k)) 58) v) 0) h1 hs
        h3 = byte (BL.foldl' byte h2 body) 0xff

oneRound :: Int -> Acc -> Word64 -> IO Acc
oneRound n acc s = do
  a <- app
  runSession (foldM (\ac i -> do r <- srequest (toS (reqFor s i)); pure $! add ac r) acc [1 .. n]) a

main :: IO ()
main = do
  args <- getArgs
  case mapM readMaybe args of
    Just [r, n] | r > 0, n > 0 -> do
      Acc q b h m <- foldM (oneRound n) (Acc 0 0 0xcbf29ce484222325 M.empty)
                           (map fromIntegral [1 .. r])
      putStrLn ("requests " ++ show q ++ " bytes " ++ show b ++ " fnv " ++ showHex h "")
      putStrLn (unwords ("status" : [ show k ++ ":" ++ show v | (k, v) <- M.toList m ]))
    _ -> hPutStrLn stderr "usage: b-servant ROUNDS N" >> exitFailure
