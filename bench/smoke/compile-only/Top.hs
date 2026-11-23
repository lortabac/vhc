{-# LANGUAGE CPP #-}
-- A test of a compile-only program for the runner (P/S04.T01): a non-Main
-- root that imports a second module. CO_OPTS comes from hc-opts.
module Top (top) where

import Helper (helper)

#ifndef CO_OPTS
#error "hc-opts did not reach GHC"
#endif

top :: Int -> Int
top = helper . (+ 1)
