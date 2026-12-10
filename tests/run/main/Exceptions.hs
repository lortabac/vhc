-- try, catch, evaluate, error, div by zero, bracket, finally, mask_.
module Main where

import Control.Exception
import System.IO

main :: IO ()
main = do
  r <- try (evaluate (1 `div` (0 :: Int)))
  case r of
    Left e -> putStrLn ("caught: " ++ show (e :: ArithException))
    Right v -> print v
  r2 <- try (evaluate (error "boom" :: Int))
  case r2 of
    Left (ErrorCall m) -> putStrLn ("error: " ++ m)
    Right v -> print v
  throwIO (userError "uh") `catch` \e -> putStrLn ("io: " ++ show (e :: IOException))
  putStrLn "body" `finally` putStrLn "finally"
  _ <- bracket (putStrLn "acquire" >> pure 5) (\_ -> putStrLn "release")
         (\x -> print (x + 1 :: Int) >> pure x)
  m <- mask_ getMaskingState
  print m
  print =<< getMaskingState
  hFlush stdout
