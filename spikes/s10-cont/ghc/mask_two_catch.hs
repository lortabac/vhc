-- Spike S10 part 2, case 5: two mask changes in a catch, resumed with
-- pure () and with a throw, under three resumer masks.

import Control.Exception
import Data.IORef

import ContIO

data E = E deriving (Show)
instance Exception E

printMaskingState :: IO ()
printMaskingState = print =<< getMaskingState

main :: IO ()
main = do
  tag <- newPromptTag
  ref <- newIORef Nothing
  prompt tag $ do
    catch (do mask_ $ do
                uninterruptibleMask_ $ do
                  control0 tag $ \k -> writeIORef ref (Just k)
                  printMaskingState
                printMaskingState
              printMaskingState)
          (\E -> putStr "handler: " >> printMaskingState)
    printMaskingState
  Just k <- readIORef ref
  let run = do
        putStrLn "pure:"
        k (pure ())
        putStrLn "throw:"
        k (throwIO E)
  putStrLn "resumer unmasked:"
  run
  putStrLn "resumer interruptibly masked:"
  mask_ run
  putStrLn "resumer uninterruptibly masked:"
  uninterruptibleMask_ run
