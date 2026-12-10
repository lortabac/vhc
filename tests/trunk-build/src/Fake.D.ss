;;; The source of tests/trunk-build/Fake.D.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Fake.D of the fake package fake-d, which
;;; needs fake-b: d = Fake.B.answer. So a change in fake-b shows up
;;; here.
(import (chezscheme) (tests core-src))

(define answer '(e "fake-b" "Fake.B" "answer"))

`((vhc-core 2)
  (header "fake-d" "Fake.D" (flags 1 () ()) ((dep "fake-b" "Fake.B")) () #t)
  ,(vanilla-extid answer int-t)
  ,@ghc-extdecls
  ,(top-bind '(e "fake-d" "Fake.D" "d") int-t (gvar answer)))
