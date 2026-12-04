;;; The source of tests/lower/static-forms.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore.
;;;
;;; Static forms (makeStatic calls) for float-statics: under a lambda,
;;; several in one module and in one entry, e an own CAF, a CAF-shaped
;;; app and a function, a site under a type lambda, a nested one. The
;;; internal errors are built in tests/unit/statics.ss: the tests read
;;; every fixture with its forms floated.
;;;
;;; Serials go up in text order in each top: fresh! gives them, and
;;; the builders call it in that order (let*).
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "StaticForms" occ))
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

(define counter 0)
(define (fresh!) (let ([k counter]) (set! counter (+ k 1)) k))
(define (top! occ ty build) (set! counter 0) (top-bind (me occ) ty (build)))

;; (I# line, I# col)
(define (src-loc line col) (tup2 int-t int-t (boxed line) (boxed col)))

;; makeStatic @ty (line, col) e
(define (static ty line col e)
  (app (gvar make-static) (tyarg ty) (src-loc line col) e))

(define int-int (arr int-t int-t))

`((vhc-core 2)
  (header "main" "StaticForms" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Base"))
          ((export nsvar ,(me "f")) (export nsvar ,(me "p1"))) #t)
  ,@(sorted-extids (cons make-static-extid (ghc-extids '("+#" "I#" "(,)"))))
  ,@(sorted-extdecls (append ghc-extdecls (as-extdecls static-decls)))
  ;; val = I# 42#: an own CAF
  ,(top! "val" int-t (lambda () (boxed 42)))
  ;; p1 = makeStatic @Int (1, 2) val: e an own CAF top (K 0)
  ,(top! "p1" (sp-t int-t) (lambda () (static int-t 1 2 (gvar (me "val")))))
  ;; f = \x -> makeStatic @(Int -> Int) (3, 4) (\y -> y): under a
  ;; lambda, e a function (K 1)
  ,(top! "f" (arr int-t (sp-t int-int))
     (lambda ()
       (let* ([x (fresh!)] [y (fresh!)])
         (lam (list (id "x" x int-t 'lifted))
              (static int-int 3 4 (lam (list (id "y" y int-t 'lifted)) (loc "y" y)))))))
  ;; p2 = makeStatic @Int (5, 6) (I# (1# +# 2#)): e CAF-shaped (K 2)
  ,(top! "p2" (sp-t int-t)
     (lambda ()
       (static int-t 5 6 (app (gvar (types-name "I#"))
                              (app (gvar (prim-name "+#")) (int 1) (int 2))))))
  ;; poly = \@a (x :: a) -> makeStatic @([a] -> [a]) (7, 8) (\ys -> ys):
  ;; under a type lambda, e names a (K 3)
  ,(top! "poly"
     (forall "a" 0 type-lifted
       (arr (tv "a" 0) (sp-t (arr (list-t (tv "a" 0)) (list-t (tv "a" 0))))))
     (lambda ()
       ;; The TYPE's binder takes serial 0.
       (let* ([ty-a (fresh!)] [a (fresh!)] [x (fresh!)] [ys (fresh!)])
         (lam (list (tybndr "a" a type-lifted) (id "x" x (tv "a" a) 'lifted))
              (static (arr (list-t (tv "a" a)) (list-t (tv "a" a))) 7 8
                      (lam (list (id "ys" ys (list-t (tv "a" a)) 'lifted))
                           (loc "ys" ys)))))))
  ;; nested = makeStatic @(StaticPtr Int) (9, 10) (makeStatic @Int
  ;; (11, 12) val): the outer is K 4, the inner gets K 7, after the
  ;; entries' forms
  ,(top! "nested" (sp-t (sp-t int-t))
     (lambda () (static (sp-t int-t) 9 10 (static int-t 11 12 (gvar (me "val"))))))
  ;; both = (makeStatic @Int (13, 14) val, makeStatic @Int (15, 16)
  ;; val): two in one entry, left to right (K 5, K 6)
  ,(top! "both" (tup2-t (sp-t int-t) (sp-t int-t))
     (lambda ()
       (tup2 (sp-t int-t) (sp-t int-t)
             (static int-t 13 14 (gvar (me "val")))
             (static int-t 15 16 (gvar (me "val")))))))
