-- | Local serials (spec 6.1, Names; D161). The printer's first pass:
-- it walks an entry in print order and gives the k-th l binder serial
-- k. References are looked up in the final map, so a rec right-hand
-- side can name a later binder.
module VHC.Export.Serial
  ( Serials
  , noSerials
  , serialOf
  , entrySerials
  ) where

import Data.IntMap.Strict (IntMap)
import qualified Data.IntMap.Strict as IntMap

import VHC.Export.Core
  ( Alt (..)
  , AltCon (..)
  , Bind (..)
  , Bndr (..)
  , Branch (..)
  , Co (..)
  , Con (..)
  , Decl (..)
  , Def (..)
  , DictSel (..)
  , Entry (..)
  , Expr (..)
  , ExtId (..)
  , FExport (..)
  , FWrapper (..)
  , Field (..)
  , Info (..)
  , Key
  , Mult (..)
  , Name (..)
  , RepArg (..)
  , Rule (..)
  , SpecReq (..)
  , Tcb (..)
  , Type (..)
  , Unfolding (..)
  )

-- | Binder key to serial, for one entry. Lookup only.
newtype Serials = Serials (IntMap Int)

-- | The serials of an entry with no l names (the header).
noSerials :: Serials
noSerials = Serials IntMap.empty

-- | The serial of a key.
serialOf :: Serials -> Key -> Maybe Int
serialOf (Serials m) k = IntMap.lookup k m

-- | A name in text order: a binder or a reference, with its occ.
data Event = Bound Key String | Ref Key String

-- | The serials of an entry. A key bound twice or referenced but not
-- bound is an internal error: the conversion gives one key per binding
-- occurrence and looks references up in scope.
entrySerials :: Entry -> Either String Serials
entrySerials e = do
  m <- number 0 IntMap.empty evs
  mapM_ (check m) evs
  pure (Serials m)
  where
    evs = entryEvents e []
    number _ m [] = Right m
    number n m (Bound k occ : rest)
      | IntMap.member k m = Left ("internal: binder key bound twice for " ++ occ)
      | otherwise = number (n + 1) (IntMap.insert k n m) rest
    number n m (Ref _ _ : rest) = number n m rest
    check m (Ref k occ)
      | not (IntMap.member k m) = Left ("internal: unbound binder key for " ++ occ)
    check _ _ = Right ()

-- The walkers below follow Note [Print order] in VHC.Export.Print: one
-- per printer, fields in the printer's order. Each adds its events in
-- front of the rest (a difference list).

-- | An entry.
entryEvents :: Entry -> [Event] -> [Event]
entryEvents (EDecl d) = declEvents d
entryEvents (EExtId (ExtId n t _ _)) = refName n . typeEvents t
entryEvents (EExtDecl d) = declEvents d
entryEvents (EDictSel (DictSel n c _)) = refName n . refName c
entryEvents (EBind b) = bindEvents b
entryEvents (ERule r) = ruleEvents r
entryEvents (ESpec r) = specReqEvents r
entryEvents (EFExport (FExport n t _ _)) = refName n . typeEvents t
entryEvents (EFWrapper (FWrapper _ t _)) = typeEvents t

-- | A DECL: the TCBs, the KIND, then the constructors or branches. Its
-- e names (the decl, cons, workers, wrappers, axiom, tycon) count for
-- nothing.
declEvents :: Decl -> [Event] -> [Event]
declEvents (Data _ tcbs k cons) = many tcbEvents tcbs . typeEvents k . many conEvents cons
declEvents (Newtype _ tcbs k con _) = many tcbEvents tcbs . typeEvents k . conEvents con
declEvents (Class _ tcbs k _ con _) = many tcbEvents tcbs . typeEvents k . conEvents con
declEvents (Family _ tcbs k) = many tcbEvents tcbs . typeEvents k
declEvents (Prim _ tcbs k) = many tcbEvents tcbs . typeEvents k
declEvents (Abstract _ tcbs k) = many tcbEvents tcbs . typeEvents k
declEvents (Axiom _ _ _ brs) = many branchEvents brs

-- | A rule: HEAD, binders, args, then the right-hand side.
ruleEvents :: Rule -> [Event] -> [Event]
ruleEvents (Rule _ _ h bs as e _ _) =
  refName h . many bndrEvents bs . many exprEvents as . exprEvents e

-- | A spec request: HEAD, binders, the call, then NAME. The pragma
-- has no names.
specReqEvents :: SpecReq -> [Event] -> [Event]
specReqEvents (SpecReq h bs e _ n) =
  refName h . many bndrEvents bs . exprEvents e . refName n

-- | A TCB: its binder.
tcbEvents :: Tcb -> [Event] -> [Event]
tcbEvents (Tcb b _) = bndrEvents b

