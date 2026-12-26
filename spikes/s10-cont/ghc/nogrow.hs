-- Spike S10 part 2, case 5: a known difference. GHC's mask# at mask 0
-- pops a mask ret frame on top of the stack instead of pushing one
-- (rts/Exception.cmm 166-172), so unmask (block X) in tail position
-- leaves no mask frame in the region. VHC keeps both. (Review probe.)

{-# LANGUAGE MagicHash, UnboxedTuples #-}
import Control.Exception
import Data.IORef
import GHC.IO (IO(..), unsafeUnmask)
import GHC.Exts (maskAsyncExceptions#)
import ContIO

pm :: String -> IO ()
pm s = putStr (s ++ " ") >> (print =<< getMaskingState)

block :: IO a -> IO a
block (IO io) = IO (maskAsyncExceptions# io)

main :: IO ()
main = do
  tag <- newPromptTag
  ref <- newIORef Nothing
  mask_ $ prompt tag $ unsafeUnmask $ block $ do
    control0 tag (\k -> writeIORef ref (Just k))
    pm "x"
  pm "after-abort"
  Just k <- readIORef ref
  putStrLn "resumer unmasked:"
  k (pure ())
  pm "after"
  putStrLn "resumer masked:"
  mask_ (k (pure ()) >> pm "after2")
