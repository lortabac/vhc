;;; The source of tests/run/core/calls/lib.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Lib of the calls program: functions to
;;; call with too few and too many args, a function that returns an
;;; unboxed pair, its consumer, a box Box Int, and alias tops of add3.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Lib" occ))
(define (call occ . args) (apply app (gvar (me occ)) args))
(define (i-id occ k) (id occ k int-t 'lifted))
(define (u-id occ k) (id occ k int-u 'int))
(define (ibox x) (app (gvar (types-name "I#")) x))
(define (prim op . args) (apply app (gvar (prim-name op)) args))
(define ii-t (utup2-t lifted-rr lifted-rr int-t int-t))
(define box-t `(tcon ,(me "Box")))
(define ints3 (arrs int-t int-t int-t int-t))

`((vhc-core 2)
  (header "main" "Lib" (flags 1 () ()) () () #t)
  ;; data Box = Box Int
  ,(data (me "Box") '() (list (con (me "Box") 1 box-t `((,int-t lifted)))))
  ,@(ghc-extids '("+#" "I#" "quotRemInt#" "(#,#)" "(,)"))
  ,@ghc-extdecls
  ;; add3 = \a b c -> case a of { I# x -> case b of { I# y -> case c of
  ;;   { I# z -> I# (x +# (y +# z)) } } }
  ,(top-bind (me "add3") ints3
     (lam (list (i-id "a" 0) (i-id "b" 1) (i-id "c" 2))
       (case-of (loc "a" 0) (i-id "a1" 3) int-t
         (list (alt-con (types-name "I#") (list (u-id "x" 4))
                 (case-of (loc "b" 1) (i-id "b1" 5) int-t
                   (list (alt-con (types-name "I#") (list (u-id "y" 6))
                           (case-of (loc "c" 2) (i-id "c1" 7) int-t
                             (list (alt-con (types-name "I#") (list (u-id "z" 8))
                                     (ibox (prim "+#" (loc "x" 4)
                                               (prim "+#" (loc "y" 6) (loc "z" 8)))))))))))))))
  ;; twice = \f x -> f (f x)
  ,(top-bind (me "twice") (arrs (arr int-t int-t) int-t int-t)
     (lam (list (id "f" 0 (arr int-t int-t) 'lifted) (i-id "x" 1))
       (app (loc "f" 0) (app (loc "f" 0) (loc "x" 1)))))
  ;; idf = \@a x -> x
  ,(top-bind (me "idf") (forall "a" 0 type-lifted (arr (tv "a" 0) (tv "a" 0)))
     (lam (list (tybndr "a" 1 type-lifted) (id "x" 2 (tv "a" 1) 'lifted)) (loc "x" 2)))
  ;; quotRem2 = \a b -> case a of { I# x -> case b of { I# y ->
  ;;   case quotRemInt# x y of { (# q, r #) -> (# I# q, I# r #) } } }
  ,(top-bind (me "quotRem2") (arrs int-t int-t ii-t)
     (lam (list (i-id "a" 0) (i-id "b" 1))
       (case-of (loc "a" 0) (i-id "a1" 2) ii-t
         (list (alt-con (types-name "I#") (list (u-id "x" 3))
                 (case-of (loc "b" 1) (i-id "b1" 4) ii-t
                   (list (alt-con (types-name "I#") (list (u-id "y" 5))
                           (case-of (prim "quotRemInt#" (loc "x" 3) (loc "y" 5))
                                    (id "t" 6 (utup2-t int-rr int-rr int-u int-u)
                                        '(tuple int int))
                                    ii-t
                             (list (alt-con (types-name "(#,#)")
                                            (list (u-id "q" 7) (u-id "r" 8))
                                     (app (gvar (types-name "(#,#)"))
                                          (tyarg lifted-rr) (tyarg lifted-rr)
                                          (tyarg int-t) (tyarg int-t)
                                          (ibox (loc "q" 7)) (ibox (loc "r" 8))))))))))))))
  ;; pairQR = \a b -> case quotRem2 a b of { (# q, r #) -> (q, r) }
  ,(top-bind (me "pairQR") (arrs int-t int-t (tup2-t int-t int-t))
     (lam (list (i-id "a" 0) (i-id "b" 1))
       (case-of (call "quotRem2" (loc "a" 0) (loc "b" 1))
                (id "t" 2 ii-t '(tuple lifted lifted)) (tup2-t int-t int-t)
         (list (alt-con (types-name "(#,#)") (list (i-id "q" 3) (i-id "r" 4))
                 (tup2 int-t int-t (loc "q" 3) (loc "r" 4)))))))
  ;; addA = add3; addB = addA: alias tops (S06.T01e)
  ,(top-bind (me "addA") ints3 (gvar (me "add3")))
  ,(top-bind (me "addB") ints3 (gvar (me "addA")))
  ;; useAlias = \x -> addB x x x: a call of add3
  ,(top-bind (me "useAlias") (arr int-t int-t)
     (lam (list (i-id "x" 0)) (call "addB" (loc "x" 0) (loc "x" 0) (loc "x" 0)))))
