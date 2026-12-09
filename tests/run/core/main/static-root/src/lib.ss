;;; The source of tests/run/core/main/static-root/lib.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Lib: one static form, and nothing refers to
;;; it. Only the static scan of vhc-run --main and vhc-link loads it
;;; (D248).
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Lib" occ))

;; makeStatic :: forall a. (Int, Int) -> a -> StaticPtr a
(define make-static `(e "ghc-internal" "GHC.Internal.StaticPtr.Internal" "makeStatic"))
(define make-static-extid
  (vanilla-extid make-static
                 (forall "a" 0 type-lifted (arrs loc-t (tv "a" 0) (sp-t (tv "a" 0))))))

;; makeStatic @ty (line, col) e
(define (static ty line col e)
  (app (gvar make-static) (tyarg ty) (tup2 int-t int-t (boxed line) (boxed col)) e))

`((vhc-core 2)
  (header "main" "Lib" (flags 1 () ()) () () #t)
  ,@(sorted-extids (append (ghc-extids '("I#" "(,)")) (list make-static-extid)))
  ,@static-extdecls
  ;; val = I# 42#
  ,(top-bind (me "val") int-t (boxed 42))
  ;; ptr = makeStatic @Int (1, 2) val (K 0)
  ,(top-bind (me "ptr") (sp-t int-t) (static int-t 1 2 (gvar (me "val")))))
