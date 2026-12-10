-- An uncaught IOException (userError): the message on stderr, exit 1.
module Main where

main :: IO ()
main = do
  putStrLn "before"
  ioError (userError "x")
  putStrLn "after"
