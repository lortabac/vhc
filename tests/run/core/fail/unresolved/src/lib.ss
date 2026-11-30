;;; The source of tests/run/core/fail/unresolved/lib.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Lib, first version: k and inc.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Lib" occ))

`((vhc-core 2)
  (header "main" "Lib" (flags 1 () ()) () () #t)
  ,@(ghc-extids '("+#" "I#"))
  ,@ghc-extdecls
  ,(top-bind (me "k") int-t (boxed 1))
  ;; inc = \n -> case n of { I# x -> I# (x +# 1#) }
  ,(top-bind (me "inc") (arr int-t int-t)
     (lam (list (id "n" 0 int-t 'lifted))
       (case-of (loc "n" 0) (id "n1" 1 int-t 'lifted) int-t
         (list (alt-con (types-name "I#") (list (id "x" 2 int-u 'int))
                 (app (gvar (types-name "I#"))
                      (app (gvar (prim-name "+#")) (loc "x" 2) (int 1)))))))))
