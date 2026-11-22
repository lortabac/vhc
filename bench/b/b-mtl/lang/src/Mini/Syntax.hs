-- Mini: the AST, our custom error type and the parser state.
module Mini.Syntax
  ( Expr (..), Stmt (..), PErr (..), Env (..)
  ) where

import Data.Map.Strict (Map)
import Data.Text (Text)
import qualified Data.Text as T
import Text.Megaparsec (ShowErrorComponent (..))

-- EVar and SLet/SSet hold the variable's id (-1: undeclared)
data Expr
  = ENum !Int
  | EStr !Text
  | EBool !Bool
  | EVar !Int
  | ECall !Text ![Expr]
  | EList ![Expr]
  | EUn !Char !Expr
  | EBin !Text !Expr !Expr
  deriving (Eq, Show)

data Stmt
  = SLet !Int !Expr
  | SSet !Int !Expr
  | SCall !Text ![Expr]
  | SIf !Expr ![Stmt] ![Stmt]
  | SWhile !Expr ![Stmt]
  | SRet !(Maybe Expr)
  | SPrint ![Expr]
  | SFun !Text ![Int] ![Stmt]
  | SBad -- a statement skipped by error recovery
  deriving (Eq, Show)

-- registered (non-fatal) errors
data PErr
  = Undeclared Text
  | Redeclared Text
  | Arity Text Int Int -- name, expected, given
  | NotFun Text
  deriving (Eq, Ord, Show)

instance ShowErrorComponent PErr where
  showErrorComponent e = case e of
    Undeclared n -> "undeclared name '" ++ T.unpack n ++ "'"
    Redeclared n -> "'" ++ T.unpack n ++ "' is already declared in this scope"
    Arity n k m -> "'" ++ T.unpack n ++ "' takes " ++ show k ++ " argument(s), given " ++ show m
    NotFun n -> "'" ++ T.unpack n ++ "' is a variable, not a function"
  errorComponentLen e = T.length $ case e of
    Undeclared n -> n
    Redeclared n -> n
    Arity n _ _ -> n
    NotFun n -> n

-- scopes (innermost first): name to id; functions: name to arity;
-- the next fresh id
data Env = Env
  { envScopes :: [Map Text Int]
  , envFuns :: !(Map Text Int)
  , envNext :: !Int
  }
