-- Hello from a forkIO thread, handed over in an MVar (M4/S07).
-- forkOS is named only so the closure gets GHC.Internal.Conc.Bound
-- (forkOS_entry, D309). VHC and ghc without -threaded say False
-- here, so forkIO runs. With forkIO alone the module is not in the
-- closure: forkIO and the MVar ops live elsewhere (Conc.Sync, MVar).
import Control.Concurrent

main :: IO ()
main = do
  m <- newEmptyMVar
  let fork = if rtsSupportsBoundThreads then forkOS else forkIO
  _ <- fork (putMVar m "Hello from a thread!")
  takeMVar m >>= putStrLn
