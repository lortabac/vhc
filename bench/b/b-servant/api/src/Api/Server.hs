-- The handlers. State is in IORefs, a fresh set per app, so each round
-- of the workload starts from the same state. List sizes are capped so
-- servant's routing and rendering do most of the work, not our code.
module Api.Server (app) where

import Api
import Api.Types
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Reader (ReaderT, ask, runReaderT)
import qualified Data.ByteString.Lazy.Char8 as BL8
import Data.IORef
import qualified Data.IntMap.Strict as IM
import Data.List (sortOn)
import qualified Data.Map.Strict as M
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import qualified Data.Text as T
import Servant
import Servant.Server.Generic (AsServerT)

data Env = Env
  { envItems :: IORef (IM.IntMap Item)
  , envNext :: IORef Int
  , envNotes :: IORef (IM.IntMap Note) }

type AppM = ReaderT Env Handler

app :: IO Application
app = do
  env <- Env <$> newIORef (IM.fromList [ (i, seedItem i) | i <- [1 .. 50] ])
             <*> newIORef 51 <*> newIORef IM.empty
  pure (serveWithContext api ctx
          (hoistServerWithContext api (Proxy :: Proxy '[BasicAuthCheck User])
             (\m -> runReaderT m env) server))
  where ctx = check :. EmptyContext

-- alice and bob log in; a bad password or an unknown name is 401,
-- carol is 403.
check :: BasicAuthCheck User
check = BasicAuthCheck $ \(BasicAuthData u p) -> pure $ case (u, p) of
  ("alice", "secret") -> Authorized alice
  ("bob", "hunter2") -> Authorized bob
  ("alice", _) -> BadPassword
  ("bob", _) -> BadPassword
  ("carol", _) -> Unauthorized
  _ -> NoSuchUser

server :: ServerT API AppM
server = itemsS :<|> usersS :<|> mathS :<|> textS :<|> miscS :<|> notesS

tshow :: Int -> Text
tshow = T.pack . show

bad :: ServerError -> String -> AppM a
bad e msg = throwError e { errBody = BL8.pack msg }

clamp :: Int -> Int -> Int -> Int
clamp lo hi = max lo . min hi

-- items --

seedItem :: Int -> Item
seedItem i = Item i ("item-" <> tshow i) tags (100 + (i * 37) `mod` 900) (i `mod` 13)
  where tags = [ t | (k, t) <- zip [0 :: Int ..] ["red", "blue", "big", "small", "sale"]
               , (i + k) `mod` 3 == 0 ]

allItems :: AppM (IM.IntMap Item)
allItems = ask >>= liftIO . readIORef . envItems

fetch :: Int -> AppM Item
fetch i = allItems >>= maybe (bad err404 ("no item " ++ show i)) pure . IM.lookup i

store :: Item -> AppM Item
store it = do
  env <- ask
  liftIO (modifyIORef' (envItems env) (IM.insert (itemId it) it))
  pure it

create :: NewItem -> AppM (Headers '[Header "Location" Text] Item)
create (NewItem n ts p q)
  | p < 0 = bad err400 "negative price"
  | otherwise = do
      env <- ask
      i <- liftIO (atomicModifyIORef' (envNext env) (\k -> (k + 1, k)))
      it <- store (Item i n (take 10 ts) p q)
      pure (addHeader ("/items/" <> tshow i) it)

lookupItem :: Int -> AppM (Union '[WithStatus 200 Item, WithStatus 404 Text])
lookupItem i = do
  m <- IM.lookup i <$> allItems
  case m of
    Just it -> respond (WithStatus it :: WithStatus 200 Item)
    Nothing -> respond (WithStatus ("no item " <> tshow i) :: WithStatus 404 Text)

itemsS :: ServerT ItemsAPI AppM
itemsS = list :<|> (IM.size <$> allItems) :<|> stats :<|> search :<|> create
    :<|> fetch :<|> replace :<|> remove :<|> (fmap itemTags . fetch) :<|> addTags
    :<|> (fmap (tshow . itemPrice) . fetch) :<|> setPrice :<|> lookupItem
  where
    list ms mo ml = do
      xs <- IM.elems <$> allItems
      let sorted = case ms of
            Just ByName -> sortOn itemName xs
            Just ByPrice -> sortOn (\it -> (itemPrice it, itemId it)) xs
            _ -> xs
      pure (take (clamp 1 20 (fromMaybe 10 ml)) (drop (max 0 (fromMaybe 0 mo)) sorted))
    stats = do
      ps <- map itemPrice . IM.elems <$> allItems
      pure (Stats (length ps) (sum ps) (maximum (0 : ps)))
    search q tags = do
      xs <- IM.elems <$> allItems
      pure (take 20 [ it | it <- xs, q `T.isInfixOf` itemName it
                         , all (`elem` itemTags it) tags ])
    replace i (NewItem n ts p q) = fetch i >> store (Item i n (take 10 ts) p q)
    remove i
      | i <= 50 = bad err409 "seed items stay"
      | otherwise = do
          _ <- fetch i
          env <- ask
          liftIO (modifyIORef' (envItems env) (IM.delete i))
          pure NoContent
    addTags i ts = do
      it <- fetch i
      store it { itemTags = take 10 (itemTags it ++ ts) }
    setPrice i p
      | p < 0 = bad err400 "negative price"
      | otherwise = fetch i >>= \it -> store it { itemPrice = p }

-- users --

alice, bob :: User
alice = User 1 "alice" "alice@example.org" [Admin, Staff]
bob = User 2 "bob" "bob@example.org" [Staff]

usersList :: [User]
usersList =
  [ alice, bob
  , User 3 "carol" "carol@example.org" [Guest]
  , User 4 "dave" "dave@example.org" [Staff, Guest]
  , User 5 "eve" "eve@example.org" [Guest]
  , User 6 "frank" "frank@example.org" [Admin]
  , User 7 "grace" "grace@example.org" [Staff]
  , User 8 "heidi" "heidi@example.org" [] ]

findUser :: Int -> AppM User
findUser u = maybe (bad err404 ("no user " ++ show u)) pure
                   (lookup u [ (userId x, x) | x <- usersList ])

usersS :: ServerT UsersAPI AppM
usersS = list :<|> findUser :<|> (fmap userName . findUser) :<|> friends :<|> me
    :<|> pure :<|> secret
  where
    list mr = pure (maybe usersList (\r -> filter (elem r . userRoles) usersList) mr)
    friends u ml = do
      _ <- findUser u
      pure [ (u * k) `mod` 8 + 1 | k <- [1 .. clamp 0 20 (fromMaybe 5 ml)] ]
    me = maybe (bad err401 "no X-User") findUser
    secret usr n = pure ("secret " <> tshow n <> " for " <> userName usr)

-- math --

fibs :: [Integer]
fibs = 0 : scanl (+) 1 fibs

mathS :: ServerT MathAPI AppM
mathS = (\a b -> pure (a + b)) :<|> (\a b -> pure (a * b)) :<|> (\a b -> pure (gcd a b))
    :<|> fib :<|> collatz :<|> primes :<|> range :<|> (pure . sum)
  where
    fib n | n < 0 || n > 90 = bad err400 "fib: n in 0..90"
          | otherwise = pure (fibs !! n)
    collatz n | n < 1 || n > 100000 = bad err400 "collatz: n in 1..100000"
              | otherwise = pure (steps n 0)
    steps :: Int -> Int -> Int
    steps 1 k = k
    steps m k = steps (if even m then m `div` 2 else 3 * m + 1) (k + 1)
    primes u
      | u > 2000 = bad err400 "primes: upto at most 2000"
      | otherwise = pure [ p | p <- [2 .. u]
                             , all (\d -> p `mod` d /= 0) (takeWhile (\d -> d * d <= p) [2 ..]) ]
    range a b ms
      | step <= 0 = bad err400 "range: step must be > 0"
      | not (null (drop 500 xs)) = bad err400 "range: at most 500"
      | otherwise = pure xs
      where step = fromMaybe 1 ms
            xs = [a, a + step .. b]

-- text --

textS :: ServerT TextAPI AppM
textS = (pure . T.reverse) :<|> (pure . T.toUpper) :<|> rep :<|> (pure . T.words)
    :<|> wordCount :<|> pure
  where
    rep s n | n < 0 || n > 50 = bad err400 "repeat: n in 0..50"
            | otherwise = pure (T.replicate n s)
    wordCount t = pure (M.fromListWith (+) [ (w, 1) | w <- T.words (T.toLower t) ])

-- misc --

miscS :: ServerT MiscAPI AppM
miscS = pure "ok" :<|> pure (Version 0 20 "b-servant") :<|> (\v d -> pure [v, d])
    :<|> (\x -> pure ("got " <> x)) :<|> byCode :<|> pure :<|> bad err500 "boom"
  where
    byCode c = case c :: Int of
      200 -> pure NoContent
      302 -> throwError err302 { errHeaders = [("Location", "/health")] }
      402 -> bad err402 "pay first"
      409 -> bad err409 "conflict"
      418 -> bad err418 "teapot"
      422 -> bad err422 "nope"
      503 -> bad err503 "later"
      _ -> bad err400 ("unknown code " ++ show c)

-- notes (NamedRoutes) --

notesS :: NotesRoutes (AsServerT AppM)
notesS = NotesRoutes
  { listNotes = take 20 . map snd . IM.toDescList <$> allNotes
  , getNote = \n -> allNotes >>= maybe (bad err404 ("no note " ++ show n)) pure . IM.lookup n
  , addNote = \t -> do
      env <- ask
      liftIO (atomicModifyIORef' (envNotes env) (\m ->
        let k = IM.size m + 1; nt = Note k t in (IM.insert k nt m, nt)))
  }
  where allNotes = ask >>= liftIO . readIORef . envNotes
