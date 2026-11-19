-- Imports RepPoly, which the plugin rejects. Not a plugin-fail case:
-- tests/unit/plugin.ss compiles it with RepPoly under keep-going, to
-- show GHC goes on to the importer (D174). It names nothing of RepPoly:
-- a use of N would put N's extdecl in the externals, an error too.
module RepPolyUse (one) where

import RepPoly ()

one :: Int
one = 1
