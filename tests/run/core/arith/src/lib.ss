;;; The source of tests/run/core/arith/lib.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Lib of the arith program: an Int-like box
;;; N, a record Pair, and arithmetic on N.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Lib" occ))
(define n-t `(tcon ,(me "N")))
(define pair-t `(tcon ,(me "Pair")))
(define (n x) (app (gvar (me "N")) x))
(define (n-id occ k) (id occ k n-t 'lifted))
(define (i-id occ k) (id occ k int-u 'int))

;; occ = \a b -> case a of { N x -> case b of { N y -> N (op x y) } }
(define (bin-op occ op)
  (top-bind (me occ) (arrs n-t n-t n-t)
    (lam (list (n-id "a" 0) (n-id "b" 1))
      (case-of (loc "a" 0) (n-id "a1" 2) n-t
        (list (alt-con (me "N") (list (i-id "x" 3))
                (case-of (loc "b" 1) (n-id "b1" 4) n-t
                  (list (alt-con (me "N") (list (i-id "y" 5))
                          (n (app (gvar (prim-name op)) (loc "x" 3) (loc "y" 5))))))))))))

`((vhc-core 2)
  (header "main" "Lib" (flags 1 () ()) () () #t)
  ;; data N = N Int#
  ,(data (me "N") '() (list (con (me "N") 1 n-t `((,int-u int)))))
  ;; data Pair = Pair N N
  ,(data (me "Pair") '() (list (con (me "Pair") 1 pair-t `((,n-t lifted) (,n-t lifted)))))
  ,@(ghc-extids '("*#" "+#" "-#" "quotInt#" "raiseDivZero#" "(##)"))
  ,@ghc-extdecls
  ,(bin-op "plus" "+#")
  ,(bin-op "minus" "-#")
  ,(bin-op "times" "*#")
  ;; fact = \m -> case m of { N x -> case x of
  ;;   { DEFAULT -> times m (fact (N (x -# 1#))); 0# -> N 1# } }
  ,(top-rec (me "fact") (arr n-t n-t)
     (lam (list (n-id "m" 0))
       (case-of (loc "m" 0) (n-id "m1" 1) n-t
         (list (alt-con (me "N") (list (i-id "x" 2))
                 (case-of (loc "x" 2) (i-id "x1" 3) n-t
                   (list (alt-default
                          (app (gvar (me "times")) (loc "m" 0)
                               (app (gvar (me "fact"))
                                    (n (app (gvar (prim-name "-#")) (loc "x" 2) (int 1))))))
                         (alt-int 0 (n (int 1))))))))))
  ;; divN = \a b -> case a of { N x -> case b of { N y -> case y of
  ;;   { DEFAULT -> N (quotInt# x y); 0# -> raiseDivZero# @N (##) } } }
  ,(top-bind (me "divN") (arrs n-t n-t n-t)
     (lam (list (n-id "a" 0) (n-id "b" 1))
       (case-of (loc "a" 0) (n-id "a1" 2) n-t
         (list (alt-con (me "N") (list (i-id "x" 3))
                 (case-of (loc "b" 1) (n-id "b1" 4) n-t
                   (list (alt-con (me "N") (list (i-id "y" 5))
                           (case-of (loc "y" 5) (i-id "y1" 6) n-t
                             (list (alt-default
                                    (n (app (gvar (prim-name "quotInt#"))
                                            (loc "x" 3) (loc "y" 5))))
                                   (alt-int 0
                                     (app (gvar (prim-name "raiseDivZero#")) (tyarg lifted-rr)
                                          (tyarg n-t) (gvar (types-name "(##)"))))))))))))))
  ;; constN = \a b -> a: b is never forced
  ,(top-bind (me "constN") (arrs n-t n-t n-t)
     (lam (list (n-id "a" 0) (n-id "b" 1)) (loc "a" 0))))
