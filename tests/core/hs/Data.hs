-- vhc: -O1
-- A data type and a function that matches on it.
module Data (Shape (..), area) where

data Shape = Empty | Square Int | Rect Int Int

area :: Shape -> Int
area Empty = 0
area (Square s) = s * s
area (Rect w h) = w * h
