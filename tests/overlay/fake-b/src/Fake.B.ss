;;; The source of tests/overlay/fake-b/Fake.B.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. The overlay of module Fake.B of the fake package
;;; fake-b: answer = I# 42#. The store's Fake.B (S06.T01's fake store)
;;; must give another value, so a test sees which one was used.
(import (chezscheme) (tests core-src))

`((vhc-core 2)
  (header "fake-b" "Fake.B" (flags 1 () ()) () () #t)
  ,@(ghc-extids '("I#"))
  ,@ghc-extdecls
  ,(top-bind '(e "fake-b" "Fake.B" "answer") int-t (boxed 42)))
