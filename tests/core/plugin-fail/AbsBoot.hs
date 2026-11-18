-- An import cycle through AbsBoot.hs-boot. AbsBoot.Use fails, not
-- this module (see AbsBoot/Use.hs).
module AbsBoot (T (..), f) where

import AbsBoot.Use (useT)

data T = T Int

f :: T -> T
f = useT
