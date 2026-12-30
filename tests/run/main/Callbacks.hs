-- Callbacks from C into Haskell: wrapper and dynamic imports (the
-- shapes of GHC's ffi011, ffi013, T1679, T4038 and ffi021, written
-- again), and freeHaskellFunPtr.
module Main where

import Data.IORef
import Foreign.C.String (CString, withCStringLen)
import Foreign.C.Types (CInt (..), CSize (..))
import Foreign.Marshal.Alloc (free)
import Foreign.Marshal.Array (peekArray, withArray)
import Foreign.Ptr (FunPtr, Ptr, freeHaskellFunPtr)
import Foreign.Storable (peek, sizeOf)
import System.IO (hFlush, stdout)
import System.Mem (performGC)

-- A Bool result (ffi011).
foreign import ccall "wrapper"
  mkPred :: (Int -> IO Bool) -> IO (FunPtr (Int -> IO Bool))

foreign import ccall "dynamic"
  callPred :: FunPtr (Int -> IO Bool) -> Int -> IO Bool

-- libc's qsort calls the comparator back (ffi013). A safe call.
foreign import ccall "stdlib.h qsort"
  c_qsort :: Ptr Int -> CSize -> CSize -> FunPtr Cmp -> IO ()

type Cmp = Ptr Int -> Ptr Int -> IO CInt

foreign import ccall "wrapper" mkCmp :: Cmp -> IO (FunPtr Cmp)

-- An IO () callback (T1679).
foreign import ccall "wrapper" mkAction :: IO () -> IO (FunPtr (IO ()))

foreign import ccall "dynamic" callAction :: FunPtr (IO ()) -> IO ()

-- Nested levels (T4038).
type Step = Int -> IO Int

foreign import ccall "wrapper" mkStep :: Step -> IO (FunPtr Step)

foreign import ccall "dynamic" callStep :: FunPtr Step -> Step

-- C functions by address, called through dynamic imports (ffi021).
type Malloc = CSize -> IO (Ptr ())

type Write = CInt -> CString -> CSize -> IO CSize

foreign import ccall unsafe "&malloc" p_malloc :: FunPtr Malloc

foreign import ccall unsafe "dynamic" callMalloc :: FunPtr Malloc -> Malloc

foreign import ccall unsafe "&write" p_write :: FunPtr Write

foreign import ccall unsafe "dynamic" callWrite :: FunPtr Write -> Write

-- Compares two Ints, and counts the calls.
compareInts :: IORef Int -> Cmp
compareInts calls a b = do
  modifyIORef' calls (+ 1)
  x <- peek a
  y <- peek b
  return (fromIntegral (signum (x - y)))

-- Makes a wrapper of itself, calls it through C with n - 1, frees it.
-- So n levels of C frames are on the stack at the deepest call.
nested :: Int -> IO Int
nested 0 = return 42
nested n = do
  fp <- mkStep nested
  r <- callStep fp (n - 1)
  freeHaskellFunPtr fp
  return (r + 1)

main :: IO ()
main = do
  -- ffi011
  is42 <- mkPred (\x -> return (x == 42))
  callPred is42 3 >>= print
  callPred is42 42 >>= print
  freeHaskellFunPtr is42

  -- ffi013
  calls <- newIORef 0
  cmp <- mkCmp (compareInts calls)
  let xs = [12, 56, 90, 34, 78, -5, 0, 56] :: [Int]
      n = length xs
  ys <- withArray xs $ \buf -> do
    c_qsort buf (fromIntegral n) (fromIntegral (sizeOf (0 :: Int))) cmp
    peekArray n buf
  print ys
  k <- readIORef calls
  putStrLn ("comparator called: " ++ show (k > 0))
  freeHaskellFunPtr cmp

  -- T1679: a GC inside the callback.
  act <- mkAction (performGC >> print (sum [1 .. 100000 :: Int]))
  callAction act
  callAction act
  freeHaskellFunPtr act
  putStrLn "ok"

  -- T4038, with n = 300.
  nested 300 >>= print

  -- ffi021. stdout is flushed first: write goes around its buffer.
  p <- callMalloc p_malloc 32
  free p
  hFlush stdout
  _ <- withCStringLen "hello\n" $ \(s, len) ->
    callWrite p_write 1 s (fromIntegral len)
  putStrLn "done"
