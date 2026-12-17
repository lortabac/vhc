-- A deep non-tail recursion under +RTS -K1m -RTS (StackOverflow.args)
-- gets StackOverflow, an async exception thrown to the thread itself.
-- main catches it and prints its show. Then the stack is back to
-- shallow: a short recursion is fine.
--
-- Each frame of deep runs work, a loop of 100 steps: so the way down
-- takes about 100 ticks per frame, and VHC's check (once per part of
-- a slice, a part being about 1M ticks here) sees the stack past
-- 1 MB long before the bottom, at -O0 and -O1, whatever start-up
-- took.
module Main where

import Control.Exception

work :: Int -> Int
work n = go (100 :: Int) n
  where
    go 0 a = a
    go i a = go (i - 1) ((a * 31 + i) `rem` 7)
{-# NOINLINE work #-}

deep :: Int -> Int
deep 0 = 0
deep n = work n + deep (n - 1)
{-# NOINLINE deep #-}

main :: IO ()
main = do
  catch (evaluate (deep 10000000) >>= print)
        (\e -> putStrLn ("Died: " ++ show (e :: AsyncException)))
  print (deep 1000)
