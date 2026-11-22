{-# LANGUAGE DeriveGeneric, DeriveAnyClass, DerivingStrategies #-}
-- The 2011 search API (twitter*.json, jp*.json).
module AesonGeneric.Twitter where

import Data.Aeson hiding (Result)
import Data.Char (toLower)
import Data.Int (Int64)
import Data.Text (Text)
import GHC.Generics (Generic)
import AesonGeneric.Options

data Search = Search
  { searchResults :: [Result]
  , searchMaxId :: Integer
  , searchMaxIdStr :: Text
  , searchSinceId :: Integer
  , searchSinceIdStr :: Text
  , searchRefreshUrl :: Text
  , searchNextPage :: Text
  , searchResultsPerPage :: Int
  , searchPage :: Int
  , searchCompletedIn :: Double
  , searchQuery :: Text
  , searchWarning :: Maybe Text
  } deriving (Generic, Eq)

instance ToJSON Search where
  toJSON = genericToJSON (snake 6)
  toEncoding = genericToEncoding (snake 6)
instance FromJSON Search where
  parseJSON = genericParseJSON (snake 6)

data Result = Result
  { resFromUserIdStr :: Text
  , resProfileImageUrl :: Text
  , resCreatedAt :: Text
  , resFromUser :: Text
  , resIdStr :: Text
  , resMetadata :: Metadata
  , resToUserId :: Maybe Int64
  , resText :: Text
  , resId :: Int64
  , resFromUserId :: Int64
  , resToUser :: Maybe Text
  , resGeo :: Maybe Geo
  , resPlace :: Maybe Place
  , resIsoLanguageCode :: Text
  , resToUserIdStr :: Maybe Text
  , resSource :: Text
  } deriving (Generic, Eq)

instance ToJSON Result where
  toJSON = genericToJSON (snake 3)
  toEncoding = genericToEncoding (snake 3)
instance FromJSON Result where
  parseJSON = genericParseJSON (snake 3)

-- class defaults: toEncoding goes through toJSON.
-- default options: unknown keys allowed
data Metadata = Metadata { result_type :: ResultType }
  deriving stock (Generic, Eq)
  deriving anyclass (ToJSON, FromJSON)

data ResultType = Recent | Popular
  deriving (Generic, Eq)

instance ToJSON ResultType where
  toJSON = genericToJSON (enumWith (map toLower))
  toEncoding = genericToEncoding (enumWith (map toLower))
instance FromJSON ResultType where
  parseJSON = genericParseJSON (enumWith (map toLower))

-- {"type_":"Point","coordinates":[..]}
data Geo = GeoPoint { geoCoordinates :: [Double] }
  deriving (Generic, Eq)

geoOpts :: Options
geoOpts = defaultOptions
  { tagSingleConstructors = True
  , sumEncoding = TaggedObject "type_" "contents"
  , constructorTagModifier = drop 3
  , fieldLabelModifier = const "coordinates"
  , rejectUnknownFields = True }

instance ToJSON Geo where
  toJSON = genericToJSON geoOpts
  toEncoding = genericToEncoding geoOpts
instance FromJSON Geo where
  parseJSON = genericParseJSON geoOpts

data Place = Place
  { placeId :: Text
  , placeType_ :: Text
  , placeFullName :: Text
  } deriving (Generic, Eq)

instance ToJSON Place where
  toJSON = genericToJSON (snake 5)
  toEncoding = genericToEncoding (snake 5)
instance FromJSON Place where
  parseJSON = genericParseJSON (snake 5)
