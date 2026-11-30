;;; The source of tests/run/core/fail/unresolved/lib2.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Lib again, without inc: compiled over the
;;; first version, it leaves Main's import of inc unresolved.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Lib" occ))

`((vhc-core 2)
  (header "main" "Lib" (flags 1 () ()) () () #t)
  ,@(ghc-extids '("I#"))
  ,@ghc-extdecls
  ,(top-bind (me "k") int-t (boxed 1)))
