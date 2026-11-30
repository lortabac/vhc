;;; The source of tests/run/core/fail/unresolved/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main: two = inc k, over Lib's first
;;; version.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
(define (lib occ) (main-name "Lib" occ))

`((vhc-core 2)
  (header "main" "Main" (flags 1 () ()) ((dep "main" "Lib")) () #t)
  ,(vanilla-extid (lib "inc") (arr int-t int-t))
  ,(vanilla-extid (lib "k") int-t)
  ,@ghc-extdecls
  ,(top-bind (me "two") int-t (app (gvar (lib "inc")) (gvar (lib "k")))))
