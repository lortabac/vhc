-- | The conversion monad: a counter for binder keys, a count of the
-- join points demoted, and an error. The scope is passed by hand, in
-- an Env.
module VHC.Export.Conv
  ( Conv
  , runConv
  , freshKey
  , countJoin
  , Env (..)
  , Capi (..)
  , CapiTable
  , topEnv
  , bind
  , lookupLocal
  , convError
  , liftEither
  ) where

import Data.Map.Strict (Map)
import qualified Data.Map.Strict as Map

import GHC.Types.Var (Var)
import GHC.Types.Var.Env (VarEnv, emptyVarEnv, extendVarEnv, lookupVarEnv)

import VHC.Export.Core (Key)
import VHC.Export.Names (TopNames)

-- | State: the next key and the join count. Keys only have to be
-- distinct in an entry.
newtype Conv a = Conv (St -> Either String (a, St))

-- | The state of a run.
data St = St
  { stKey :: Key
  , stJoins :: Int
  }

-- | Functor by hand: no transformers.
instance Functor Conv where
  fmap f (Conv g) = Conv (\st -> fmap (\(a, st') -> (f a, st')) (g st))

-- | Applicative by hand.
instance Applicative Conv where
  pure a = Conv (\st -> Right (a, st))
  Conv f <*> Conv g = Conv $ \st -> do
    (h, st1) <- f st
    (a, st2) <- g st1
    pure (h a, st2)

-- | Monad by hand.
instance Monad Conv where
  Conv g >>= k = Conv $ \st -> do
    (a, st1) <- g st
    let Conv h = k a
    h st1

-- | Runs a conversion with keys from 0. One run per top-level entry.
-- Also returns the number of join points it demoted.
runConv :: Conv a -> Either String (a, Int)
runConv (Conv g) = do
  (a, st) <- g (St {stKey = 0, stJoins = 0})
  pure (a, stJoins st)

-- | A new binder key.
freshKey :: Conv Key
freshKey = Conv (\st -> Right (stKey st, st {stKey = stKey st + 1}))

-- | Counts one demoted join point.
countJoin :: Conv ()
countJoin = Conv (\st -> Right ((), st {stJoins = stJoins st + 1}))

-- | What a conversion sees: the top-level names, the capi targets,
-- the local scope, and the occ of the top-level binder being
-- converted, for messages.
data Env = Env
  { envTop :: TopNames
  , envCapi :: CapiTable
  , envScope :: Scope
  , envBinder :: String
  }

-- | A capi import's TARGET and HEADER, from its declaration: the C
-- name, ISFUN and the header (Note [Foreign declarations] in
-- VHC.Export.Foreign).
data Capi = Capi
  { capiName :: String
  , capiIsFun :: Bool
  , capiHeader :: Maybe String
  }

-- | GHC's capi label to its Capi. Lookup only: never iterated.
type CapiTable = Map String Capi

-- | Local variable to the key of its innermost binder. Lookup and
-- extend only: never iterated.
newtype Scope = Scope (VarEnv Key)

-- | The env of a top-level entry: no locals and no capi targets.
topEnv :: TopNames -> String -> Env
topEnv top occ =
  Env {envTop = top, envCapi = Map.empty, envScope = Scope emptyVarEnv, envBinder = occ}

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
