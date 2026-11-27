-- | The mirror (VHC.Export.Core) to Sexp: one function per schema
-- constructor, so the field order lives here only. It prints what it
-- gets: sorting is the conversion's job.
module VHC.Export.Print
  ( printFile
    -- The rest is for the other entry kinds.
  , printFormat
  , printHeader
  , printEntry
  , printDecl
  , printName
  ) where

import GHC.Utils.Panic (GhcException (ProgramError), throwGhcException)

import VHC.Export.Core
  ( Act (..)
  , Alt (..)
  , AltCon (..)
  , Bind (..)
  , Bndr (..)
  , Branch (..)
  , CallConv (..)
  , Co (..)
  , Con (..)
  , Decl (..)
  , Def (..)
  , Dep (..)
  , DictSel (..)
  , Entry (..)
  , Export (..)
  , Expr (..)
  , ExtId (..)
  , FExport (..)
  , FWrapper (..)
  , Field (..)
  , File (..)
  , Flags (..)
  , Fod (..)
  , FunFlag (..)
  , Guidance (..)
  , Header (..)
  , IdKind (..)
  , ImplBang (..)
  , Info (..)
  , Literal (..)
  , Match (..)
  , Mult (..)
  , Name (..)
  , Ns (..)
  , Pragma (..)
  , Rep (..)
  , RepArg (..)
  , Role (..)
  , Rule (..)
  , Safety (..)
  , Spec (..)
  , SpecReq (..)
  , Src (..)
  , SrcBang (..)
  , Str (..)
  , TcVis (..)
  , Target (..)
  , Tcb (..)
  , Type (..)
  , Unfolding (..)
  , Unp (..)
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
  co: left, right;  info: PRAGMA, UNFOLDING;  dfun: binders, NAME, args;
  data, newtype, class, family, prim, abstract: NAME, TCBs, KIND, then
  the rest;
  tcb: BNDR, TCVIS;  con: NAME, TAG, ex binders, theta, FIELDs, result,
  WORKER, REPARGs, WRAPPER;  field: MULT, TYPE;  reparg: TYPE;
  axiom: NAME, ROLE, NAME, BRANCHes;  branch: tvs, eta tvs, cvs, lhs,
  rhs;  extid: NAME, TYPE;  extdecl: as its DECL;  dictsel: NAME,
  CLASS;  rule: RNAME, ACT, HEAD, BNDRs, ARGs, RHS;  spec: HEAD, BNDRs,
  EXPR, PRAGMA, NAME;
  fcall: TYPE;  fexport: NAME, TYPE;  fwrapper: TYPE.

So a binder counts before the foralls in its own type, as
(vhc core read)'s Note [Local serials] says. The bindings check
(bin/vhc-core check on every fixture output) recounts the binder
serials, so a drift shows there.
-}

-- | The entries of a file, one per line: the format line, the header,
-- then the other entries. Left on a serial error (an internal one).
printFile :: File -> Either String [Sexp]
printFile f = do
  entries <- traverse printEntry (fileEntries f)
  pure (printFormat : printHeader (fileHeader f) : entries)

-- | (vhc-core 2).
printFormat :: Sexp
printFormat = List [Sym "vhc-core", Int 2]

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

-- | An entry after the header, with its serials.
printEntry :: Entry -> Either String Sexp
printEntry e = do
  ss <- entrySerials e
  pure $ case e of
    EDecl d -> printDecl ss d
    EExtId x -> printExtId ss x
    EExtDecl d -> List [Sym "extdecl", printDecl ss d]
    EDictSel x -> printDictSel ss x
    EBind b -> printBind ss b
    ERule r -> printRule ss r
    ESpec r -> printSpecReq ss r
    EFExport x -> printFExport ss x
    EFWrapper x -> printFWrapper ss x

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
  FCall conv safety target header t ->
    List
      [ Sym "fcall"
      , printCallConv conv
      , printSafety safety
      , printTarget target
      , maybe absent Str header
      , printType ss t
      ]

-- | CONV.
printCallConv :: CallConv -> Sexp
printCallConv ConvCCall = Sym "ccall"
printCallConv ConvCApi = Sym "capi"
printCallConv ConvPrim = Sym "primcall"

-- | SAFETY.
printSafety :: Safety -> Sexp
printSafety Safe = Sym "safe"
printSafety Unsafe = Sym "unsafe"
printSafety Interruptible = Sym "interruptible"

-- | TARGET: (static LABEL ISFUN) or dynamic.
printTarget :: Target -> Sexp
printTarget (Static label isFun) = List [Sym "static", Str label, Bool isFun]
printTarget Dynamic = Sym "dynamic"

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

-- | DECL.
printDecl :: Serials -> Decl -> Sexp
printDecl ss d = case d of
  Data n tcbs k cons -> List (start "data" n tcbs k ++ [List (map (printCon ss) cons)])
  Newtype n tcbs k con ax ->
    List (start "newtype" n tcbs k ++ [printCon ss con, printName ss ax])
  Class n tcbs k nsc con unary ->
    List (start "class" n tcbs k ++ [Int (fromIntegral nsc), printCon ss con, Bool unary])
  Family n tcbs k -> List (start "family" n tcbs k)
  Prim n tcbs k -> List (start "prim" n tcbs k)
  Abstract n tcbs k -> List (start "abstract" n tcbs k)
  Axiom n role tc brs ->
    List
      [ Sym "axiom"
      , printName ss n
      , printRole role
      , printName ss tc
      , List (map (printBranch ss) brs)
      ]
  where
    start h n tcbs k =
      [Sym h, printName ss n, List (map (printTcb ss) tcbs), printType ss k]

