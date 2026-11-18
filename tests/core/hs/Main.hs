-- A Main module. GHC adds the root binder :Main.main, an e name in
-- module :Main (spec 6.1, Names).
module Main (main) where

main :: IO ()
main = putStrLn "hi"
