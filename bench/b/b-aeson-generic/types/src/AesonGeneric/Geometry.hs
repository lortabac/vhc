{-# LANGUAGE DeriveGeneric, DerivingStrategies, DerivingVia #-}
-- GeoJSON geometry (geometry.json).
module AesonGeneric.Geometry where

import Data.Aeson
import GHC.Generics (Generic, Generically (..))

-- {"type":"Polygon","coordinates":[..]}
data Geometry
  = Point { pointCoordinates :: [Double] }
  | LineString { lineCoordinates :: [[Double]] }
  | Polygon { polygonCoordinates :: [[[Double]]] }
  | MultiPolygon { multiCoordinates :: [[[[Double]]]] }
  deriving (Generic, Eq)

geomOpts :: Options
geomOpts = defaultOptions
  { sumEncoding = TaggedObject "type" "contents"
  , fieldLabelModifier = const "coordinates"
  , rejectUnknownFields = True }

instance ToJSON Geometry where
  toJSON = genericToJSON geomOpts
  toEncoding = genericToEncoding geomOpts
instance FromJSON Geometry where
  parseJSON = genericParseJSON geomOpts

-- aeson's Generically instances.
-- default options: unknown keys allowed
data GeometryDoc = GeometryDoc { geometry :: Geometry }
  deriving stock (Generic, Eq)
  deriving (ToJSON, FromJSON) via Generically GeometryDoc
