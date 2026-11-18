-- | A Haskell mirror of the Core schema (vhc/chr/core.chr, spec 6.1):
-- the header, names, reps, binders, INFO, types, coercions, literals,
-- expressions and bindings. One constructor per schema constructor,
-- fields in the same order. Decls, rules, specs, externals and foreign
-- exports come in S04.
module VHC.Export.Core
  ( File (..)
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
  , Bind (..)
  , Def (..)
  , Alt (..)
  , AltCon (..)
  ) where

import Data.ByteString (ByteString)

-- | A .vcore file. The format line is not stored: it is always the same.
data File = File
  { fileHeader :: Header
  , fileBinds :: [Bind] -- ^ The bindings section, in mg_binds order.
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

-- | EXPR. fcall comes in S04.T05.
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
