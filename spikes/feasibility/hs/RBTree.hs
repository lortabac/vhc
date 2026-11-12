-- Okasaki red-black tree: insert 2^20 LCG keys, then look them all up.
module Main (main) where

data Color = R | B
data Tree = E | T Color Tree Int Tree

member :: Int -> Tree -> Bool
member _ E = False
member x (T _ a y b)
  | x < y     = member x a
  | x > y     = member x b
  | otherwise = True

balance :: Color -> Tree -> Int -> Tree -> Tree
balance B (T R (T R a x b) y c) z d = T R (T B a x b) y (T B c z d)
balance B (T R a x (T R b y c)) z d = T R (T B a x b) y (T B c z d)
balance B a x (T R (T R b y c) z d) = T R (T B a x b) y (T B c z d)
balance B a x (T R b y (T R c z d)) = T R (T B a x b) y (T B c z d)
balance c a x b = T c a x b

insert :: Int -> Tree -> Tree
insert x s = case ins s of
               T _ a y b -> T B a y b
               E         -> E
  where
    ins E = T R E x E
    ins t@(T c a y b)
      | x < y     = balance c (ins a) y b
      | x > y     = balance c a y (ins b)
      | otherwise = t

next :: Int -> Int
next s = (s * 69069 + 1) `mod` 16777216

build :: Int -> Int -> Tree -> Tree
build 0 _ t = t
build n s t = build (n - 1) (next s) (insert s t)

count :: Int -> Int -> Tree -> Int -> Int
count 0 _ _ acc = acc
count n s t acc = count (n - 1) (next s) t (if member s t then acc + 1 else acc)

main :: IO ()
main = do
  let n = 1000000
      t = build n 42 E
  print (count n 42 t 0)
