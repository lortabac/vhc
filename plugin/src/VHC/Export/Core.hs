-- | A Haskell mirror of the Core schema (vhc/chr/core.chr, spec 6.1):
-- the header, names, reps, binders, INFO, types, coercions, literals,
-- expressions, bindings, type declarations, externals, rules, spec
-- requests and foreign declarations. One constructor per schema
-- constructor, fields in the same order.
module VHC.Export.Core
  ( File (..)
  , Entry (..)
  , Header (..)
  , Flags (..)
  , Dep (..)
  , Export (..)
  , Ns (..)
  , Key
  , Name (..)
  , Rep (..)
  , Bndr (..)
  , Info (..)
  , Pragma (..)
  , Spec (..)
  , Act (..)
  , Match (..)
  , Unfolding (..)
  , Src (..)
  , Guidance (..)
  , Type (..)
  , FunFlag (..)
  , Mult (..)
  , Vis (..)
  , Co (..)
  , Role (..)
  , Literal (..)
  , Fod (..)
  , Expr (..)
  , CallConv (..)
  , Safety (..)
  , Target (..)
  , Bind (..)
  , Def (..)
  , Alt (..)
  , AltCon (..)
  , Decl (..)
  , Tcb (..)
  , TcVis (..)
  , Con (..)
  , RepArg (..)
  , Field (..)
  , SrcBang (..)
  , Unp (..)
  , Str (..)
  , ImplBang (..)
  , Branch (..)
  , ExtId (..)
  , IdKind (..)
  , DictSel (..)
  , Rule (..)
  , SpecReq (..)
  , FExport (..)
  , FWrapper (..)
  ) where

import Data.ByteString (ByteString)

-- | A .vcore file. The format line is not stored: it is always the same.
data File = File
  { fileHeader :: Header
  , fileEntries :: [Entry] -- ^ In spec 6.1's file order: VHC.Export.Module builds it.
  }

-- | An entry after the header: a declaration (an axiom too), an
-- external, a class-op mark, a top-level binding, a rule, a spec
-- request or a foreign declaration.
data Entry
  = EDecl Decl
  | EExtId ExtId
  | EExtDecl Decl
  | EDictSel DictSel
  | EBind Bind
  | ERule Rule
  | ESpec SpecReq
  | EFExport FExport
  | EFWrapper FWrapper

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

-- | A binder key: a fresh Int per binding occurrence, given during
-- conversion. The printer turns it into the serial (VHC.Export.Serial).
type Key = Int

-- | NAME: (e UNIT MODULE OCC), or a local (l OCC N). L has the key, not
-- the serial N.
data Name
  = E String String String
  | L String Key

-- | REP.
data Rep
  = Lifted
  | Unlifted
  | RInt
  | RInt8
  | RInt16
  | RInt32
  | RInt64
  | RWord
  | RWord8
  | RWord16
  | RWord32
  | RWord64
  | RAddr
  | RFloat
  | RDouble
  | Zero
  | Tuple [Rep]
  | Sum [Rep]

-- | BNDR: id (NAME TYPE REP INFO), tybndr (NAME KIND), cobndr (NAME
-- TYPE).
data Bndr
  = Id Name Type Rep (Maybe Info)
  | TyBndr Name Type
  | CoBndr Name Type

-- | (info PRAGMA UNFOLDING).
data Info = Info (Maybe Pragma) Unfolding

-- | (pragma SPEC ACT SAT MATCH).
data Pragma = Pragma Spec Act (Maybe Int) Match

-- | SPEC of a pragma.
data Spec = SInline | SInlinable | SNoInline | SOpaque | SNoPragma

-- | ACT: an Activation.
data Act = Always | Never | Final | Before Int | After Int

-- | MATCH of a pragma.
data Match = ConLike | FunLike

-- | UNFOLDING: nounf, (unfolding SRC TOP GUIDANCE EXPR) or (dfun (BNDR
-- …) NAME (EXPR …)).
data Unfolding
  = NoUnf
  | Unfolding Src Bool Guidance Expr
  | DFun [Bndr] Name [Expr]

-- | SRC of an unfolding.
data Src = SrcUser | SrcSystem | SrcCompulsory

-- | GUIDANCE of an unfolding.
data Guidance
  = UnfWhen Int Bool Bool
  | UnfIfArgs [Int] Int Int
  | UnfNever

-- | TYPE.
data Type
  = TyVar Name
  | TyApp Type Type
  | TyCon Name [Type]
  | TyProm Name [Type]
  | Arrow FunFlag Mult Type Type
  | Forall Bndr Vis Type
  | TyNum Integer
  | TyStr String
  | TyChar Int
  | TyCast Type Co
  | TyCo Co

