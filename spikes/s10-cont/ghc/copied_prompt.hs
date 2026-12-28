-- Spike S10 part 2, case 4: a prompt frame copied into the region,
-- resumed under mask_, then control0 to the copy: its mask is the
-- resumer's. (Review probe.) It has its own newPromptTag that returns
-- the new State#: ContIO's returns the old one, and at -O1 GHC then
-- CSEs the two newPromptTag# calls into one tag.
{-# LANGUAGE MagicHash, UnboxedTuples #-}

import Control.Exception
import Data.IORef
import GHC.Exts (newPromptTag#)
import GHC.Types (IO(..))
import ContIO hiding (newPromptTag)

newPromptTag :: IO (PromptTag a)
newPromptTag = IO (\s -> case newPromptTag# s of
  (# s', tag #) -> (# s', PromptTag tag #))

main :: IO ()
main = do
  tag1 <- newPromptTag
  tag2 <- newPromptTag
  ref <- newIORef Nothing
  prompt tag1 $ prompt tag2 $
    catch (do control0 tag1 $ \k -> writeIORef ref (Just k)
              control0 tag2 $ \_ -> putStr "ab " >> (print =<< getMaskingState))
          (\e -> print (e :: SomeException))
  Just k <- readIORef ref
  mask_ (k (pure ()) >> (print =<< getMaskingState))
  print =<< getMaskingState
