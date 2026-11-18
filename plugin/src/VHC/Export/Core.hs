-- | A Haskell mirror of the Core schema (vhc/chr/core.chr, spec 6.1).
-- Only the header so far.
module VHC.Export.Core
  ( File (..)
  , Header (..)
  , Flags (..)
  , Dep (..)
  , Export (..)
  , Ns (..)
  , Name (..)
  ) where

-- | A .vcore file. The format line is not stored: it is always the same.
data File = File
  { fileHeader :: Header
  }

-- | (header UNIT MODULE FLAGS (DEP …) (EXPORT …) EXTERNALS).
data Header = Header
  { hdrUnit :: String
  , hdrModule :: String
  , hdrFlags :: Flags
  , hdrDeps :: [Dep]
  , hdrExports :: [Export]
  , hdrExternals :: Bool
  }

-- | (flags LEVEL (ON …) (OFF …)).
data Flags = Flags
  { flagsLevel :: Int
  , flagsOn :: [String]
  , flagsOff :: [String]
  }

-- | (dep UNIT MODULE).
data Dep = Dep String String

-- | (export NS NAME).
data Export = Export Ns Name

-- | NS. The constructor order is the grammar order, and so the sort
-- order of exports (spec 6.1, Header): keep them in step.
data Ns = NsVar | NsData | NsTc | NsField
  deriving (Eq, Ord)

-- | NAME. Only (e UNIT MODULE OCC) so far.
data Name = E String String String
