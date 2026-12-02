-- MonoLocalBinds: the Refl matches on eqT are GADT matches
-- (-Wgadt-mono-local-binds).
{-# LANGUAGE MonoLocalBinds #-}

-- | Drops the unfoldings of imported ids before GHC desugars the
-- module (Note [Imported unfoldings]).
module VHC.Export.Strip
  ( stripImported
  ) where

import Data.Data (Data, eqT, gmapT)
import Data.Type.Equality ((:~:) (Refl))

import GHC.Core (hasCoreUnfolding, isCompulsoryUnfolding, noUnfolding)
import GHC.Core.TyCo.Rep (Coercion, Type)
import GHC.Hs.Extension (GhcTc)
import GHC.Hs.Instances ()
import GHC.Tc.Types (TcGblEnv (tcg_binds, tcg_mod, tcg_rules))
import GHC.Types.Id
  ( hasNoBinding
  , idName
  , idUnfolding
  , isClassOpId
  , isDataConWorkId
  , isDataConWrapId
  , setIdUnfolding
  )
import GHC.Types.Name (nameIsLocalOrFrom)
import GHC.Types.Name.Occurrence (isDefaultMethodOcc, occName)
import GHC.Types.SrcLoc (GenLocated (L))
import GHC.Types.Var (Id, isGlobalId)
import GHC.Unit.Types (Module)
import Language.Haskell.Syntax.Expr (HsExpr (HsVar))

{- Note [Imported unfoldings]

The exported Core must name only binders that the imported module's
desugared Core has (spec 14 item 25). GHC's desugarer breaks this:
its simpleOptPgm (called by deSugar in GHC.HsToCore) uses the
unfoldings of imported ids, and those come from the exporter's .hi,
so they hold the exporter's *optimized* Core. Two paths, both in
GHC.Core.SimpleOpt:

1. simple_app inlines a compulsory unfolding. A default method $dm
   has one, so `$cop = $dmop @T d` becomes the $dm body, which can
   name optimizer binders like fromJust1. At -O0 too.
2. exprIsConApp_maybe expands an arity-0 unfolding to do
   case-of-known-constructor, so `case cfg of Cfg a _ -> ...` pulls
   in cfg's optimized body (cfg2, ...). At -O1, where the .hi has
   unfoldings. Stable ones (INLINE, INLINABLE) too.

So, in typeCheckResultAction, we walk tcg_binds and tcg_rules (rules go
through simpleOpt too) and, at each HsVar of an imported global id
with a Core unfolding, set the occurrence's unfolding to none. Strip:
- a $dm with its compulsory unfolding;
- any other non-compulsory unfolding (vanilla or stable).
Keep:
- OtherCon unfoldings (realWorld#, proxy#): no Core, simpleOpt never
  expands them;
- other compulsory unfoldings (unsafeCoerce#, coerce, seq, oneShot,
  newtype wrappers): GHC must inline them, they have no binding;
- ids with no binding (primops, FCalls, unboxed tuple workers...);
- data-con workers and wrappers, class-op selectors: the importer
  builds their unfoldings itself from the tycon or class, never from
  the .hi's Core. exprIsConApp_maybe needs the wrapper's. The
  worker/wrapper keep is defensive: a source constructor is a
  ConLikeTc, desugared through dataConWrapId, never an HsVar, so no
  fixture reaches it.
Test the $dm case first: hasNoBinding is true for any compulsory
unfolding.

Not walked: tcg_imp_specs (GHC's dsImpSpecs needs the unfolding to make
its copy; our desugarImpSpec does no simpleOpt), and evidence (Core
vars, not HsVar).

Not covered:
- a nullary imported pattern-synonym builder. Known trigger at -O1:
  `case P of ...` with `pattern P = Cfg [1,2,3] "xyz"` in another
  module gives the builder's optimizer binder ($bP3). dsHsConLike
  finds the builder with dsLookupGlobalId: no HsVar to strip.
- the DFun branch of exprIsConApp_maybe (a case on an imported
  dictionary). No known trigger.

Side effects, none used by VHC:
- GHC's own .o and .hi of the module get less cross-module inlining.
  Also a worse loop breaker for $fFoo/$cop (GHC inlines the $dm to
  break that recursion): slower code only.
- The pattern-match checker also sees the stripped ids
  (exprIsConApp_maybe), so its warnings can differ.
- HIE files get the stripped binds.

The walk is a gmapT that stops at Type and Coercion (big, no HsVar).
Data comes from GHC.Hs.Instances. Abstract types (Var, Name, TyCon,
the evidence binds) have no children for gmapT, so it never looks
inside them.
-}

-- | The module's binds and rules with imported unfoldings dropped at
-- their HsVar sites (Note [Imported unfoldings]).
stripImported :: TcGblEnv -> TcGblEnv
stripImported env =
  env
    { tcg_binds = strip m (tcg_binds env)
    , tcg_rules = strip m (tcg_rules env)
    }
  where
    m = tcg_mod env

-- | The walk: gmapT over x, fixVar at each HsExpr, stops at Type and
-- Coercion.
strip :: forall a. Data a => Module -> a -> a
strip m x
  | Just Refl <- eqT @a @Type = x
  | Just Refl <- eqT @a @Coercion = x
  | Just Refl <- eqT @a @(HsExpr GhcTc) = gmapT (strip m) (fixVar m x)
  | otherwise = gmapT (strip m) x

-- | An HsVar with its unfolding dropped, if it strips.
fixVar :: Module -> HsExpr GhcTc -> HsExpr GhcTc
fixVar m (HsVar e (L l v))
  | strips m v = HsVar e (L l (v `setIdUnfolding` noUnfolding))
fixVar _ e = e

-- | Does v lose its unfolding? It must be imported, global, with a
-- Core unfolding (not OtherCon). Then: a $dm with its compulsory unfolding, or a
-- non-compulsory unfolding the importer read from the .hi.
strips :: Module -> Id -> Bool
strips m v =
  isGlobalId v
    && not (nameIsLocalOrFrom m (idName v))
    && hasCoreUnfolding unf
    && (isDm || fromIface)
  where
    unf = idUnfolding v
    isDm = isDefaultMethodOcc (occName v) && isCompulsoryUnfolding unf
    fromIface =
      not (isCompulsoryUnfolding unf)
        && not (hasNoBinding v)
        && not (isDataConWrapId v)
        && not (isDataConWorkId v)
        && not (isClassOpId v)
