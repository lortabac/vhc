{-# LANGUAGE TypeFamilies #-}
-- Sees AbsBoot's T, C and F through its hs-boot file, as abstract
-- tycons: a data type, a class with no body and a closed family with
-- no equations. Each is an `(extdecl (abstract …))` (D170).
module AbsBoot.Use (useT, useC, useF) where

import {-# SOURCE #-} AbsBoot (C, F, T)

useT :: T -> T
useT t = t

useC :: C a => a -> a
useC x = x

useF :: F Int -> F Int
useF x = x
