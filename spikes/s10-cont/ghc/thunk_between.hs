-- Spike S10 part 2, case 3: a thunk under evaluation between the
-- prompt and control0: the capture fails (an update frame between).
-- Forcing the thunk again raises the same. -O0 only: GHC's Note
-- [Detecting illegal captures is not guaranteed].

import Control.Exception
import System.IO.Unsafe (unsafePerformIO)

import ContIO

{-# NOINLINE mkThunk #-}
mkThunk :: PromptTag Int -> Int
mkThunk tag = unsafePerformIO (control0 tag (\k -> k (pure 1)))

main :: IO ()
main = do
  tag <- newPromptTag
  r <- prompt tag $ do
    let t = mkThunk tag
    a <- try (evaluate t)
    b <- try (evaluate t)
    print (a :: Either SomeException Int)
    print (b :: Either SomeException Int)
    pure 0
  print r
