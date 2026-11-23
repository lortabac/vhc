-- Shared aeson options. Records: Nothing fields left out, unknown keys
-- rejected, so every input key must be in the type.
module AesonGeneric.Options (strict, snake, camel, kebab, enumWith) where

import Data.Aeson
import Data.Char (toLower)

strict :: Options
strict = defaultOptions { omitNothingFields = True, rejectUnknownFields = True }

-- drop an n-char prefix, then snake_case
snake :: Int -> Options
snake n = strict { fieldLabelModifier = camelTo2 '_' . drop n }

-- drop an n-char prefix, then lower the first char; Id_ is _id
camel :: Int -> Options
camel n = strict { fieldLabelModifier = f . drop n }
  where f "Id_" = "_id"
        f (c : cs) = toLower c : cs
        f [] = []

kebab :: Options
kebab = strict { fieldLabelModifier = camelTo2 '-' }

-- enums: constructor name to string
enumWith :: (String -> String) -> Options
enumWith g = defaultOptions { constructorTagModifier = g }
