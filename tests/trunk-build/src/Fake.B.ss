;;; The source of tests/trunk-build/Fake.B.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Fake.B of the fake package fake-b in the
;;; fake store of tests/unit/trunk-build.ss: answer = I# 7#. The
;;; overlay's Fake.B (tests/overlay/fake-b) has 42.
(import (chezscheme) (tests core-src))

`((vhc-core 2)
  (header "fake-b" "Fake.B" (flags 1 () ()) () () #t)
  ,@(ghc-extids '("I#"))
  ,@ghc-extdecls
  ,(top-bind '(e "fake-b" "Fake.B" "answer") int-t (boxed 7)))
