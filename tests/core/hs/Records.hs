-- vhc: -O1
{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE NoFieldSelectors #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE PatternSynonyms #-}
-- Field names. A, B and N share the label foo, and P's field x sits
-- next to the function x. Each field's selector gets its own
-- $fld:PARENT:LABEL name. The pattern synonym's fields are exported
-- with P. Their selectors are placeholders: NoFieldSelectors makes
-- them unit bindings.
module Records
  ( A (..)
  , B (..)
  , N (..)
  , P (.., Pt, px, py)
  , x
  , getFoo
  , setX
  ) where

data A = A {foo :: Int, bar :: Int}

data B = B {foo :: Bool}

newtype N = N {foo :: Char}

data P = P {x :: Int, y :: Int}

x :: Int -> Int
x n = n + 1

pattern Pt :: Int -> Int -> P
pattern Pt {px, py} = P px py

-- A field selection: a HasField dictionary built from A's foo.
getFoo :: A -> Int
getFoo a = a.foo

-- A record update.
setX :: P -> P
setX p = p {x = 0}
