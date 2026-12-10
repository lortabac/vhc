{-# LANGUAGE StaticPointers #-}
-- static, deRefStaticPtr, staticKey, unsafeLookupStaticPtr.
module Main where

import GHC.StaticPtr

-- The function behind the static pointer.
sq :: Int -> Int
sq x = x * x

main :: IO ()
main = do
  let p = static sq
  print (deRefStaticPtr p 7)
  r <- unsafeLookupStaticPtr (staticKey p)
  case r of
    Just q -> print ((deRefStaticPtr q :: Int -> Int) 5)
    Nothing -> putStrLn "not found"
  ks <- staticPtrKeys
  print (not (null ks))
