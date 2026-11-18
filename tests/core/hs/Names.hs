{-# LANGUAGE RankNTypes #-}
-- Local names: shadowed binders, local lets and recs with forward
-- references, a nested forall, dictionary arguments, a top-level rec,
-- a re-exported import (an EXPORT outside main).
module Names (shadow, evenOdd, nested, poly, topEven, topOdd, pairUp, fromMaybe) where

import Data.Maybe (fromMaybe)

-- Three x binders: the outer one and one in each where binding. The
-- where gives local lets.
shadow :: Int -> Int
shadow x = f x + f (x + 1)
  where
    f x = x + g x
    g x = x * 2

-- A local rec: ev calls od, which comes after it.
evenOdd :: Int -> Bool
evenOdd n = ev n
  where
    ev 0 = True
    ev k = od (k - 1)
    od 0 = False
    od k = ev (k - 1)

-- A forall nested in an argument type.
nested :: (forall a. a -> a) -> Int
nested f = f 3

-- Dictionary lambdas, and calls with type and dictionary arguments.
poly :: (Show a, Num a) => a -> String
poly x = show (x + 1)

-- A top-level rec: topEven calls topOdd before it is defined. Uses
-- lists, since matching on Int would add an Int# binder.
topEven :: [a] -> Bool
topEven [] = True
topEven (_ : xs) = topOdd xs

topOdd :: [a] -> Bool
topOdd [] = False
topOdd (_ : xs) = topEven xs

-- A local nonrec let used twice, and a char literal.
pairUp :: Char -> (Char, Char)
pairUp c = let d = if c == 'x' then 'y' else c in (d, d)
