-- vhc: -O1
-- Optimization facts (spec 6.1, Binders, Rules). Every user pragma,
-- an INLINE on a where binder, an INLINABLE loop breaker, a join point
-- in a template. RULES on a function of this module and on an imported
-- one. A SPECIALISE of a function of this module, dfuns, a default
-- method. GHC warns that the rules may never fire: that's fine here.
module Facts
  ( inl
  , inl1
  , con
  , able
  , count
  , noinl2
  , noinl
  , opq
  , outer
  , pick
  , spec
  , T (..)
  , Two (..)
  , One (..)
  ) where

-- INLINE: (sat-args=1), a StableUser unfolding.
inl :: Int -> Int
inl x = x + 1
{-# INLINE inl #-}

-- INLINE with a phase: (after 1).
inl1 :: Int -> Int -> Int
inl1 x y = x * y
{-# INLINE [1] inl1 #-}

-- INLINE CONLIKE.
con :: Int -> Maybe Int
con x = Just x
{-# INLINE CONLIKE con #-}

-- INLINABLE: GHC sets TopLvl=False on its unfolding.
able :: Num a => a -> a
able x = x * x + x
{-# INLINABLE able #-}

-- INLINABLE and recursive: a loop breaker, so only realIdUnfolding
-- has its unfolding.
count :: Int -> Int
count 0 = 0
count n = count (n - 1) + 1
{-# INLINABLE count #-}

-- NOINLINE with a phase: (before 2).
noinl2 :: Int -> Int
noinl2 x = x - 1
{-# NOINLINE [~2] noinl2 #-}

-- NOINLINE: never.
noinl :: Int -> Int
noinl x = x * 2
{-# NOINLINE noinl #-}

-- OPAQUE: never.
opq :: Int -> Int
opq x = x + 3
{-# OPAQUE opq #-}

-- An INLINE on a recursive where binder: its template is a letrec
-- that uses x, from outside go.
outer :: Int -> Int -> Int
outer x y = go y
  where
    go 0 = x
    go n = go (n - 1)
    {-# INLINE go #-}

-- An INLINE with a join point j: the template has one too, so the
-- verbose count is one more than -ddump-ds says.
pick :: Bool -> Int -> Int
pick b n = case b of
  True -> j (n + 1)
  False -> j (n - 1)
  where
    j m = m * m + n
{-# INLINE pick #-}

-- A rule on a function of this module, with forall binders and a phase. It sits
-- on noinl's IdInfo.
{-# RULES "facts/noinl" [1] forall a b. noinl (a + b) = noinl a + noinl b #-}

-- A rule on an imported function: in mg_rules, an orphan.
{-# RULES "facts/rev" forall xs. reverse (reverse xs) = xs #-}

-- SPECIALISE on a function of this module: a $sspec binding and a USPEC rule
-- on spec.
spec :: Num a => a -> a
spec x = x + x * 2
{-# SPECIALISE spec :: Int -> Int #-}

data T = A | B

-- A DFunUnfolding.
instance Show T where
  show A = "A"
  show B = "B"

-- A default method: $dmm2 has a Compulsory unfolding. The instance's
-- m2 calls it.
class Two a where
  m1 :: a -> Int
  m2 :: a -> Int
  m2 x = m1 x + 1

instance Two T where
  m1 _ = 0

-- A unary class: its dfun has a StableSystem CoreUnfolding, not a
-- DFunUnfolding.
class One a where
  one :: a -> a

instance One T where
  one x = x
