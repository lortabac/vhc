-- Spike S10 part 2, case 5: control0 inside a handler entered at mask 0.
-- GHC pushes an unmask frame under the handler (rts/Exception.cmm
-- 596-604): it is in the region, so rules 2 and 3 apply. (Review probe.)

import Control.Exception
import Data.IORef
import ContIO

data E = E deriving (Show)
instance Exception E

pm :: String -> IO ()
pm s = putStr (s ++ " ") >> (print =<< getMaskingState)

main :: IO ()
main = do
  tag <- newPromptTag
  ref <- newIORef Nothing
  prompt tag $ do
    catch (throwIO E)
          (\E -> do pm "h-before"
                    control0 tag $ \k -> writeIORef ref (Just k)
                    pm "h-after")
    pm "after-catch"
  pm "after-abort"
  Just k <- readIORef ref
  putStrLn "resumer unmasked:"
  k (pure ())
  putStrLn "resumer masked:"
  mask_ (k (pure ()) >> pm "resumer-after")
