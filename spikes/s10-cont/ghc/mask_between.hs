-- Spike S10 part 2, case 5: code between the outermost mask frame and
-- the prompt, resumed at another mask. The print after mask_ shows the
-- resumer's mask (rule 3). The print inside shows the capture-time mask
-- (rule 2).

import Control.Exception
import Data.IORef

import ContIO

printMaskingState :: IO ()
printMaskingState = print =<< getMaskingState

main :: IO ()
main = do
  tag <- newPromptTag
  ref <- newIORef Nothing
  prompt tag $ do
    mask_ $ do
      control0 tag $ \k -> writeIORef ref (Just k)
      printMaskingState
    printMaskingState
  Just k <- readIORef ref
  putStrLn "resumer unmasked:"
  k (pure ())
  putStrLn "resumer uninterruptibly masked:"
  uninterruptibleMask_ (k (pure ()))
