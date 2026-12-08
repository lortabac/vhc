-- Placeholder: the overlay of fake-b's Fake.B. The real flow exports
-- this file with the plugin; the fake store has no GHC, so
-- Fake.B.vcore (hand-written, from src/Fake.B.ss) stands in for the
-- export. Not compiled by anything.
module Fake.B (answer) where

answer :: Int
answer = 42
