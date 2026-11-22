-- The example API, as a type. It uses most of servant's combinators:
-- the plain :<|> tree, NamedRoutes, UVerb, BasicAuth, response
-- Headers, JSON and PlainText, Capture(All), the QueryParam family,
-- QueryFlag, Header(') and ReqBody.
module Api
  ( API, ItemsAPI, UsersAPI, MathAPI, TextAPI, MiscAPI
  , NotesRoutes (..), api
  ) where

import Api.Types
import Data.Aeson (Value)
import Data.Map.Strict (Map)
import Data.Proxy (Proxy (..))
import Data.Text (Text)
import GHC.Generics (Generic)
import Servant.API

type API = "items" :> ItemsAPI
      :<|> "users" :> UsersAPI
      :<|> "math" :> MathAPI
      :<|> "text" :> TextAPI
      :<|> MiscAPI
      :<|> "v2" :> "notes" :> NamedRoutes NotesRoutes

type Req = '[Required, Strict]

type ItemsAPI =
       QueryParam "sort" SortBy :> QueryParam "offset" Int :> QueryParam "limit" Int
         :> Get '[JSON] [Item]
  :<|> "count" :> Get '[JSON] Int
  :<|> "stats" :> Get '[JSON] Stats
  :<|> "search" :> QueryParam' Req "q" Text :> QueryParams "tag" Text :> Get '[JSON] [Item]
  :<|> ReqBody '[JSON] NewItem :> PostCreated '[JSON] (Headers '[Header "Location" Text] Item)
  :<|> Capture "id" Int :> Get '[JSON] Item
  :<|> Capture "id" Int :> ReqBody '[JSON] NewItem :> Put '[JSON] Item
  :<|> Capture "id" Int :> DeleteNoContent
  :<|> Capture "id" Int :> "tags" :> Get '[JSON] [Text]
  :<|> Capture "id" Int :> "tags" :> ReqBody '[JSON] [Text] :> Post '[JSON] Item
  :<|> Capture "id" Int :> "price" :> Get '[PlainText, JSON] Text
  :<|> Capture "id" Int :> "price" :> ReqBody '[JSON] Int :> Patch '[JSON] Item
  :<|> Capture "id" Int :> "lookup"
         :> UVerb 'GET '[JSON] '[WithStatus 200 Item, WithStatus 404 Text]

type UsersAPI =
       QueryParam "role" Role :> Get '[JSON] [User]
  :<|> Capture "uid" Int :> Get '[JSON] User
  :<|> Capture "uid" Int :> "name" :> Get '[PlainText] Text
  :<|> Capture "uid" Int :> "friends" :> QueryParam "limit" Int :> Get '[JSON] [Int]
  :<|> "me" :> Header "X-User" Int :> Get '[JSON] User
  :<|> "login" :> BasicAuth "bench" User :> Get '[JSON] User
  :<|> "secret" :> BasicAuth "bench" User :> Capture "n" Int :> Get '[JSON] Text

type MathAPI =
       "add" :> Capture "a" Int :> Capture "b" Int :> Get '[JSON] Int
  :<|> "mul" :> Capture "a" Int :> Capture "b" Int :> Get '[JSON] Int
  :<|> "gcd" :> Capture "a" Int :> Capture "b" Int :> Get '[JSON] Int
  :<|> "fib" :> Capture "n" Int :> Get '[JSON] Integer
  :<|> "collatz" :> Capture "n" Int :> Get '[JSON] Int
  :<|> "primes" :> QueryParam' Req "upto" Int :> Get '[JSON] [Int]
  :<|> "range" :> QueryParam' Req "from" Int :> QueryParam' Req "to" Int
         :> QueryParam "step" Int :> Get '[JSON] [Int]
  :<|> "sum" :> ReqBody '[JSON] [Int] :> Post '[JSON] Int

type TextAPI =
       "reverse" :> Capture "s" Text :> Get '[PlainText] Text
  :<|> "upper" :> QueryParam' Req "s" Text :> Get '[PlainText, JSON] Text
  :<|> "repeat" :> Capture "s" Text :> Capture "n" Int :> Get '[PlainText] Text
  :<|> "words" :> ReqBody '[PlainText] Text :> Post '[JSON] [Text]
  :<|> "count" :> ReqBody '[JSON] Text :> Post '[JSON] (Map Text Int)
  :<|> "echo" :> CaptureAll "segs" Text :> Get '[JSON] [Text]

type MiscAPI =
       "health" :> Get '[PlainText] Text
  :<|> "version" :> Get '[JSON] Version
  :<|> "flags" :> QueryFlag "verbose" :> QueryFlag "dry" :> Get '[JSON] [Bool]
  :<|> "headers" :> Header' Req "X-Req" Text :> Get '[JSON] Text
  :<|> "status" :> Capture "code" Int :> Get '[JSON] NoContent
  :<|> "echo" :> ReqBody '[JSON] Value :> Post '[JSON] Value
  :<|> "fail" :> Get '[JSON] Int

data NotesRoutes mode = NotesRoutes
  { listNotes :: mode :- Get '[JSON] [Note]
  , getNote :: mode :- Capture "nid" Int :> Get '[JSON] Note
  , addNote :: mode :- ReqBody '[JSON] Text :> Post '[JSON] Note
  } deriving Generic

api :: Proxy API
api = Proxy
