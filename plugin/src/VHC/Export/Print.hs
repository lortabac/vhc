-- | The mirror (VHC.Export.Core) to Sexp: one function per schema
-- constructor, so the field order lives here only. It prints what it
-- gets: sorting is the conversion's job.
module VHC.Export.Print
  ( printFile
  , printFormat
  , printHeader
  , printFlags
  , printDep
  , printExport
  , printNs
  , printName
  ) where

import VHC.Export.Core
  ( Dep (..)
  , Export (..)
  , File (..)
  , Flags (..)
  , Header (..)
  , Name (..)
  , Ns (..)
  )
import VHC.Export.Sexp (Sexp (..))

-- | The entries of a file, one per line: the format line, then the
-- header.
printFile :: File -> [Sexp]
printFile f = [printFormat, printHeader (fileHeader f)]

-- | (vhc-core 1).
printFormat :: Sexp
printFormat = List [Sym "vhc-core", Int 1]

-- | (header UNIT MODULE FLAGS (DEP …) (EXPORT …) EXTERNALS).
printHeader :: Header -> Sexp
printHeader h =
  List
    [ Sym "header"
    , Str (hdrUnit h)
    , Str (hdrModule h)
    , printFlags (hdrFlags h)
    , List (map printDep (hdrDeps h))
    , List (map printExport (hdrExports h))
    , Bool (hdrExternals h)
    ]

-- | (flags LEVEL (ON …) (OFF …)).
printFlags :: Flags -> Sexp
printFlags f =
  List
    [ Sym "flags"
    , Int (fromIntegral (flagsLevel f))
    , List (map Str (flagsOn f))
    , List (map Str (flagsOff f))
    ]

-- | (dep UNIT MODULE).
printDep :: Dep -> Sexp
printDep (Dep unit name) = List [Sym "dep", Str unit, Str name]

-- | (export NS NAME).
printExport :: Export -> Sexp
printExport (Export ns name) = List [Sym "export", printNs ns, printName name]

-- | nsvar, nsdata, nstc or nsfield.
printNs :: Ns -> Sexp
printNs NsVar = Sym "nsvar"
printNs NsData = Sym "nsdata"
printNs NsTc = Sym "nstc"
printNs NsField = Sym "nsfield"

-- | (e UNIT MODULE OCC).
printName :: Name -> Sexp
printName (E unit name occ) = List [Sym "e", Str unit, Str name, Str occ]
