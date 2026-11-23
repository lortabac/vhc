{-# LANGUAGE ConstraintKinds, FlexibleContexts, OverloadedStrings #-}
-- Mini parser, written against MonadParsec PErr Text m and MonadState
-- Env m, so it runs at any stack that has both. Everything overloaded
-- is INLINABLE: GHC can then specialise it at the stacks in Main
-- (other package), down into megaparsec's own INLINE code.
--
-- Env changes only after a construct is parsed (let: after ";", fn:
-- after ")"), so a failed or recovered statement leaves no trace. With
-- that, a stack with the state over the parser (rolled back on errors)
-- and one with it under the parser (not rolled back) give equal results.
module Mini.Parser
  ( Mini, env0
  , sc, lexeme, symbol, keyword, identifier
  , declareVar, lookupVar, declareFun, checkCall, withScope
  , term, expr, stmt, stmtR, block, fnDecl, program
  ) where

import Control.Monad (void, when)
import Control.Monad.Combinators.Expr (Operator (..), makeExprParser)
import Control.Monad.State.Class (MonadState, get, gets, modify', put)
import Data.Char (isAlpha, isAlphaNum)
import qualified Data.List.NonEmpty as NE
import Data.Map.Strict (Map)
import qualified Data.Map.Strict as M
import qualified Data.Set as S
import Data.Text (Text)
import qualified Data.Text as T
import Text.Megaparsec
import Text.Megaparsec.Char
import qualified Text.Megaparsec.Char.Lexer as L
import Mini.Syntax

type Mini m = (MonadParsec PErr Text m, MonadState Env m)

type P m = MonadParsec PErr Text m

-- ids start at a round-dependent base
env0 :: Int -> Env
env0 r = Env [M.empty] M.empty (r * 1000003)

-- lexer

sc :: P m => m ()
sc = L.space space1 (L.skipLineComment "//") (L.skipBlockComment "/*" "*/")
{-# INLINABLE sc #-}

lexeme :: P m => m a -> m a
lexeme = L.lexeme sc
{-# INLINABLE lexeme #-}

symbol :: P m => Text -> m Text
symbol = L.symbol sc
{-# INLINABLE symbol #-}

idChar :: Char -> Bool
idChar c = isAlphaNum c || c == '_'

keywords :: [Text]
keywords = ["fn", "let", "if", "else", "while", "return", "print", "true", "false"]

keyword :: P m => Text -> m ()
keyword k = lexeme (try (string k *> notFollowedBy (satisfy idChar)))
{-# INLINABLE keyword #-}

-- offset and name
identifier :: P m => m (Int, Text)
identifier = lexeme (try p) <?> "identifier"
  where
    p = do
      o <- getOffset
      n <- T.cons <$> satisfy isAlpha <*> takeWhileP Nothing idChar
      when (n `elem` keywords) $
        setOffset o >> unexpected (Tokens (NE.fromList (T.unpack n)))
      pure (o, n)
{-# INLINABLE identifier #-}

-- "=" but not "=="; "!" but not "!="
notEq :: P m => Char -> m Char
notEq c = lexeme (try (char c <* notFollowedBy (char '=')))
{-# INLINABLE notEq #-}

comma, semi :: P m => m ()
comma = void (symbol ",")
semi = void (symbol ";")
{-# INLINABLE comma #-}
{-# INLINABLE semi #-}

-- scope helpers

custom :: P m => Int -> PErr -> m ()
custom o e = registerParseError (FancyError o (S.singleton (ErrorCustom e)))
{-# INLINABLE custom #-}

fresh :: MonadState Env m => m Int
fresh = do
  e <- get
  let i = envNext e
  put e { envNext = i + 1 }
  pure i
{-# INLINABLE fresh #-}

declareVar :: Mini m => Int -> Text -> m Int
declareVar o n = do
  e <- get
  case envScopes e of
    s : ss
      | Just i <- M.lookup n s -> custom o (Redeclared n) >> pure i
      | otherwise -> do
          let i = envNext e
          put e { envScopes = M.insert n i s : ss, envNext = i + 1 }
          pure i
    [] -> pure (-1)
{-# INLINABLE declareVar #-}

findVar :: Text -> [Map Text Int] -> Maybe Int
findVar n = foldr (\s r -> maybe r Just (M.lookup n s)) Nothing

lookupVar :: Mini m => Int -> Text -> m Int
lookupVar o n = do
  v <- gets (findVar n . envScopes)
  case v of
    Just i -> pure i
    Nothing -> custom o (Undeclared n) >> pure (-1)
{-# INLINABLE lookupVar #-}

declareFun :: Mini m => Int -> Text -> Int -> m ()
declareFun o n k = do
  e <- get
  if M.member n (envFuns e)
    then custom o (Redeclared n)
    else put e { envFuns = M.insert n k (envFuns e) }
{-# INLINABLE declareFun #-}

checkCall :: Mini m => Int -> Text -> Int -> m ()
checkCall o n k = do
  e <- get
  case M.lookup n (envFuns e) of
    Just k' | k' == k -> pure ()
            | otherwise -> custom o (Arity n k' k)
    Nothing
      | Just _ <- findVar n (envScopes e) -> custom o (NotFun n)
      | otherwise -> custom o (Undeclared n)
{-# INLINABLE checkCall #-}

-- run p in a new innermost scope
withScope :: MonadState Env m => Map Text Int -> m a -> m a
withScope s0 p = do
  modify' (\e -> e { envScopes = s0 : envScopes e })
  x <- p
  modify' (\e -> e { envScopes = drop 1 (envScopes e) })
  pure x
{-# INLINABLE withScope #-}

-- expressions

args :: Mini m => m [Expr]
args = between (symbol "(") (symbol ")") (sepBy expr comma)
{-# INLINABLE args #-}

term :: Mini m => m Expr
term = choice
  [ ENum <$> lexeme L.decimal
  , EStr . T.pack <$> lexeme (char '"' *> manyTill L.charLiteral (char '"'))
  , EBool True <$ keyword "true"
  , EBool False <$ keyword "false"
  , identifier >>= varOrCall
  , between (symbol "(") (symbol ")") expr
  , EList <$> between (symbol "[") (symbol "]") (sepBy expr comma)
  ] <?> "expression"
  where
    varOrCall (o, n) =
      (do as <- args; checkCall o n (length as); pure (ECall n as))
        <|> (EVar <$> lookupVar o n)
{-# INLINABLE term #-}

expr :: Mini m => m Expr
expr = makeExprParser term
  [ [Prefix (foldr1 (.) <$> some (EUn '-' <$ symbol "-" <|> EUn '!' <$ notEq '!'))]
  , [l "*", l "/", l "%"]
  , [l "+", l "-"]
  , [n "<=", n "<", n ">=", n ">"]
  , [n "==", n "!="]
  , [l "&&"]
  , [l "||"]
  ]
  where
    l o = InfixL (EBin o <$ symbol o)
    n o = InfixN (EBin o <$ symbol o)
{-# INLINABLE expr #-}

-- statements

block :: Mini m => m [Stmt]
block = symbol "{" *> withScope M.empty (manyTill stmtR (symbol "}"))
{-# INLINABLE block #-}

cond :: Mini m => m Expr
cond = between (symbol "(") (symbol ")") expr
{-# INLINABLE cond #-}

stmt :: Mini m => m Stmt
stmt = choice
  [ keyword "let" *> letS
  , keyword "if" *> ifS
  , keyword "while" *> (SWhile <$> cond <*> block)
  , keyword "return" *> (SRet <$> optional expr <* semi)
  , keyword "print" *> (SPrint <$> sepBy1 expr comma <* semi)
  , identifier >>= named
  ] <?> "statement"
  where
    letS = do
      (o, n) <- identifier
      _ <- notEq '='
      e <- expr
      semi
      i <- declareVar o n
      pure (SLet i e)
    ifS = do
      c <- cond
      t <- block
      el <- option [] (keyword "else" *> (block <|> (pure <$> (keyword "if" *> ifS))))
      pure (SIf c t el)
    named (o, n) =
      (do as <- args; semi; checkCall o n (length as); pure (SCall n as))
        <|> (do _ <- notEq '='; e <- expr; semi; i <- lookupVar o n; pure (SSet i e))
{-# INLINABLE stmt #-}

-- On error: skip to after the next ";" or to the next "}", register the
-- error, go on. If nothing moved (end of input), the error is fatal:
-- this keeps many/manyTill from looping.
stmtR :: Mini m => m Stmt
stmtR = do
  o <- getOffset
  withRecovery (skip o) stmt
  where
    skip o e = do
      _ <- takeWhileP Nothing (\c -> c /= ';' && c /= '}')
      _ <- optional (char ';')
      o' <- getOffset
      if o' == o
        then parseError e
        else SBad <$ (registerParseError e >> sc)
{-# INLINABLE stmtR #-}

-- the function is declared before its body, so it can recurse
fnDecl :: Mini m => m Stmt
fnDecl = do
  keyword "fn"
  (o, n) <- identifier
  ps <- between (symbol "(") (symbol ")") (sepBy identifier comma)
  declareFun o n (length ps)
  ids <- mapM (const fresh) ps
  _ <- symbol "{"
  body <- withScope (M.fromList (zip (map snd ps) ids)) (manyTill stmtR (symbol "}"))
  pure (SFun n ids body)
{-# INLINABLE fnDecl #-}

program :: Mini m => m [Stmt]
program = sc *> manyTill (fnDecl <|> stmtR) eof
{-# INLINABLE program #-}
