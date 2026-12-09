;;; The source of tests/trunk-build/Fake.C.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Fake.C of the fake package fake-b (see
;;; Fake.B.ss): again = Fake.B.answer, so the package has a module
;;; that imports another.
(import (chezscheme) (tests core-src))

(define answer '(e "fake-b" "Fake.B" "answer"))

`((vhc-core 2)
  (header "fake-b" "Fake.C" (flags 1 () ()) ((dep "fake-b" "Fake.B")) () #t)
  ,(vanilla-extid answer int-t)
  ,@ghc-extdecls
  ,(top-bind '(e "fake-b" "Fake.C" "again") int-t (gvar answer)))
