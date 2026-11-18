-- | The mirror (VHC.Export.Core) to Sexp: one function per schema
-- constructor, so the field order lives here only. It prints what it
-- gets: sorting is the conversion's job.
module VHC.Export.Print
  ( printFile
    -- The rest is for the other entry kinds.
  , printFormat
  , printHeader
  , printEntry
  , printName
  ) where

import GHC.Utils.Panic (GhcException (ProgramError), throwGhcException)

import VHC.Export.Core
  ( Act (..)
  , Alt (..)
  , AltCon (..)
  , Bind (..)
  , Bndr (..)
  , Co (..)
  , Def (..)
  , Dep (..)
  , Export (..)
  , Expr (..)
  , File (..)
  , Flags (..)
  , Fod (..)
  , FunFlag (..)
  , Guidance (..)
  , Header (..)
  , Info (..)
  , Literal (..)
  , Match (..)
  , Mult (..)
  , Name (..)
  , Ns (..)
  , Pragma (..)
  , Rep (..)
  , Role (..)
  , Spec (..)
  , Src (..)
  , Type (..)
  , Unfolding (..)
  , Vis (..)
  )
import VHC.Export.Serial (Serials, entrySerials, noSerials, serialOf)
import VHC.Export.Sexp (Sexp (..), absent)

{- Note [Print order]

Serials are given in print order (spec 6.1, Names; D161): the k-th l
binder in an entry's text gets serial k. VHC.Export.Serial walks the
mirror in the same order as the printers here, one walker per
printer: keep the two in step. The order is the text order of each
form:

  id: NAME, TYPE, REP, INFO;  tybndr, cobndr: NAME, KIND/TYPE;
  forall: BNDR, VIS, body;  arrow: FLAG, MULT, arg, res;
  case: scrut, BNDR, TYPE, alts;  alt: con, binders, rhs;
  let: BIND, body;  nonrec: BNDR, rhs;  rec: def1 BNDR, def1 rhs, def2 …;
  lam: binders, body;  app: head, args;  cast, tcast: body, CO;
  co: left, right;  info: PRAGMA, UNFOLDING;  dfun: binders, NAME, args.

So a binder counts before the foralls in its own type, as
(vhc core read)'s Note [Local serials] says. The bindings check
(bin/vhc-core check on every fixture output) recounts the binder
serials, so a drift shows there.
-}

-- | The entries of a file, one per line: the format line, the header,
-- then the bindings. Left on a serial error (an internal one).
printFile :: File -> Either String [Sexp]
printFile f = do
  binds <- traverse printEntry (fileBinds f)
  pure (printFormat : printHeader (fileHeader f) : binds)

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
printExport (Export ns name) = List [Sym "export", printNs ns, printName noSerials name]

-- | nsvar, nsdata, nstc or nsfield.
printNs :: Ns -> Sexp
printNs NsVar = Sym "nsvar"
printNs NsData = Sym "nsdata"
printNs NsTc = Sym "nstc"
printNs NsField = Sym "nsfield"

-- | A top-level binding entry, with its serials.
printEntry :: Bind -> Either String Sexp
printEntry b = do
  ss <- entrySerials b
  pure (printBind ss b)

-- | (e UNIT MODULE OCC) or (l OCC N). A key with no serial can't
-- happen: entrySerials checked every name of the entry.
printName :: Serials -> Name -> Sexp
printName _ (E unit name occ) = List [Sym "e", Str unit, Str name, Str occ]
printName ss (L occ k) = case serialOf ss k of
  Just n -> List [Sym "l", Str occ, Int (fromIntegral n)]
  Nothing ->
    throwGhcException
      (ProgramError ("vhc-export: internal: no serial for " ++ occ))

