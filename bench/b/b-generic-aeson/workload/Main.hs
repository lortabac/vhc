{-# LANGUAGE OverloadedStrings #-}
-- b-generic-aeson (P/S03.T04): telegram-bot-api's JSON instances.
-- Each round makes N updates as JSON from a seed, decodes them to
-- [Update], encodes, decodes and encodes again, and checks both
-- encodings are equal. Prints counts, bytes and an FNV-1a hash.
module Main (main) where

import Data.Aeson (Value, eitherDecode, encode, object, (.=))
import Data.Aeson.Types (Pair)
import Data.Bits (shiftR, xor)
import qualified Data.ByteString.Lazy as BL
import Data.Maybe (isJust)
import qualified Data.Text as T
import Data.Word (Word64)
import Numeric (showHex)
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.IO (hPutStrLn, stderr)
import qualified Telegram.Bot.API as TG

-- rnd s i k: a number from seed s, item i, field k (splitmix64's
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

opt :: Bool -> [Pair] -> [Pair]
opt b ps = if b then ps else []

oneOf :: Word64 -> Int -> Int -> [T.Text] -> T.Text
oneOf s i k xs = xs !! pick s i k (length xs)

tshow :: Int -> T.Text
tshow = T.pack . show

wordList :: [T.Text]
wordList = ["hello","bot","/start","#news","@alice","naïve","мир","日本","🎉",
            "a\"quote","back\\slash","tab\there","line\nbreak","ok","price: 42",
            "https://example.org/x?y=1"]

sentence :: Word64 -> Int -> Int -> T.Text
sentence s i k = T.unwords [ oneOf s i (k * 64 + j) wordList
                           | j <- [1 .. 3 + pick s i k 12] ]

user :: Word64 -> Int -> Int -> Value
user s i k = object $
  [ "id" .= (1000 + r 0 1000000), "is_bot" .= (r 1 8 == 0)
  , "first_name" .= sentence s i (k * 8 + 2) ]
  ++ opt (r 3 2 == 0) ["username" .= ("u" <> tshow (r 4 99999))]
  ++ opt (r 5 3 == 0) ["language_code" .= oneOf s i (k * 8 + 6) ["en","it","ru","ja"]]
  where r f n = pick s i (k * 8 + f) n

chatTypes :: [T.Text]
chatTypes = ["private","group","supergroup","channel"]

chat :: T.Text -> Word64 -> Int -> Int -> Value
chat ty s i k = object $
  [ "id" .= (if ty == "private" then cid else negate cid), "type" .= ty ]
  ++ opt (ty /= "private") ["title" .= sentence s i (k * 4 + 1)]
  where cid = 1 + pick s i (k * 4) 1000000000

entity :: Word64 -> Int -> Int -> Value
entity s i k = object
  [ "type" .= oneOf s i (k * 4) ["mention","hashtag","bot_command","url",
                                 "bold","italic","code","pre"]
  , "offset" .= pick s i (k * 4 + 1) 50, "length" .= (1 + pick s i (k * 4 + 2) 10) ]

photo :: Word64 -> Int -> Int -> Value
photo s i k = object
  [ "file_id" .= ("AgAD" <> tshow (r 0 1000000)), "file_unique_id" .= ("AQAD" <> tshow (r 1 100000))
  , "width" .= (90 + r 2 1200), "height" .= (90 + r 3 1200), "file_size" .= (1000 + r 4 200000) ]
  where r f n = pick s i (k * 8 + f) n

button :: Word64 -> Int -> Int -> Value
button s i k = object
  [ "text" .= sentence s i (k * 2)
  , "callback_data" .= ("cb:" <> tshow (pick s i (k * 2 + 1) 10000)) ]

-- d: how deep reply_to_message can go.
message :: Int -> Word64 -> Int -> Int -> [Pair]
message d s i k =
  [ "message_id" .= r 0 1000000, "date" .= (1700000000 + r 1 10000000)
  , "chat" .= chat (oneOf s i (k * 32 + 2) chatTypes) s i (k * 32 + 2)
  , "text" .= sentence s i (k * 32 + 3)
  , "entities" .= [ entity s i (k * 32 + 4 + j) | j <- [1 .. r 4 4] ] ]
  ++ opt (r 5 4 /= 0) ["from" .= user s i (k * 32 + 9)]
  ++ opt (d > 0 && r 6 3 == 0) ["reply_to_message" .= object (message (d - 1) s i (k * 32 + 10))]
  ++ opt (r 7 4 == 0) ["photo" .= [ photo s i (k * 32 + 11 + j) | j <- [0 .. r 8 3] ]]
  ++ opt (r 9 5 == 0)
       ["location" .= object [ "latitude" .= deg (r 14 18000 - 9000)
                             , "longitude" .= deg (r 15 36000 - 18000) ]]
  ++ opt (r 16 3 == 0)
       ["reply_markup" .= object ["inline_keyboard" .=
          [ [ button s i (k * 32 + 17 + j * 2 + c) | c <- [0, 1] ] | j <- [0 .. r 21 3] ]]]
  where r f n = pick s i (k * 32 + f) n

deg :: Int -> Double
deg x = fromIntegral x / 100

without :: [Pair] -> [Pair]
without = filter (\(key, _) -> key /= "from" && key /= "chat")

edited, post, callback, inline :: Word64 -> Int -> Value
edited s i = object (message 1 s i 1 ++ ["edit_date" .= (1710000000 + pick s i 2 100000)])

post s i = object $ without (message 0 s i 1) ++
  [ "chat" .= chat "channel" s i 3, "sender_chat" .= chat "channel" s i 3
  , "author_signature" .= sentence s i 4 ]

callback s i = object
  [ "id" .= ("q" <> tshow (pick s i 1 100000000)), "from" .= user s i 2
  , "chat_instance" .= tshow (pick s i 3 1000000000), "data" .= ("cb:" <> tshow (pick s i 4 10000))
  , "message" .= object (message 0 s i 5) ]

inline s i = object $
  [ "id" .= ("iq" <> tshow (pick s i 1 100000000)), "from" .= user s i 2
  , "query" .= sentence s i 3, "offset" .= tshow (10 * pick s i 4 10)
  , "chat_type" .= oneOf s i 5 ("sender" : chatTypes) ]
  ++ opt (pick s i 6 3 == 0)
       ["location" .= object [ "latitude" .= deg (pick s i 7 9000)
                             , "longitude" .= deg (pick s i 8 18000) ]]

update :: Word64 -> Int -> Value
update s i = object ["update_id" .= i, key .= v]
  where (key, v) = case pick s i 0 5 of
          0 -> ("message", object (message 1 s i 1))
          1 -> ("edited_message", edited s i)
          2 -> ("channel_post", post s i)
          3 -> ("callback_query", callback s i)
          _ -> ("inline_query", inline s i)

roundTrip :: [Value] -> Either String (BL.ByteString, [TG.Update])
roundTrip vs = do
  us <- eitherDecode (encode vs)
  let b1 = encode (us :: [TG.Update])
  us2 <- eitherDecode b1
  if encode (us2 :: [TG.Update]) == b1 then Right (b1, us2)
    else Left "the second encoding differs"

fnv :: Word64 -> BL.ByteString -> Word64
fnv = BL.foldl' (\h w -> (h `xor` fromIntegral w) * 0x100000001b3)

-- updates, bytes, hash, then the count per kind
data Acc = Acc !Int !Int !Word64 !Int !Int !Int !Int !Int

step :: Int -> Acc -> Word64 -> IO Acc
step n (Acc u b h c1 c2 c3 c4 c5) s =
  case roundTrip [ update s i | i <- [1 .. n] ] of
    Left e -> hPutStrLn stderr e >> exitFailure
    Right (b1, us) -> do
      let cnt f = length (filter (isJust . f) us)
      return $! Acc (u + length us) (b + fromIntegral (BL.length b1)) (fnv h b1)
        (c1 + cnt TG.updateMessage) (c2 + cnt TG.updateEditedMessage)
        (c3 + cnt TG.updateChannelPost) (c4 + cnt TG.updateCallbackQuery)
        (c5 + cnt TG.updateInlineQuery)

loop :: Int -> Acc -> [Word64] -> IO Acc
loop _ acc [] = return acc
loop n acc (s : ss) = step n acc s >>= \acc' -> loop n acc' ss

main :: IO ()
main = do
  args <- getArgs
  case map read args of
    [r, n] | r > 0, n > 0 -> do
      Acc u b h c1 c2 c3 c4 c5 <- loop n (Acc 0 0 0xcbf29ce484222325 0 0 0 0 0)
                                         (map fromIntegral [1 .. r])
      putStrLn ("updates " ++ show u ++ " bytes " ++ show b ++ " fnv " ++ showHex h "")
      putStrLn (unwords ["message", show c1, "edited", show c2, "channel", show c3,
                         "callback", show c4, "inline", show c5])
    _ -> hPutStrLn stderr "usage: b-generic-aeson ROUNDS N" >> exitFailure
