{-# LANGUAGE DeriveGeneric #-}
-- A servlet config (example.json): kebab-case keys.
module AesonGeneric.WebApp where

import Data.Aeson
import Data.Int (Int64)
import Data.Map.Strict (Map)
import Data.Text (Text)
import GHC.Generics (Generic)
import AesonGeneric.Options

data Example = Example { webApp :: WebApp }
  deriving (Generic, Eq)

instance ToJSON Example where
  toJSON = genericToJSON kebab
  toEncoding = genericToEncoding kebab
instance FromJSON Example where
  parseJSON = genericParseJSON kebab

data WebApp = WebApp
  { servlet :: [Servlet]
  , servletMapping :: Map Text Text
  , taglib :: Taglib
  } deriving (Generic, Eq)

instance ToJSON WebApp where
  toJSON = genericToJSON kebab
  toEncoding = genericToEncoding kebab
instance FromJSON WebApp where
  parseJSON = genericParseJSON kebab

data Servlet = Servlet
  { servletName :: Text
  , servletClass :: Text
  , initParam :: Maybe (Map Text Param)
  } deriving (Generic, Eq)

instance ToJSON Servlet where
  toJSON = genericToJSON kebab
  toEncoding = genericToEncoding kebab
instance FromJSON Servlet where
  parseJSON = genericParseJSON kebab

data Taglib = Taglib
  { taglibUri :: Text
  , taglibLocation :: Text
  } deriving (Generic, Eq)

instance ToJSON Taglib where
  toJSON = genericToJSON kebab
  toEncoding = genericToEncoding kebab
instance FromJSON Taglib where
  parseJSON = genericParseJSON kebab

-- a bare value: tried in order, int first
data Param = PInt Int64 | PBool Bool | PText Text
  deriving (Generic, Eq)

paramOpts :: Options
paramOpts = defaultOptions { sumEncoding = UntaggedValue }

instance ToJSON Param where
  toJSON = genericToJSON paramOpts
  toEncoding = genericToEncoding paramOpts
instance FromJSON Param where
  parseJSON = genericParseJSON paramOpts