-- | REP. tuple and sum are spliced.
printRep :: Rep -> Sexp
printRep r = case r of
  Lifted -> Sym "lifted"
  Unlifted -> Sym "unlifted"
  RInt -> Sym "int"
  RInt8 -> Sym "int8"
  RInt16 -> Sym "int16"
  RInt32 -> Sym "int32"
  RInt64 -> Sym "int64"
  RWord -> Sym "word"
  RWord8 -> Sym "word8"
  RWord16 -> Sym "word16"
  RWord32 -> Sym "word32"
  RWord64 -> Sym "word64"
  RAddr -> Sym "addr"
  RFloat -> Sym "float"
  RDouble -> Sym "double"
  Zero -> Sym "zero"
  Tuple rs -> List (Sym "tuple" : map printRep rs)
  Sum rs -> List (Sym "sum" : map printRep rs)

-- | BNDR.
printBndr :: Serials -> Bndr -> Sexp
printBndr ss (Id n t r info) =
  List
    [ Sym "id"
    , printName ss n
    , printType ss t
    , printRep r
    , maybe absent (printInfo ss) info
    ]
printBndr ss (TyBndr n k) = List [Sym "tybndr", printName ss n, printType ss k]
printBndr ss (CoBndr n t) = List [Sym "cobndr", printName ss n, printType ss t]

-- | (info PRAGMA UNFOLDING).
printInfo :: Serials -> Info -> Sexp
printInfo ss (Info p u) =
  List [Sym "info", maybe absent printPragma p, printUnfolding ss u]

-- | (pragma SPEC ACT SAT MATCH).
printPragma :: Pragma -> Sexp
printPragma (Pragma spec act sat match) =
  List
    [ Sym "pragma"
    , printSpec spec
    , printAct act
    , maybe absent (Int . fromIntegral) sat
    , printMatch match
    ]

-- | SPEC of a pragma.
printSpec :: Spec -> Sexp
printSpec SInline = Sym "inline"
printSpec SInlinable = Sym "inlinable"
printSpec SNoInline = Sym "noinline"
printSpec SOpaque = Sym "opaque"
printSpec SNoPragma = Sym "nopragma"

-- | ACT.
printAct :: Act -> Sexp
printAct Always = Sym "always"
printAct Never = Sym "never"
printAct Final = Sym "final"
printAct (Before n) = List [Sym "before", Int (fromIntegral n)]
printAct (After n) = List [Sym "after", Int (fromIntegral n)]

-- | MATCH.
printMatch :: Match -> Sexp
printMatch ConLike = Sym "conlike"
printMatch FunLike = Sym "funlike"

-- | UNFOLDING.
printUnfolding :: Serials -> Unfolding -> Sexp
printUnfolding _ NoUnf = Sym "nounf"
printUnfolding ss (Unfolding src top g e) =
  List [Sym "unfolding", printSrc src, Bool top, printGuidance g, printExpr ss e]
printUnfolding ss (DFun bs n es) =
  List
    [ Sym "dfun"
    , List (map (printBndr ss) bs)
    , printName ss n
    , List (map (printExpr ss) es)
    ]

-- | SRC of an unfolding.
printSrc :: Src -> Sexp
printSrc SrcUser = Sym "srcuser"
printSrc SrcSystem = Sym "srcsystem"
printSrc SrcCompulsory = Sym "srccompulsory"

-- | GUIDANCE.
printGuidance :: Guidance -> Sexp
printGuidance (UnfWhen arity unsat boring) =
  List [Sym "unfwhen", Int (fromIntegral arity), Bool unsat, Bool boring]
printGuidance (UnfIfArgs ds size res) =
  List
    [ Sym "unfifargs"
    , List (map (Int . fromIntegral) ds)
    , Int (fromIntegral size)
    , Int (fromIntegral res)
    ]
printGuidance UnfNever = Sym "unfnever"

-- | TYPE. tcon and tprom args are spliced.
printType :: Serials -> Type -> Sexp
printType ss ty = case ty of
  TyVar n -> List [Sym "tv", printName ss n]
  TyApp f a -> List [Sym "tapp", printType ss f, printType ss a]
  TyCon n ts -> List (Sym "tcon" : printName ss n : map (printType ss) ts)
  TyProm n ts -> List (Sym "tprom" : printName ss n : map (printType ss) ts)
  Arrow fl m a r ->
    List [Sym "arrow", printFunFlag fl, printMult ss m, printType ss a, printType ss r]
  Forall b v t -> List [Sym "forall", printBndr ss b, printVis v, printType ss t]
  TyNum n -> List [Sym "tnum", Int n]
  TyStr s -> List [Sym "tstr", Str s]
  TyChar c -> List [Sym "tchar", Int (fromIntegral c)]
  TyCast t co -> List [Sym "tcast", printType ss t, printCo ss co]
  TyCo co -> List [Sym "tco", printCo ss co]

