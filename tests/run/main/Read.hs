-- read and reads: Int, lists, tuples, a derived Read, Double, Integer.
module Main where

-- A sum with derived Read.
data T = A | B Int deriving (Show, Read)

main :: IO ()
main = do
  print (read "42" :: Int)
  print (read " [1,2,3] " :: [Int])
  print (read "(1,\"x\")" :: (Int, String))
  print (read "B 7" :: T)
  print (reads "12 rest" :: [(Int, String)])
  print (read "3.5" :: Double)
  print (read "123456789012345678901234567890" :: Integer)
