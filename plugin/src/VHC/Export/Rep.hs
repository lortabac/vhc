-- | REP of a binder (spec 6.1, Representations).
module VHC.Export.Rep
  ( repOfType
  ) where

import Data.Foldable (toList)

import GHC.Builtin.Types
  ( boxedRepDataConTyCon
  , liftedDataConTyCon
  , promotedConsDataCon
  , promotedNilDataCon
  , sumRepDataConTyCon
  , tupleRepDataConTyCon
  , unliftedDataConTyCon
  , vecRepDataConTyCon
  )
import GHC.Core.TyCo.Rep (Type)
import GHC.Core.TyCon (PrimRep (..), PromDataConInfo (..), tyConPromDataConInfo)
import GHC.Core.Type (kindRep_maybe, splitTyConApp_maybe, typeKind)
import GHC.Types.Basic (Levity (..))
import GHC.Types.RepType
  ( SlotTy (..)
  , typePrimRep_maybe
  , ubxSumRepType
  )

import qualified VHC.Export.Core as Core

{- Note [The rep cross-check]

repOfType checks the rep it builds against GHC's typePrimRep_maybe.
Both sides are flat lists: tuples are concatenated, a sum is its slots
and zero is nothing. So the check catches a wrong primitive rep or slot
but not tuple nesting, a dropped zero part, a 1-tuple printed as its
item, or a wrong printed name. Those are covered by the goldens
(tests/core/hs/Reps.hs), not by the check.

The order of the calls matters. kindRep_maybe runs first, because
typePrimRep_maybe panics on a kind that is not TYPE or CONSTRAINT.
runtimeRep runs before typePrimRep_maybe, so our levity, VecRep and
rep-variable errors fire before GHC's prim_rep_fun, which can panic on
them (and gives BoxedRep Nothing for a levity variable, not Nothing).
-}

-- | The REP of a binder of this type, from the RuntimeRep of its kind
-- (GHC's getRuntimeRep_maybe, which GHC.Core.Type does not export).
-- Then it checks that the flattened rep matches GHC's
-- typePrimRep_maybe (Note [The rep cross-check]).
repOfType :: Type -> Either String Core.Rep
repOfType ty = case kindRep_maybe (typeKind ty) of
  Nothing -> Left "its kind is not TYPE or CONSTRAINT"
  Just r -> do
    rep <- runtimeRep r
    case typePrimRep_maybe ty of
      Just prs
        | prs == flatten rep -> Right rep
        | otherwise ->
            Left "internal: representation does not match GHC's typePrimRep"
      Nothing -> Left unknown

-- | The REP of a RuntimeRep type. splitTyConApp_maybe sees through
-- synonyms such as LiftedRep and ZeroBitRep.
runtimeRep :: Type -> Either String Core.Rep
runtimeRep r = case splitTyConApp_maybe r of
  Just (tc, args)
    | tc == boxedRepDataConTyCon, [lev] <- args -> levity lev
    | tc == tupleRepDataConTyCon, [rs] <- args -> do
        reps <- traverse runtimeRep =<< promotedList rs
        Right (if null reps then Core.Zero else Core.Tuple reps)
    | tc == sumRepDataConTyCon, [rs] <- args -> do
        reps <- traverse runtimeRep =<< promotedList rs
        Core.Sum <$> traverse slotRep (toList (ubxSumRepType (map flatten reps)))
    | tc == vecRepDataConTyCon -> Left vecRep
    | [] <- args, RuntimeRep f <- tyConPromDataConInfo tc, [p] <- f [] -> primRep p
  _ -> Left unknown

-- | The argument of BoxedRep.
levity :: Type -> Either String Core.Rep
levity lev = case splitTyConApp_maybe lev of
  Just (tc, [])
    | tc == liftedDataConTyCon -> Right Core.Lifted
    | tc == unliftedDataConTyCon -> Right Core.Unlifted
  _ -> Left "its representation is levity-polymorphic"

-- | The items of a promoted list such as '[IntRep, WordRep].
promotedList :: Type -> Either String [Type]
promotedList t = case splitTyConApp_maybe t of
  Just (tc, [_, x, xs]) | tc == promotedConsDataCon -> (x :) <$> promotedList xs
  Just (tc, [_]) | tc == promotedNilDataCon -> Right []
  _ -> Left unknown

-- | A simple RuntimeRep constructor (IntRep, AddrRep, ...).
primRep :: PrimRep -> Either String Core.Rep
primRep p = case p of
  IntRep -> Right Core.RInt
  Int8Rep -> Right Core.RInt8
  Int16Rep -> Right Core.RInt16
  Int32Rep -> Right Core.RInt32
  Int64Rep -> Right Core.RInt64
  WordRep -> Right Core.RWord
  Word8Rep -> Right Core.RWord8
  Word16Rep -> Right Core.RWord16
  Word32Rep -> Right Core.RWord32
  Word64Rep -> Right Core.RWord64
  AddrRep -> Right Core.RAddr
  FloatRep -> Right Core.RFloat
  DoubleRep -> Right Core.RDouble
  BoxedRep _ -> Left unknown
  VecRep {} -> Left unknown

-- | A slot of an unboxed sum.
slotRep :: SlotTy -> Either String Core.Rep
slotRep s = case s of
  PtrLiftedSlot -> Right Core.Lifted
  PtrUnliftedSlot -> Right Core.Unlifted
  WordSlot -> Right Core.RWord
  Word64Slot -> Right Core.RWord64
  FloatSlot -> Right Core.RFloat
  DoubleSlot -> Right Core.RDouble
  VecSlot {} -> Left vecRep

-- | The flat PrimRep list of a REP, as typePrimRep gives it. Zero is
-- empty; tuples and sums are concatenated. A sum's items are its
-- slots, so flattening a slot gives slotPrimRep.
flatten :: Core.Rep -> [PrimRep]
flatten rep = case rep of
  Core.Lifted -> [BoxedRep (Just Lifted)]
  Core.Unlifted -> [BoxedRep (Just Unlifted)]
  Core.RInt -> [IntRep]
  Core.RInt8 -> [Int8Rep]
  Core.RInt16 -> [Int16Rep]
  Core.RInt32 -> [Int32Rep]
  Core.RInt64 -> [Int64Rep]
  Core.RWord -> [WordRep]
  Core.RWord8 -> [Word8Rep]
  Core.RWord16 -> [Word16Rep]
  Core.RWord32 -> [Word32Rep]
  Core.RWord64 -> [Word64Rep]
  Core.RAddr -> [AddrRep]
  Core.RFloat -> [FloatRep]
  Core.RDouble -> [DoubleRep]
  Core.Zero -> []
  Core.Tuple rs -> concatMap flatten rs
  Core.Sum rs -> concatMap flatten rs

-- | For a rep we can't compute.
unknown :: String
unknown = "its representation is not known"

-- | For a VecRep binder.
vecRep :: String
vecRep = "a VecRep representation is not supported"
