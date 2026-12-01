-- vhc-run: inl noinl lz one rw ptrEq ptrNe overflow underflow
{-# LANGUAGE NoImplicitPrelude, MagicHash #-}
-- The Magic functions are plain bindings in the 11 modules. Also
-- PtrEq and the overflow and underflow exceptions.
module Magic where

import GHC.Internal.Types
import GHC.Internal.Prim
import GHC.Internal.Magic
import GHC.Internal.Prim.PtrEq (reallyUnsafePtrEquality)
import GHC.Internal.Prim.Exception (raiseOverflow, raiseUnderflow)

inc :: Int -> Int
inc (I# n) = I# (n +# 1#)

inl :: Int
inl = inline inc (I# 1#)

noinl :: Int
noinl = noinline inc (I# 5#)

lz :: Int
lz = lazy (I# 7#)

one :: Int
one = oneShot inc (I# 2#)

rw :: Int
rw = runRW# (\s -> case s of _ -> I# 9#)

ptrEq :: Int
ptrEq = let x = I# 3# in I# (reallyUnsafePtrEquality x x)

ptrNe :: Int
ptrNe = I# (reallyUnsafePtrEquality inl noinl)

overflow :: Int
overflow = raiseOverflow

underflow :: Int
underflow = raiseUnderflow
