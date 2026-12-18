-- STM: producer/consumer with retry, orElse (a retried branch is
-- rolled back), catchSTM, killThread of a thread blocked in retry,
-- threadStatus BlockedOnSTM, a wait on the TVars of an aborted branch.
module Main where

import Control.Concurrent
import Control.Exception
import GHC.Conc

-- Yields until the thread has the status.
waitStatus :: ThreadId -> ThreadStatus -> IO ()
waitStatus t st = do
  s <- threadStatus t
  if s == st then return () else yield >> waitStatus t st

-- A queue of at most 2 items: the producer retries when it is full,
-- the consumer when it is empty.
put :: TVar [Int] -> Int -> STM ()
put q x = do
  xs <- readTVar q
  if length xs >= 2 then retry else writeTVar q (xs ++ [x])

get :: TVar [Int] -> STM Int
get q = do
  xs <- readTVar q
  case xs of
    [] -> retry
    (y : ys) -> writeTVar q ys >> return y

consume :: TVar [Int] -> Int -> Int -> IO Int
consume q n acc
  | n == 0 = return acc
  | otherwise = do
      x <- atomically (get q)
      consume q (n - 1) (acc * 3 + x)

main :: IO ()
main = do
  -- producer/consumer
  q <- newTVarIO []
  done <- newEmptyMVar
  _ <- forkIO (mapM_ (atomically . put q) [1 .. 20] >> putMVar done ())
  total <- consume q 20 0
  takeMVar done
  print total

  -- orElse: the left branch writes, then retries: the write is gone
  a <- newTVarIO (0 :: Int)
  r1 <- atomically ((writeTVar a 5 >> retry) `orElse` readTVar a)
  print r1
  r2 <- atomically ((readTVar a >>= \x -> if x == 0 then retry else return x)
                    `orElse` return (-1))
  print r2
  writeA <- atomically (writeTVar a 7 >> readTVar a)
  r3 <- atomically ((readTVar a >>= \x -> if x == 0 then retry else return x)
                    `orElse` return (-1))
  print (writeA, r3)

  -- catchSTM: the handler undoes the writes of the failed action
  b <- newTVarIO (1 :: Int)
  r4 <- atomically
          ((writeTVar b 2 >> throwSTM (ErrorCall "boom") >> return (0, ""))
             `catchSTM` \(ErrorCall m) -> readTVar b >>= \x -> return (x, m))
  print r4

  -- a thread blocked in retry: status, then wake it
  c <- newTVarIO (0 :: Int)
  res <- newEmptyMVar
  t1 <- forkIO $ do
    x <- atomically (readTVar c >>= \v -> if v == 0 then retry else return v)
    putMVar res x
  waitStatus t1 (ThreadBlocked BlockedOnSTM)
  s1 <- threadStatus t1
  print s1
  atomically (writeTVar c 42)
  takeMVar res >>= print
  waitStatus t1 ThreadFinished
  threadStatus t1 >>= print

  -- killThread of a thread blocked in retry
  d <- newTVarIO (0 :: Int)
  out <- newEmptyMVar
  t2 <- forkIO $
    (atomically (readTVar d >>= \v -> if v == 0 then retry else return ())
       >> putMVar out "woken")
      `catch` \e -> putMVar out ("caught " ++ show (e :: AsyncException))
  waitStatus t2 (ThreadBlocked BlockedOnSTM)
  threadStatus t2 >>= print
  killThread t2
  takeMVar out >>= putStrLn
  waitStatus t2 ThreadFinished
  threadStatus t2 >>= print
  -- the TVar still works
  atomically (writeTVar d 1)
  readTVarIO d >>= print

  -- both branches of an orElse retry: the thread waits on both TVars
  -- (the left one is read only in an aborted branch); a commit to it
  -- wakes the thread
  e <- newTVarIO (0 :: Int)
  f <- newTVarIO (0 :: Int)
  got <- newEmptyMVar
  let pick v name = readTVar v >>= \x -> if x == 0 then retry else return name
  t3 <- forkIO (atomically (pick e "left" `orElse` pick f "right") >>= putMVar got)
  waitStatus t3 (ThreadBlocked BlockedOnSTM)
  atomically (writeTVar e 1)
  takeMVar got >>= putStrLn