-- | FLAG of an arrow.
printFunFlag :: FunFlag -> Sexp
printFunFlag TT = Sym "tt"
printFunFlag TC = Sym "tc"
printFunFlag CT = Sym "ct"
printFunFlag CC = Sym "cc"

-- | MULT.
printMult :: Serials -> Mult -> Sexp
printMult _ Many = Sym "many"
printMult _ One = Sym "one"
printMult ss (MultTy t) = List [Sym "mult", printType ss t]

-- | VIS.
printVis :: Vis -> Sexp
printVis Required = Sym "required"
printVis Specified = Sym "specified"
printVis Inferred = Sym "inferred"

-- | (co ROLE LEFT RIGHT).
printCo :: Serials -> Co -> Sexp
printCo ss (Co role l r) = List [Sym "co", printRole role, printType ss l, printType ss r]

-- | ROLE.
printRole :: Role -> Sexp
printRole Nominal = Sym "nominal"
printRole Representational = Sym "representational"
printRole Phantom = Sym "phantom"

-- | LITERAL.
printLiteral :: Literal -> Sexp
printLiteral lit = case lit of
  LitNum r v -> List [Sym "num", printRep r, Rat v]
  LitBigNat n -> List [Sym "bignat", Int n]
  LitChar c -> List [Sym "char", Int (fromIntegral c)]
  LitString bs -> List [Sym "string", Bytes bs]
  LitNullAddr -> Sym "nulladdr"
  LitLabel s fod -> List [Sym "label", Str s, printFod fod]

-- | FOD of a label.
printFod :: Fod -> Sexp
printFod IsFunction = Sym "isfunction"
printFod IsData = Sym "isdata"

-- | EXPR. app args are spliced.
printExpr :: Serials -> Expr -> Sexp
printExpr ss ex = case ex of
  Var n -> List [Sym "var", printName ss n]
  Lit l -> List [Sym "lit", printLiteral l]
  App f as -> List (Sym "app" : printExpr ss f : map (printExpr ss) as)
  Lam bs e -> List [Sym "lam", List (map (printBndr ss) bs), printExpr ss e]
  Let b e -> List [Sym "let", printBind ss b, printExpr ss e]
  Case s b t alts ->
    List
      [ Sym "case"
      , printExpr ss s
      , printBndr ss b
      , printType ss t
      , List (map (printAlt ss) alts)
      ]
  Cast e co -> List [Sym "cast", printExpr ss e, printCo ss co]
  TyArg t -> List [Sym "tyarg", printType ss t]
  CoArg co -> List [Sym "coarg", printCo ss co]

-- | BIND: (nonrec BNDR EXPR) or (rec (def BNDR EXPR) …), spliced.
printBind :: Serials -> Bind -> Sexp
printBind ss (NonRec b e) = List [Sym "nonrec", printBndr ss b, printExpr ss e]
printBind ss (Rec ds) = List (Sym "rec" : map def ds)
  where
    def (Def b e) = List [Sym "def", printBndr ss b, printExpr ss e]

-- | (alt ALTCON (BNDR …) EXPR).
printAlt :: Serials -> Alt -> Sexp
printAlt ss (Alt con bs e) =
  List [Sym "alt", printAltCon ss con, List (map (printBndr ss) bs), printExpr ss e]

-- | ALTCON.
printAltCon :: Serials -> AltCon -> Sexp
printAltCon ss (ACon n) = List [Sym "acon", printName ss n]
printAltCon _ (ALit l) = List [Sym "alit", printLiteral l]
printAltCon _ Default = Sym "default"
