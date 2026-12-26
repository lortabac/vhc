-- Spike S10 part 2, case 5: a mask primop at the mask it sets (restore
-- = block under mask_). GHC pushes a mask frame anyway
-- (rts/Exception.cmm 161-215), so rules 2 and 3 apply. (Review probe.)

import Control.Exception
import Data.IORef
import ContIO

pm :: String -> IO ()
pm s = putStr (s ++ " ") >> (print =<< getMaskingState)

main :: IO ()
main = do
  tag <- newPromptTag
  ref <- newIORef Nothing
  mask_ $ prompt tag $ mask $ \restore -> do
    restore (control0 tag (\k -> writeIORef ref (Just k)) >> pm "in-restore")
    pm "in-mask"
  pm "after-abort"
  Just k <- readIORef ref
  putStrLn "resumer unmasked:"
  k (pure ())
  pm "after"
