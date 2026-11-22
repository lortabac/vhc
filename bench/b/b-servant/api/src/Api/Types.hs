-- The records the example API sends and takes. JSON through Generic,
-- with the field prefix dropped. Ints only, no Double.
module Api.Types
  ( Item (..), NewItem (..), User (..), Role (..), SortBy (..)
  , Stats (..), Version (..), Note (..)
  ) where

import Data.Aeson
import Data.Char (toLower)
import Data.Text (Text)
import GHC.Generics (Generic)
import Web.HttpApiData (FromHttpApiData (..))

-- drop n chars of prefix, then lower the first one
opts :: Int -> Options
opts n = defaultOptions { fieldLabelModifier = low . drop n
                        , constructorTagModifier = map toLower }
  where low (c : cs) = toLower c : cs
        low [] = []

data Item = Item
  { itemId :: Int, itemName :: Text, itemTags :: [Text]
  , itemPrice :: Int, itemQty :: Int } deriving (Show, Generic)

instance ToJSON Item where
  toJSON = genericToJSON (opts 4)
  toEncoding = genericToEncoding (opts 4)

data NewItem = NewItem
  { newName :: Text, newTags :: [Text], newPrice :: Int, newQty :: Int }
  deriving (Show, Generic)

instance FromJSON NewItem where
  parseJSON = genericParseJSON (opts 3)

data Role = Admin | Staff | Guest deriving (Show, Eq, Generic)

instance ToJSON Role where
  toJSON = genericToJSON (opts 0)
  toEncoding = genericToEncoding (opts 0)

instance FromHttpApiData Role where
  parseUrlPiece t = case t of
    "admin" -> Right Admin
    "staff" -> Right Staff
    "guest" -> Right Guest
    _ -> Left "bad role"

data User = User
  { userId :: Int, userName :: Text, userEmail :: Text, userRoles :: [Role] }
  deriving (Show, Generic)

instance ToJSON User where
  toJSON = genericToJSON (opts 4)
  toEncoding = genericToEncoding (opts 4)

data SortBy = ByName | ByPrice | ById deriving (Show, Eq)

instance FromHttpApiData SortBy where
  parseUrlPiece t = case t of
    "name" -> Right ByName
    "price" -> Right ByPrice
    "id" -> Right ById
    _ -> Left "bad sort"

data Stats = Stats { statsCount :: Int, statsTotal :: Int, statsMax :: Int }
  deriving (Show, Generic)

instance ToJSON Stats where
  toJSON = genericToJSON (opts 5)
  toEncoding = genericToEncoding (opts 5)

data Version = Version { verMajor :: Int, verMinor :: Int, verName :: Text }
  deriving (Show, Generic)

instance ToJSON Version where
  toJSON = genericToJSON (opts 3)
  toEncoding = genericToEncoding (opts 3)

data Note = Note { noteId :: Int, noteText :: Text } deriving (Show, Generic)

instance ToJSON Note where
  toJSON = genericToJSON (opts 4)
  toEncoding = genericToEncoding (opts 4)