-- | FLAG of an arrow.
data FunFlag = TT | TC | CT | CC

-- | MULT of an arrow.
data Mult = Many | One | MultTy Type

-- | VIS of a forall.
data Vis = Required | Specified | Inferred

-- | CO: (co ROLE LEFT RIGHT).
data Co = Co Role Type Type

-- | ROLE.
data Role = Nominal | Representational | Phantom

-- | LITERAL. A num's value is a Rational: float and double are num too.
data Literal
  = LitNum Rep Rational
  | LitBigNat Integer
  | LitChar Int
  | LitString ByteString
  | LitNullAddr
  | LitLabel String Fod

-- | FOD of a label.
data Fod = IsFunction | IsData

-- | EXPR.
data Expr
  = Var Name
  | Lit Literal
  | App Expr [Expr]
  | Lam [Bndr] Expr
  | Let Bind Expr
  | Case Expr Bndr Type [Alt]
  | Cast Expr Co
  | TyArg Type
  | CoArg Co
  | FCall CallConv Safety Target (Maybe String) Type

-- | CONV of an fcall, fexport or fwrapper.
data CallConv = ConvCCall | ConvCApi | ConvPrim

-- | SAFETY of an fcall.
data Safety = Safe | Unsafe | Interruptible

-- | TARGET of an fcall: (static LABEL ISFUN) or dynamic.
data Target = Static String Bool | Dynamic

-- | BIND: a nonrec or a rec. Also a top-level entry.
data Bind
  = NonRec Bndr Expr
  | Rec [Def]

-- | (def BNDR EXPR): one binding of a rec.
data Def = Def Bndr Expr

-- | (alt ALTCON (BNDR …) EXPR).
data Alt = Alt AltCon [Bndr] Expr

-- | ALTCON.
data AltCon
  = ACon Name
  | ALit Literal
  | Default

-- | DECL. An axiom is a DECL too.
data Decl
  = Data Name [Tcb] Type [Con]
  | Newtype Name [Tcb] Type Con Name
  | Class Name [Tcb] Type Int Con Bool
  | Family Name [Tcb] Type
  | Prim Name [Tcb] Type
  | Abstract Name [Tcb] Type
  | Axiom Name Role Name [Branch]

-- | (tcb BNDR TCVIS).
data Tcb = Tcb Bndr TcVis

-- | TCVIS: anon or (named VIS).
data TcVis = TcAnon | TcNamed Vis

-- | (con NAME TAG (BNDR …) (TYPE …) (FIELD …) TYPE WORKER (REPARG …)
-- WRAPPER).
data Con = Con Name Int [Bndr] [Type] [Field] Type Name [RepArg] (Maybe Name)

-- | (reparg TYPE REP STRICT). STRICT: GHC marks it strict.
data RepArg = RepArg Type Rep Bool

-- | (field MULT TYPE REP SRCBANG IMPLBANG LABEL).
data Field = Field Mult Type Rep SrcBang ImplBang (Maybe String)

-- | (srcbang UNP STR).
data SrcBang = SrcBang Unp Str

-- | UNP of a SRCBANG.
data Unp = UnpNone | Unpack | NoUnpack

-- | STR of a SRCBANG.
data Str = StrNone | StrLazy | StrStrict

-- | IMPLBANG.
data ImplBang = ILazy | IStrict | IUnpacked

-- | (branch (BNDR …) (BNDR …) (BNDR …) (TYPE …) TYPE (N …)).
data Branch = Branch [Bndr] [Bndr] [Bndr] [Type] Type [Int]

-- | (extid NAME TYPE REP IDKIND).
data ExtId = ExtId Name Type Rep IdKind

-- | IDKIND of an extid.
data IdKind = Vanilla | Worker | PrimOp | ClassOp

-- | (dictsel NAME CLASS N): NAME is an own class-op selector, of field
-- N of CLASS's constructor.
data DictSel = DictSel Name Name Int

-- | (rule RNAME ACT HEAD (BNDR …) (EXPR …) EXPR AUTO ORPHAN).
data Rule = Rule String Act Name [Bndr] [Expr] Expr Bool Bool

-- | (spec HEAD (BNDR …) EXPR PRAGMA NAME). Not Spec: that is a
-- pragma's SPEC.
data SpecReq = SpecReq Name [Bndr] Expr (Maybe Pragma) Name

-- | (fexport NAME TYPE CNAME CONV).
data FExport = FExport Name Type String CallConv

-- | (fwrapper STRING TYPE CONV).
data FWrapper = FWrapper String Type CallConv