-- | A CON: ex binders, theta, fields, result, then the REPARGs.
conEvents :: Con -> [Event] -> [Event]
conEvents (Con _ _ ex theta fields res _ repargs _) =
  many bndrEvents ex
    . many typeEvents theta
    . many fieldEvents fields
    . typeEvents res
    . many repArgEvents repargs

-- | A FIELD: MULT, then TYPE.
fieldEvents :: Field -> [Event] -> [Event]
fieldEvents (Field m t _ _ _ _) = multEvents m . typeEvents t

-- | A REPARG: its TYPE.
repArgEvents :: RepArg -> [Event] -> [Event]
repArgEvents (RepArg t _ _) = typeEvents t

-- | A BRANCH: tvs, eta tvs, cvs, lhs, rhs.
branchEvents :: Branch -> [Event] -> [Event]
branchEvents (Branch tvs etas cvs lhs rhs _) =
  many bndrEvents tvs
    . many bndrEvents etas
    . many bndrEvents cvs
    . many typeEvents lhs
    . typeEvents rhs

-- | A binding: nonrec binder then right-hand side; rec defs in order.
bindEvents :: Bind -> [Event] -> [Event]
bindEvents (NonRec b e) = bndrEvents b . exprEvents e
bindEvents (Rec ds) = foldr (\(Def b e) k -> bndrEvents b . exprEvents e . k) id ds

-- | A binder: NAME, then TYPE (or KIND), then INFO. An e name (a
-- top-level binder) is not counted.
bndrEvents :: Bndr -> [Event] -> [Event]
bndrEvents (Id n t _ info) = binderName n . typeEvents t . maybe id infoEvents info
bndrEvents (TyBndr n k) = binderName n . typeEvents k
bndrEvents (CoBndr n t) = binderName n . typeEvents t

-- | A binder's NAME.
binderName :: Name -> [Event] -> [Event]
binderName (L occ k) = (Bound k occ :)
binderName (E {}) = id

-- | A NAME that is a reference.
refName :: Name -> [Event] -> [Event]
refName (L occ k) = (Ref k occ :)
refName (E {}) = id

-- | INFO: the pragma has no names; then the unfolding.
infoEvents :: Info -> [Event] -> [Event]
infoEvents (Info _ u) = unfoldingEvents u

-- | An unfolding: its expression, or the dfun binders, name and args.
unfoldingEvents :: Unfolding -> [Event] -> [Event]
unfoldingEvents NoUnf = id
unfoldingEvents (Unfolding _ _ _ e) = exprEvents e
unfoldingEvents (DFun bs n es) = many bndrEvents bs . refName n . many exprEvents es

-- | A TYPE.
typeEvents :: Type -> [Event] -> [Event]
typeEvents (TyVar n) = refName n
typeEvents (TyApp f a) = typeEvents f . typeEvents a
typeEvents (TyCon n ts) = refName n . many typeEvents ts
typeEvents (TyProm n ts) = refName n . many typeEvents ts
typeEvents (Arrow _ m a r) = multEvents m . typeEvents a . typeEvents r
typeEvents (Forall b _ t) = bndrEvents b . typeEvents t
typeEvents (TyNum _) = id
typeEvents (TyStr _) = id
typeEvents (TyChar _) = id
typeEvents (TyCast t co) = typeEvents t . coEvents co
typeEvents (TyCo co) = coEvents co

-- | MULT of an arrow.
multEvents :: Mult -> [Event] -> [Event]
multEvents (MultTy t) = typeEvents t
multEvents _ = id

-- | CO: left, then right.
coEvents :: Co -> [Event] -> [Event]
coEvents (Co _ l r) = typeEvents l . typeEvents r

-- | An EXPR.
exprEvents :: Expr -> [Event] -> [Event]
exprEvents (Var n) = refName n
exprEvents (Lit _) = id
exprEvents (App f as) = exprEvents f . many exprEvents as
exprEvents (Lam bs e) = many bndrEvents bs . exprEvents e
exprEvents (Let b e) = bindEvents b . exprEvents e
exprEvents (Case s b t alts) =
  exprEvents s . bndrEvents b . typeEvents t . many altEvents alts
exprEvents (Cast e co) = exprEvents e . coEvents co
exprEvents (TyArg t) = typeEvents t
exprEvents (CoArg co) = coEvents co
exprEvents (FCall _ _ _ _ t) = typeEvents t

-- | An ALT: the con (no binder), binders, right-hand side.
altEvents :: Alt -> [Event] -> [Event]
altEvents (Alt con bs e) = altConEvents con . many bndrEvents bs . exprEvents e
  where
    altConEvents (ACon n) = refName n
    altConEvents _ = id

-- | Every item, in order.
many :: (a -> [Event] -> [Event]) -> [a] -> [Event] -> [Event]
many f xs k = foldr f k xs
