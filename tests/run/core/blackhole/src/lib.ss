;;; The source of tests/run/core/blackhole/lib.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Lib of the blackhole program: an Int-like
;;; box N.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Lib" occ))
(define n-t `(tcon ,(me "N")))

`((vhc-core 2)
  (header "main" "Lib" (flags 1 () ()) () () #t)
  ;; data N = N Int#
  ,(data (me "N") '() (list (con (me "N") 1 n-t `((,int-u int)))))
  ,@ghc-extdecls)
