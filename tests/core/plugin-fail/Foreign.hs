-- A foreign import: its worker calls an FCallId, a plugin error for
-- now. tests/unit/plugin.ss checks the message.
module Foreign (c_sin) where

foreign import ccall unsafe "sin" c_sin :: Double -> Double
