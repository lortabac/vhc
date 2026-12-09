-- More stdout than one buffer holds, block buffered (stdout is a
-- file), then a line longer than a buffer.
module Main where

main :: IO ()
main = do
  mapM_ print [1 .. 5000 :: Int]
  putStrLn (concatMap show [1 .. 3000 :: Int])
