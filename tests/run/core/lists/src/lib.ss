;;; The source of tests/run/core/lists/lib.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Lib of the lists program: list functions
;;; on GHC's List, an infinite list (from), and zip into GHC's pairs.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Lib" occ))
(define (call occ . args) (apply app (gvar (me occ)) args))
(define a-t (tv "a" 1))
(define b-t (tv "b" 2))
(define (i-id occ k) (id occ k int-t 'lifted))
(define (u-id occ k) (id occ k int-u 'int))
;; I# (x +# k)
(define (plus-k x k) (app (gvar (types-name "I#")) (app (gvar (prim-name "+#")) x (int k))))
(define (forall-ab body) (forall "a" 1 type-lifted (forall "b" 2 type-lifted body)))

`((vhc-core 2)
  (header "main" "Lib" (flags 1 () ()) () () #t)
  ,@(ghc-extids '("+#" "-#" "I#" ":" "[]" "(,)"))
  ,@ghc-extdecls
  ;; from = \n -> n : from (case n of { I# x -> I# (x +# 1#) })
  ,(top-rec (me "from") (arr int-t (list-t int-t))
     (lam (list (i-id "n" 0))
       (cons-of int-t (loc "n" 0)
                (call "from" (case-of (loc "n" 0) (i-id "n1" 1) int-t
                               (list (alt-con (types-name "I#") (list (u-id "x" 2))
                                       (plus-k (loc "x" 2) 1))))))))
  ;; take = \@a n xs -> case n of { I# k -> case k of
  ;;   { DEFAULT -> case xs of { [] -> []; y : ys -> y : take (I# (k -# 1#)) ys };
  ;;     0# -> [] } }
  ,(top-rec (me "take") (forall "a" 0 type-lifted
                          (arrs int-t (list-t (tv "a" 0)) (list-t (tv "a" 0))))
     (lam (list (tybndr "a" 1 type-lifted) (i-id "n" 2) (id "xs" 3 (list-t a-t) 'lifted))
       (case-of (loc "n" 2) (i-id "n1" 4) (list-t a-t)
         (list (alt-con (types-name "I#") (list (u-id "k" 5))
                 (case-of (loc "k" 5) (u-id "k1" 6) (list-t a-t)
                   (list (alt-default
                          (case-of (loc "xs" 3) (id "xs1" 7 (list-t a-t) 'lifted) (list-t a-t)
                            (list (alt-con (types-name "[]") '() (nil-of a-t))
                                  (alt-con (types-name ":")
                                           (list (id "y" 8 a-t 'lifted)
                                                 (id "ys" 9 (list-t a-t) 'lifted))
                                    (cons-of a-t (loc "y" 8)
                                             (call "take" (tyarg a-t)
                                                   (app (gvar (types-name "I#"))
                                                        (app (gvar (prim-name "-#"))
                                                             (loc "k" 5) (int 1)))
                                                   (loc "ys" 9)))))))
                         (alt-int 0 (nil-of a-t)))))))))
  ;; map = \@a @b f xs -> case xs of { [] -> []; y : ys -> f y : map f ys }
  ,(top-rec (me "map") (forall "a" 0 type-lifted
                         (forall "b" 1 type-lifted
                           (arrs (arr (tv "a" 0) (tv "b" 1)) (list-t (tv "a" 0))
                                 (list-t (tv "b" 1)))))
     (lam (list (tybndr "a" 2 type-lifted) (tybndr "b" 3 type-lifted)
                (id "f" 4 (arr (tv "a" 2) (tv "b" 3)) 'lifted)
                (id "xs" 5 (list-t (tv "a" 2)) 'lifted))
       (case-of (loc "xs" 5) (id "xs1" 6 (list-t (tv "a" 2)) 'lifted) (list-t (tv "b" 3))
         (list (alt-con (types-name "[]") '() (nil-of (tv "b" 3)))
               (alt-con (types-name ":")
                        (list (id "y" 7 (tv "a" 2) 'lifted)
                              (id "ys" 8 (list-t (tv "a" 2)) 'lifted))
                 (cons-of (tv "b" 3) (app (loc "f" 4) (loc "y" 7))
                          (call "map" (tyarg (tv "a" 2)) (tyarg (tv "b" 3)) (loc "f" 4)
                                (loc "ys" 8))))))))
  ;; sum = \xs -> case xs of { [] -> I# 0#; y : ys -> case y of { I# a ->
  ;;   case sum ys of { I# b -> I# (a +# b) } } }
  ,(top-rec (me "sum") (arr (list-t int-t) int-t)
     (lam (list (id "xs" 0 (list-t int-t) 'lifted))
       (case-of (loc "xs" 0) (id "xs1" 1 (list-t int-t) 'lifted) int-t
         (list (alt-con (types-name "[]") '() (boxed 0))
               (alt-con (types-name ":")
                        (list (i-id "y" 2) (id "ys" 3 (list-t int-t) 'lifted))
                 (case-of (loc "y" 2) (i-id "y1" 4) int-t
                   (list (alt-con (types-name "I#") (list (u-id "a" 5))
                           (case-of (call "sum" (loc "ys" 3)) (i-id "s" 6) int-t
                             (list (alt-con (types-name "I#") (list (u-id "b" 7))
                                     (app (gvar (types-name "I#"))
                                          (app (gvar (prim-name "+#"))
                                               (loc "a" 5) (loc "b" 7))))))))))))))
  ;; zip = \@a @b xs ys -> case xs of { [] -> []; x : xt -> case ys of
  ;;   { [] -> []; y : yt -> (x, y) : zip xt yt } }
  ,(top-rec (me "zip") (forall "a" 0 type-lifted
                         (forall "b" 1 type-lifted
                           (arrs (list-t (tv "a" 0)) (list-t (tv "b" 1))
                                 (list-t (tup2-t (tv "a" 0) (tv "b" 1))))))
     (let ([a (tv "a" 2)] [b (tv "b" 3)])
       (lam (list (tybndr "a" 2 type-lifted) (tybndr "b" 3 type-lifted)
                  (id "xs" 4 (list-t a) 'lifted) (id "ys" 5 (list-t b) 'lifted))
         (case-of (loc "xs" 4) (id "xs1" 6 (list-t a) 'lifted) (list-t (tup2-t a b))
           (list (alt-con (types-name "[]") '() (nil-of (tup2-t a b)))
                 (alt-con (types-name ":")
                          (list (id "x" 7 a 'lifted) (id "xt" 8 (list-t a) 'lifted))
                   (case-of (loc "ys" 5) (id "ys1" 9 (list-t b) 'lifted) (list-t (tup2-t a b))
                     (list (alt-con (types-name "[]") '() (nil-of (tup2-t a b)))
                           (alt-con (types-name ":")
                                    (list (id "y" 10 b 'lifted)
                                          (id "yt" 11 (list-t b) 'lifted))
                             (cons-of (tup2-t a b) (tup2 a b (loc "x" 7) (loc "y" 10))
                                      (call "zip" (tyarg a) (tyarg b) (loc "xt" 8)
                                            (loc "yt" 11))))))))))))
  ;; double = \n -> case n of { I# x -> I# (x +# x) }
  ,(top-bind (me "double") (arr int-t int-t)
     (lam (list (i-id "n" 0))
       (case-of (loc "n" 0) (i-id "n1" 1) int-t
         (list (alt-con (types-name "I#") (list (u-id "x" 2))
                 (app (gvar (types-name "I#"))
                      (app (gvar (prim-name "+#")) (loc "x" 2) (loc "x" 2)))))))))
