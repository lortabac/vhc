-- | The conversion monad: a counter for binder keys and an error. The
-- scope is passed by hand, in an Env.
module VHC.Export.Conv
  ( Conv
  , runConv
  , freshKey
  , Env (..)
  , topEnv
  , bind
  , lookupLocal
  , convError
  , liftEither
  ) where

import GHC.Types.Var (Var)
import GHC.Types.Var.Env (VarEnv, emptyVarEnv, extendVarEnv, lookupVarEnv)

import VHC.Export.Core (Key)
import VHC.Export.Names (TopNames)

-- | State: the next key. Keys only have to be distinct in an entry.
newtype Conv a = Conv (Int -> Either String (a, Int))

-- | Functor by hand: no transformers.
instance Functor Conv where
  fmap f (Conv g) = Conv (\n -> fmap (\(a, n') -> (f a, n')) (g n))

-- | Applicative by hand.
instance Applicative Conv where
  pure a = Conv (\n -> Right (a, n))
  Conv f <*> Conv g = Conv $ \n -> do
    (h, n1) <- f n
    (a, n2) <- g n1
    pure (h a, n2)

-- | Monad by hand.
instance Monad Conv where
  Conv g >>= k = Conv $ \n -> do
    (a, n1) <- g n
    let Conv h = k a
    h n1

-- | Runs a conversion with keys from 0. One run per top-level entry.
runConv :: Conv a -> Either String a
runConv (Conv g) = fst <$> g 0

-- | A new binder key.
freshKey :: Conv Key
freshKey = Conv (\n -> Right (n, n + 1))

-- | What a conversion sees: the top-level names, the local scope, and
-- the occ of the top-level binder being converted, for messages.
data Env = Env
  { envTop :: TopNames
  , envScope :: Scope
  , envBinder :: String
  }

-- | Local variable to the key of its innermost binder. Lookup and
-- extend only: never iterated.
newtype Scope = Scope (VarEnv Key)

-- | The env of a top-level entry: no locals.
topEnv :: TopNames -> String -> Env
topEnv top occ = Env {envTop = top, envScope = Scope emptyVarEnv, envBinder = occ}

-- | Binds a variable to a key. An older binding of the same variable
-- is hidden: the innermost one wins.
bind :: Var -> Key -> Env -> Env
bind v k env = env {envScope = Scope (extendVarEnv s v k)}
  where
    Scope s = envScope env

-- | The key of a variable's innermost binder in scope.
lookupLocal :: Env -> Var -> Maybe Key
lookupLocal env = lookupVarEnv s
  where
    Scope s = envScope env

-- | Fails with "BINDER: msg". The plugin puts "MOD: " in front.
convError :: Env -> String -> Conv a
convError env msg = Conv (\_ -> Left (envBinder env ++ ": " ++ msg))

-- | Lifts an Either, as convError does with its Left.
liftEither :: Env -> Either String a -> Conv a
liftEither env = either (convError env) pure
