-- Sees AbsBoot's T through its hs-boot file, as an abstract tycon. It
-- has no declaration for the externals: a plugin error (spec §6.1,
-- §14). tests/unit/plugin.ss checks the message.
module AbsBoot.Use (useT) where

import {-# SOURCE #-} AbsBoot (T)

useT :: T -> T
useT t = t
