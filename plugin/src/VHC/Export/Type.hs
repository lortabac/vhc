-- | GHC types and coercions to the mirror (spec 6.1, Types and
-- Coercions). Synonyms are expanded first.
module VHC.Export.Type
  ( convertType
  , convertCo
  , convertTyCoBndr
  , convertVis
  , convertMult
  , convertRole
  , codePoint
  , referConTyCon
  ) where

import Data.Char (ord)

import GHC.Core.Coercion (coercionKind, coercionRole)
import GHC.Core.DataCon (DataCon, dataConTyCon)
import GHC.Core.TyCo.Rep (Coercion, TyLit (..), Type (..))
import GHC.Core.TyCon
  ( isPromotedDataCon
  , isPromotedDataCon_maybe
  , isTypeSynonymTyCon
  , tyConName
  )
import GHC.Core.Type (expandTypeSynonyms, isManyTy, isOneTy)
import GHC.Data.FastString (unpackFS)
import GHC.Data.Pair (Pair (..))
import GHC.Types.Var (FunTyFlag (..), Var, VarBndr (..), isCoVar, varType)
import Language.Haskell.Syntax.Basic (Role (..))
import Language.Haskell.Syntax.Specificity (ForAllTyFlag (..))

import VHC.Export.Conv
  ( Conv
  , Env
  , bind
  , convError
  , freshKey
  , liftEither
  , lookupLocal
  , referTyCon
  )
import qualified VHC.Export.Core as Core
import VHC.Export.Names (externalName, varOcc)
import VHC.Export.Sexp (decimal)

-- | A type, with synonyms expanded. expandTypeSynonyms does not look
-- into the kinds of binders: convertTyCoBndr expands those.
convertType :: Env -> Type -> Conv Core.Type
convertType env = go env . expandTypeSynonyms

-- | The structural part of convertType.
go :: Env -> Type -> Conv Core.Type
go env ty = case ty of
  TyVarTy v -> case lookupLocal env v of
    Just k -> pure (Core.TyVar (Core.L (varOcc v) k))
    Nothing -> convError env ("type variable with no binder in scope: " ++ varOcc v)
  AppTy f a -> Core.TyApp <$> go env f <*> go env a
  TyConApp tc tys
    | isTypeSynonymTyCon tc -> convError env "internal: type synonym left after expansion"
    | otherwise -> do
        n <- liftEither env (externalName (tyConName tc))
        -- A tprom needs the declaration that holds the constructor.
        case isPromotedDataCon_maybe tc of
          Just dc -> referConTyCon env dc
          Nothing -> referTyCon n tc
        args <- traverse (go env) tys
        pure ((if isPromotedDataCon tc then Core.TyProm else Core.TyCon) n args)
  FunTy af w a r -> do
    m <- convertMult env w
    Core.Arrow (funFlag af) m <$> go env a <*> go env r
  ForAllTy (Bndr v flag) body -> do
    (env', b) <- convertTyCoBndr env v
    Core.Forall b (convertVis flag) <$> go env' body
  LitTy (NumTyLit n) -> pure (Core.TyNum n)
  LitTy (StrTyLit s) -> pure (Core.TyStr (unpackFS s))
  LitTy (CharTyLit c) -> Core.TyChar <$> codePoint env c
  CastTy t co -> Core.TyCast <$> go env t <*> convertCo env co
  CoercionTy co -> Core.TyCo <$> convertCo env co

-- | Records the tycon of a constructor: the declaration that holds it
-- (a data instance's R: tycon for its constructors).
referConTyCon :: Env -> DataCon -> Conv ()
referConTyCon env dc = do
  n <- liftEither env (externalName (tyConName tc))
  referTyCon n tc
  where
    tc = dataConTyCon dc

-- | MULT of an arrow or a field.
convertMult :: Env -> Type -> Conv Core.Mult
convertMult env w
  | isManyTy w = pure Core.Many
  | isOneTy w = pure Core.One
  | otherwise = Core.MultTy <$> convertType env w

-- | FLAG of an arrow.
funFlag :: FunTyFlag -> Core.FunFlag
funFlag FTF_T_T = Core.TT
funFlag FTF_T_C = Core.TC
funFlag FTF_C_T = Core.CT
funFlag FTF_C_C = Core.CC

-- | VIS of a forall or a TCB.
convertVis :: ForAllTyFlag -> Core.Vis
convertVis Required = Core.Required
convertVis Specified = Core.Specified
convertVis Inferred = Core.Inferred

-- | A coercion as its summary: role and the two sides (D158).
convertCo :: Env -> Coercion -> Conv Core.Co
convertCo env co = do
  l' <- convertType env l
  r' <- convertType env r
  pure (Core.Co (convertRole (coercionRole co)) l' r')
  where
    Pair l r = coercionKind co

-- | ROLE.
convertRole :: Role -> Core.Role
convertRole Nominal = Core.Nominal
convertRole Representational = Core.Representational
convertRole Phantom = Core.Phantom

-- | A type or coercion variable binder: tybndr with its kind, or
-- cobndr with its ~# type. The kind is converted outside the binder's
-- scope; the returned env has the binder in it.
convertTyCoBndr :: Env -> Var -> Conv (Env, Core.Bndr)
convertTyCoBndr env v = do
  t <- convertType env (varType v)
  k <- freshKey
  let n = Core.L (varOcc v) k
  pure (bind v k env, if isCoVar v then Core.CoBndr n t else Core.TyBndr n t)

-- | The code point of a char, checked against the reader's range
-- 0..#x10FFFF. A Haskell Char is always in it: this is defensive.
codePoint :: Env -> Char -> Conv Int
codePoint env c
  | n <= 0x10FFFF = pure n
  | otherwise = convError env ("code point out of range: " ++ decimal (toInteger n))
  where
    n = ord c
