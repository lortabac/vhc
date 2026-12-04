;;; The source of tests/run/core/exceptions/lib.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Lib of the exceptions program: an Int-like
;;; box N, a result R, a pair P, and divN (raises divZero).
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Lib" occ))
(define n-t `(tcon ,(me "N")))
(define r-t `(tcon ,(me "R")))
(define p-t `(tcon ,(me "P")))
(define (n x) (app (gvar (me "N")) x))
(define (n-id occ k) (id occ k n-t 'lifted))
(define (i-id occ k) (id occ k int-u 'int))
;; raiseDivZero# @ty (##)
(define (raise-div-zero ty)
  (app (gvar (prim-name "raiseDivZero#")) (tyarg lifted-rr) (tyarg ty)
       (gvar (types-name "(##)"))))

`((vhc-core 2)
  (header "main" "Lib" (flags 1 () ()) () () #t)
  ;; data N = N Int#
  ,(data (me "N") '() (list (con (me "N") 1 n-t `((,int-u int)))))
  ;; data R = Ok N | Caught N | Dflt
  ,(data (me "R") '() (list (con (me "Ok") 1 r-t `((,n-t lifted)))
                            (con (me "Caught") 2 r-t `((,n-t lifted)))
                            (con (me "Dflt") 3 r-t '())))
  ;; data P = P R R
  ,(data (me "P") '() (list (con (me "P") 1 p-t `((,r-t lifted) (,r-t lifted)))))
  ,@(ghc-extids '("quotInt#" "raiseDivZero#" "(##)"))
  ,@ghc-extdecls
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
                                     (raise-div-zero n-t)))))))))))))
