-- An uncaught error: the message on stderr, exit 1.
module Main where

main :: IO ()
main = do
  putStrLn "before"
  _ <- error "oops" :: IO ()
  putStrLn "after"
