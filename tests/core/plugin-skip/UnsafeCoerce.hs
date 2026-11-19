{-# LANGUAGE NoImplicitPrelude, GADTs, MagicHash, PolyKinds, DataKinds #-}
{-# LANGUAGE ScopedTypeVariables, TypeApplications #-}
-- GHC.Internal.Unsafe.Coerce of unit ghc-internal, cut down. The
-- desugarer gives unsafeCoerce# a compulsory unfolding (RepPolyId) and
-- the plugin exports it as nounf (Note [RepPolyId unfoldings]). The
-- desugarer looks up UnsafeEquality and unsafeEqualityProof by known
-- key, so this module must declare them itself.
module GHC.Internal.Unsafe.Coerce
  ( unsafeEqualityProof, UnsafeEquality (..), unsafeCoerce# ) where

import GHC.Internal.Types (TYPE, RuntimeRep)
import GHC.Internal.Err (error)

data UnsafeEquality a b where
  UnsafeRefl :: UnsafeEquality a a

{-# NOINLINE unsafeEqualityProof #-}
unsafeEqualityProof :: forall a b . UnsafeEquality a b
unsafeEqualityProof = case unsafeEqualityProof @a @b of UnsafeRefl -> UnsafeRefl

unsafeCoerce# :: forall (r1 :: RuntimeRep) (r2 :: RuntimeRep)
                        (a :: TYPE r1) (b :: TYPE r2).
                 a -> b
unsafeCoerce# = error "GHC internal error: unsafeCoerce# not unfolded"
