-- | The implicit bindings of a module's tycons: class-op selectors and
-- constructor wrappers. A port of GHC's mkImplicitBinds
-- (GHC/CoreToStg/AddImplicitBinds.hs), without the worker bindings
-- and their ticks.
module VHC.Export.Implicit
  ( implicitBinds
  , classSelectors
  ) where

import Control.Monad (forM_, unless, when)
import Data.Maybe (mapMaybe)

import GHC.Core (Bind (..), CoreBind, bindersOfBinds)
import GHC.Core.Class (Class, classAllSelIds)
import GHC.Core.DataCon (dataConWrapId_maybe)
import GHC.Core.TyCon
  ( TyCon
  , isAlgTyCon
  , isBoxedDataTyCon
  , tyConClass_maybe
  , tyConDataCons
  )
import GHC.Types.Id (dataConWrapUnfolding_maybe)
import GHC.Types.Id.Make (mkDictSelRhs)
import GHC.Types.Name (isExternalName, nameModule_maybe)
import GHC.Types.Var (Var, varName)
import GHC.Types.Var.Set (elemVarSet, mkVarSet)
import GHC.Unit.Types (Module)

import VHC.Export.Names (nameOcc)

{- Note [Implicit bindings]

GHC adds these bindings late, in CorePrep (addImplicitBinds), so
mg_binds doesn't have them. The plugin makes them the same way:

- The tycons are GHC's cg_tycons: the AlgTyCons of mg_tcs, in mg_tcs
  order. So a data-instance rep tycon comes where mg_tcs has it, not
  after the declarations. The bindings come before mg_binds.
- For a class: its selectors (classAllSelIds, superclasses then
  methods), with mkDictSelRhs as the right-hand side. Each selector
  also gets a dictsel mark (classSelectors), from the same list, so a
  binding and its mark can't disagree.
- For a boxed data type (isBoxedDataTyCon): the wrapper of each
  constructor that has one, bound to its unfolding template. A
  wrapper with no template is an internal error (GHC skips it).
- No worker bindings: workers are primitive.

A unary class's selector is \ @a (d :: C a) -> sel @a d, an
application of itself. The backend erases unary dictionaries, so it
must erase that application too.

A newtype is not isBoxedDataTyCon, so no newtype wrapper is bound.
Its worker and wrapper have compulsory unfoldings, which simpleOptPgm
inlines before the plugin runs, so they never occur in an expression.

A wrapper has GHC's INLINE CONLIKE pragma active in the final phase
(activateDuringFinal) and a srcsystem unfolding. A selector has no
INFO: its only extra is the "Class op" BuiltinRule, which is not
exported (binderRules).
-}

-- | The implicit bindings of the tycons, in GHC's order
-- (Note [Implicit bindings]). The binders must be External names of
-- this module, and none may be in the given mg_binds.
implicitBinds :: Module -> [TyCon] -> [CoreBind] -> Either String [CoreBind]
implicitBinds this tcs binds = do
  implicit <- concat <$> traverse tyConBinds (filter isAlgTyCon tcs)
  let bound = mkVarSet (bindersOfBinds binds)
  forM_ (bindersOfBinds implicit) $ \v -> do
    unless (isExternalName (varName v) && nameModule_maybe (varName v) == Just this) $
      Left (occ v ++ ": internal: an implicit binding of another module")
    when (v `elemVarSet` bound) $
      Left (occ v ++ ": internal: an implicit binding is also in mg_binds")
  pure implicit
  where
    occ = nameOcc . varName

-- | The selectors, then the wrappers, of one tycon.
tyConBinds :: TyCon -> Either String [CoreBind]
tyConBinds tc = do
  wraps <-
    if isBoxedDataTyCon tc
      then traverse wrapper (mapMaybe dataConWrapId_maybe (tyConDataCons tc))
      else pure []
  pure (sels ++ wraps)
  where
    sels = [NonRec op (mkDictSelRhs cls i) | (op, cls, i) <- classSelectors [tc]]

-- | The selectors of the classes among the tycons, in the order of
-- their bindings: each with its class and the index of the field it
-- selects (mkDictSelRhs's).
classSelectors :: [TyCon] -> [(Var, Class, Int)]
classSelectors tcs =
  [ (op, cls, i)
  | tc <- filter isAlgTyCon tcs
  , Just cls <- [tyConClass_maybe tc]
  , (op, i) <- zip (classAllSelIds cls) [0 ..]
  ]

-- | A wrapper bound to its unfolding template.
wrapper :: Var -> Either String CoreBind
wrapper w = case dataConWrapUnfolding_maybe w of
  Just tmpl -> Right (NonRec w tmpl)
  Nothing ->
    Left
      ( nameOcc (varName w)
          ++ ": internal: a constructor wrapper with no template"
      )
