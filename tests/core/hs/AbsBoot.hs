{-# LANGUAGE TypeFamilies #-}
-- An import cycle through AbsBoot.hs-boot. The helper AbsBoot/Use sees
-- T, C and F as abstract tycons: its extdecls print them as `abstract`
-- (D170).
module AbsBoot (T (..), C (..), F, f) where

import AbsBoot.Use (useT)

data T = T Int

class C a where
  c :: a -> a

type family F a where
  F Int = Bool

f :: T -> T
f = useT
