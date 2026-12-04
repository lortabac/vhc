;;; The source of tests/codegen/static.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; Static forms: two makeStatic calls and a top that takes the value
;;; out of the first, as deRefStaticPtr does. tests/unit/codegen.ss
;;; floats it, compiles it, checks the table inserts and loads it.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Static" occ))
(define (sp-name occ) `(e "ghc-internal" "GHC.Internal.StaticPtr" ,occ))
(define make-static `(e "ghc-internal" "GHC.Internal.StaticPtr.Internal" "makeStatic"))
(define (sp-t a) `(tcon ,(sp-name "StaticPtr") ,a))
(define info-t `(tcon ,(sp-name "StaticPtrInfo")))
(define word64-u (prim-t "Word64#"))
(define loc-t (tup2-t int-t int-t))

;; The decls makeStatic's TYPE names, as the plugin's externals give
;; them (GHC.Internal.StaticPtr), and the prims they need.
(define static-decls
  (list
   `(prim ,(prim-name "Addr#") () ,(prim-t "TYPE" addr-rr))
   `(prim ,(prim-name "Word64#") () ,(prim-t "TYPE" `(tprom ,(types-name "Word64Rep"))))
   (data (sp-name "StaticPtr") (list (tcb "a" 0))
         (list (con (sp-name "StaticPtr") 1 (sp-t (tv "a" 0))
                    `((,word64-u word64) (,word64-u word64) (,info-t lifted)
                      (,(tv "a" 0) lifted)))))
   (data (sp-name "StaticPtrInfo") '()
         (list (con (sp-name "StaticPtrInfo") 1 info-t
                    `((,(list-t char-t) lifted) (,(list-t char-t) lifted)
                      (,loc-t lifted)))))))

;; makeStatic :: forall a. (Int, Int) -> a -> StaticPtr a
(define make-static-extid
  (vanilla-extid make-static
                 (forall "a" 0 type-lifted (arrs loc-t (tv "a" 0) (sp-t (tv "a" 0))))))

;; makeStatic @ty (line, col) e
(define (static ty line col e)
  (app (gvar make-static) (tyarg ty) (tup2 int-t int-t (boxed line) (boxed col)) e))

`((vhc-core 2)
  (header "main" "Static" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Base"))
          ((export nsvar ,(me "deRef")) (export nsvar ,(me "idPtr"))) #t)
  ,@(sorted-extids (cons make-static-extid (ghc-extids '("I#" "(,)"))))
  ,@(sorted-extdecls (append ghc-extdecls (as-extdecls static-decls)))
  ;; val = I# 42#
  ,(top-bind (me "val") int-t (boxed 42))
  ;; ptr = makeStatic @Int (1, 2) val (K 0)
  ,(top-bind (me "ptr") (sp-t int-t) (static int-t 1 2 (gvar (me "val"))))
  ;; idPtr = makeStatic @(Int -> Int) (3, 4) (\x -> x) (K 1)
  ,(top-bind (me "idPtr") (sp-t (arr int-t int-t))
             (static (arr int-t int-t) 3 4
                     (lam (list (id "x" 0 int-t 'lifted)) (loc "x" 0))))
  ;; deRef = case ptr of StaticPtr _ _ _ v -> v
  ,(top-bind (me "deRef") int-t
             (case-of (gvar (me "ptr")) (id "p" 0 (sp-t int-t) 'lifted) int-t
               (list (alt-con (sp-name "StaticPtr")
                              (list (id "k1" 1 word64-u 'word64)
                                    (id "k2" 2 word64-u 'word64)
                                    (id "i" 3 info-t 'lifted)
                                    (id "v" 4 int-t 'lifted))
                              (loc "v" 4))))))
