{-# LANGUAGE MagicHash #-}
-- Spike S10 part 2, case 3: control0 and STM. Block 1: the prompt and
-- the capture in one transaction (allowed). Block 2: a catchSTM level
-- between them (fails, catchSTM catches). Block 3: atomically between
-- them (fails).

import Control.Exception
import GHC.Conc.Sync (STM(..), atomically, catchSTM, unsafeIOToSTM)
import GHC.Types (IO(..))

import ContIO

unsafeSTMToIO :: STM a -> IO a
unsafeSTMToIO (STM m) = IO m

main :: IO ()
main = do
  tag1 <- newPromptTag
  v <- atomically $ unsafeIOToSTM $ prompt tag1 $
    (+ 1) <$> control0 tag1 (\k -> k (pure (10 :: Int)))
  print v
  tag2 <- newPromptTag
  r <- atomically $ unsafeIOToSTM $ prompt tag2 $ unsafeSTMToIO $
    catchSTM (unsafeIOToSTM (control0 tag2 (\k -> k (pure "no"))))
             (\e -> pure ("caught: " ++ show (e :: SomeException)))
  putStrLn r
  tag3 <- newPromptTag
  t <- prompt tag3 $
    try (atomically (unsafeIOToSTM (control0 tag3 (\k -> k (pure ())))))
  print (t :: Either SomeException ())
