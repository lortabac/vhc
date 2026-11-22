{-# LANGUAGE DeriveGeneric #-}
-- Generated people (buffer-builder.json): camelCase keys and _id.
module AesonGeneric.People where

import Data.Aeson
import Data.Char (toLower)
import Data.Text (Text)
import Data.Vector (Vector)
import GHC.Generics (Generic)
import AesonGeneric.Options

data Person = Person
  { pId_ :: Text
  , pIndex :: Int
  , pGuid :: Text
  , pIsActive :: Bool
  , pBalance :: Text
  , pPicture :: Text
  , pAge :: Int
  , pEyeColor :: EyeColor
  , pName :: Text
  , pGender :: Gender
  , pCompany :: Text
  , pEmail :: Text
  , pPhone :: Text
  , pAddress :: Text
  , pAbout :: Text
  , pRegistered :: Text -- "2014-08-17T07:29:03 +07:00", not ISO 8601
  , pLatitude :: Double
  , pLongitude :: Double
  , pTags :: Vector Text
  , pFriends :: Vector Friend
  , pGreeting :: Text
  , pFavoriteFruit :: Fruit
  } deriving (Generic, Eq)

instance ToJSON Person where
  toJSON = genericToJSON (camel 1)
  toEncoding = genericToEncoding (camel 1)
instance FromJSON Person where
  parseJSON = genericParseJSON (camel 1)

data Friend = Friend { fId :: Int, fName :: Text }
  deriving (Generic, Eq)

instance ToJSON Friend where
  toJSON = genericToJSON (camel 1)
  toEncoding = genericToEncoding (camel 1)
instance FromJSON Friend where
  parseJSON = genericParseJSON (camel 1)

data EyeColor = Brown | Blue | Green
  deriving (Generic, Eq)

instance ToJSON EyeColor where
  toJSON = genericToJSON (enumWith (map toLower))
  toEncoding = genericToEncoding (enumWith (map toLower))
instance FromJSON EyeColor where
  parseJSON = genericParseJSON (enumWith (map toLower))

data Gender = Male | Female
  deriving (Generic, Eq)

instance ToJSON Gender where
  toJSON = genericToJSON (enumWith (map toLower))
  toEncoding = genericToEncoding (enumWith (map toLower))
instance FromJSON Gender where
  parseJSON = genericParseJSON (enumWith (map toLower))

data Fruit = Apple | Banana | Strawberry
  deriving (Generic, Eq)

instance ToJSON Fruit where
  toJSON = genericToJSON (enumWith (map toLower))
  toEncoding = genericToEncoding (enumWith (map toLower))
instance FromJSON Fruit where
  parseJSON = genericParseJSON (enumWith (map toLower))
