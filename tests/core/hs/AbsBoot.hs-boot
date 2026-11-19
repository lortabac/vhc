{-# LANGUAGE TypeFamilies #-}
-- The boot file of AbsBoot: T, C and F have no body here. The kinds
-- are written out, else GHC infers poly-kinds that don't match.
module AbsBoot where

import Data.Kind (Type)

data T

class C (a :: Type)

type family F (a :: Type) :: Type where ..
