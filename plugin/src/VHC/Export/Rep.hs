-- | REP of a binder (spec 6.1, Representations). Only lifted and
-- unlifted so far.
module VHC.Export.Rep
  ( repOfType
  ) where

import GHC.Builtin.Types (boxedRepDataConTyCon, liftedDataConTyCon, unliftedDataConTyCon)
import GHC.Core.TyCo.Rep (Type)
import GHC.Core.TyCon (tyConName)
import GHC.Core.Type (kindRep_maybe, splitTyConApp_maybe, typeKind)
import GHC.Types.Name (nameOccName)
import GHC.Types.Name.Occurrence (occNameString)

import qualified VHC.Export.Core as Core

-- | The REP of a binder of this type, from the RuntimeRep of its kind
-- (GHC's getRuntimeRep_maybe, which GHC.Core.Type does not export).
-- splitTyConApp_maybe sees through synonyms such as LiftedRep.
repOfType :: Type -> Either String Core.Rep
repOfType ty = case kindRep_maybe (typeKind ty) of
  Nothing -> Left "binder whose kind is not TYPE or CONSTRAINT"
  Just r -> case splitTyConApp_maybe r of
    Just (tc, [lev])
      | tc == boxedRepDataConTyCon -> case splitTyConApp_maybe lev of
          Just (ltc, [])
            | ltc == liftedDataConTyCon -> Right Core.Lifted
            | ltc == unliftedDataConTyCon -> Right Core.Unlifted
          _ -> Left "levity-polymorphic binder"
    -- M1/S03.T03 adds the other reps.
    Just (tc, _) ->
      Left ("representation " ++ repName tc ++ " is not exported yet")
    Nothing -> Left "binder whose representation is not known"
  where
    repName = occNameString . nameOccName . tyConName
