-- Derived Show (enum, sum, record, infix con), derived Eq on a sum
-- with fields, Int, Word, Integer, Double, showFFloat, Char escapes.
module Main where

import Numeric (showFFloat, showHex)

-- An enum.
data Color = Red | Green | Blue deriving (Show, Eq, Ord, Enum, Bounded)

-- A sum with fields and a record: its derived Eq calls patError.
data Shape = Circle Double | Rect { w :: Int, h :: Int } deriving (Show, Eq)

-- An infix constructor.
data Op = Int :+: Int deriving Show

main :: IO ()
main = do
  print [minBound .. maxBound :: Color]
  print (Circle 1.5, Rect { w = 2, h = -3 })
  print (3 :+: 4)
  print (Circle 1 == Circle 1, Rect 1 2 == Rect 1 3, Circle 1 == Rect 1 1)
  print (42 :: Int, minBound :: Int, maxBound :: Word)
  print (2 ^ 100 :: Integer, negate (3 ^ 40) :: Integer)
  print (0.1 :: Double, 1.0e-2 :: Double, 1 / 0 :: Double, 123456.789 :: Double)
  putStrLn (showFFloat (Just 3) (3.14159 :: Double) "")
  putStrLn (showHex (255 :: Int) "")
  print "tab\there \"q\" \1234 \DEL é"
  print 'x'
  print (Just (Left (1 :: Int)) :: Maybe (Either Int Bool))