-- | (tcb BNDR TCVIS).
printTcb :: Serials -> Tcb -> Sexp
printTcb ss (Tcb b v) = List [Sym "tcb", printBndr ss b, printTcVis v]

-- | TCVIS.
printTcVis :: TcVis -> Sexp
printTcVis TcAnon = Sym "anon"
printTcVis (TcNamed v) = List [Sym "named", printVis v]

-- | (con NAME TAG (BNDR …) (TYPE …) (FIELD …) TYPE WORKER (REPARG …)
-- WRAPPER).
printCon :: Serials -> Con -> Sexp
printCon ss (Con n tag ex theta fields res worker repargs wrapper) =
  List
    [ Sym "con"
    , printName ss n
    , Int (fromIntegral tag)
    , List (map (printBndr ss) ex)
    , List (map (printType ss) theta)
    , List (map (printField ss) fields)
    , printType ss res
    , printName ss worker
    , List (map (printRepArg ss) repargs)
    , maybe absent (printName ss) wrapper
    ]

-- | (reparg TYPE REP STRICT).
printRepArg :: Serials -> RepArg -> Sexp
printRepArg ss (RepArg t r strict) =
  List [Sym "reparg", printType ss t, printRep r, Bool strict]

-- | (field MULT TYPE REP SRCBANG IMPLBANG LABEL).
printField :: Serials -> Field -> Sexp
printField ss (Field m t r src impl label) =
  List
    [ Sym "field"
    , printMult ss m
    , printType ss t
    , printRep r
    , printSrcBang src
    , printImplBang impl
    , maybe absent Str label
    ]

-- | (srcbang UNP STR).
printSrcBang :: SrcBang -> Sexp
printSrcBang (SrcBang u s) = List [Sym "srcbang", unp u, str s]
  where
    unp UnpNone = Sym "unpnone"
    unp Unpack = Sym "unpack"
    unp NoUnpack = Sym "nounpack"
    str StrNone = Sym "strnone"
    str StrLazy = Sym "strlazy"
    str StrStrict = Sym "strstrict"

-- | IMPLBANG.
printImplBang :: ImplBang -> Sexp
printImplBang ILazy = Sym "lazy"
printImplBang IStrict = Sym "strict"
printImplBang IUnpacked = Sym "unpacked"

-- | (branch (BNDR …) (BNDR …) (BNDR …) (TYPE …) TYPE (N …)).
printBranch :: Serials -> Branch -> Sexp
printBranch ss (Branch tvs etas cvs lhs rhs incomps) =
  List
    [ Sym "branch"
    , List (map (printBndr ss) tvs)
    , List (map (printBndr ss) etas)
    , List (map (printBndr ss) cvs)
    , List (map (printType ss) lhs)
    , printType ss rhs
    , List (map (Int . fromIntegral) incomps)
    ]

-- | (extid NAME TYPE REP IDKIND).
printExtId :: Serials -> ExtId -> Sexp
printExtId ss (ExtId n t r k) =
  List [Sym "extid", printName ss n, printType ss t, printRep r, printIdKind k]

-- | IDKIND.
printIdKind :: IdKind -> Sexp
printIdKind Vanilla = Sym "vanilla"
printIdKind Worker = Sym "worker"
printIdKind PrimOp = Sym "primop"
printIdKind ClassOp = Sym "classop"

-- | (rule RNAME ACT HEAD (BNDR …) (EXPR …) EXPR AUTO ORPHAN).
printRule :: Serials -> Rule -> Sexp
printRule ss (Rule name act hd bs args rhs auto orphan) =
  List
    [ Sym "rule"
    , Str name
    , printAct act
    , printName ss hd
    , List (map (printBndr ss) bs)
    , List (map (printExpr ss) args)
    , printExpr ss rhs
    , Bool auto
    , Bool orphan
    ]

-- | (spec HEAD (BNDR …) EXPR PRAGMA NAME).
printSpecReq :: Serials -> SpecReq -> Sexp
printSpecReq ss (SpecReq hd bs call prag name) =
  List
    [ Sym "spec"
    , printName ss hd
    , List (map (printBndr ss) bs)
    , printExpr ss call
    , maybe absent printPragma prag
    , printName ss name
    ]

-- | (dictsel NAME CLASS N).
printDictSel :: Serials -> DictSel -> Sexp
printDictSel ss (DictSel n c i) =
  List [Sym "dictsel", printName ss n, printName ss c, Int (fromIntegral i)]

-- | (fexport NAME TYPE CNAME CONV).
printFExport :: Serials -> FExport -> Sexp
printFExport ss (FExport n t cname conv) =
  List [Sym "fexport", printName ss n, printType ss t, Str cname, printCallConv conv]

-- | (fwrapper STRING TYPE CONV).
printFWrapper :: Serials -> FWrapper -> Sexp
printFWrapper ss (FWrapper label t conv) =
  List [Sym "fwrapper", Str label, printType ss t, printCallConv conv]
