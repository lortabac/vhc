-- Data.Bits on Int and the sized Int and Word types; wrap-around.
module Main where

import Data.Bits
import Data.Int
import Data.Word

main :: IO ()
main = do
  print (popCount (255 :: Int), shiftL 1 10 :: Int, shiftR (-16) 2 :: Int,
         complement 0 :: Word8)
  print ((0xF0 .&. 0x3C) :: Int, xor 5 3 :: Int, testBit (5 :: Int) 2,
         countLeadingZeros (1 :: Word16))
  print (fromIntegral (300 :: Int) :: Word8, fromIntegral (200 :: Int) :: Int8,
         maxBound :: Int16, minBound :: Int64)
  print ((maxBound :: Int32) + 1, (250 :: Word8) + 10, rotateL (0x81 :: Word8) 1,
         countTrailingZeros (8 :: Word64))
  print (div (-7) 2 :: Int8, quot (-7) 2 :: Int8,
         mod (fromIntegral (-7 :: Int) :: Word32) 2, finiteBitSize (0 :: Int))
