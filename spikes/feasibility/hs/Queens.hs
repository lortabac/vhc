-- N-queens, explicit recursion, lazy list of solutions.
module Main (main) where

safe :: Int -> Int -> [Int] -> Bool
safe _ _ []     = True
safe q d (c:cs) = q /= c && abs (q - c) /= d && safe q (d + 1) cs

queens :: Int -> [[Int]]
queens n = go n
  where
    go 0 = [[]]
    go k = extend (go (k - 1))
    extend []         = []
    extend (qs:qss)   = place 1 qs (extend qss)
    place q qs rest
      | q > n         = rest
      | safe q 1 qs   = (q : qs) : place (q + 1) qs rest
      | otherwise     = place (q + 1) qs rest

main :: IO ()
main = print (length (queens 13))
