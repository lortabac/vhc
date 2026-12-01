;;; The source of kernels/S2Lib.vcore (spike S2, S06.T01a, T01b).
;;; regen.sh builds it with tools/vcore-build.ss. Edit this, not the
;;; .vcore. Module S2Lib: the data types the dispatch loops
;;; scrutinize, the pattern lists they walk, the small funs and values
;;; the forcing and alloc loops use, and the funs S2Calls calls.
;;;
;;; The regular pattern lists are static con tops (Note [Static cons]
;;; in (vhc backend codegen)): one rec group of `period` cells per
;;; list, so every element is a value and whnf finds it at once. The
;;; cells go in reverse order, so only the last cell needs a patch.
;;;
;;; The random lists are too long for static tops (2^20 cells). A CAF
;;; builds each one at its first force, from an LCG: mkP i s acc
;;; prepends the element of each new seed. Their elements are the same
;;; element tops, forced before they go in the list, so a loop finds
;;; values there too.
(import (chezscheme) (tests core-src) (s2 decls))

;; mkK = \a0 ... a(k-1) ->
;;   let g = \ak ... a(m-1) -> 1 + a0 + ... + a(m-1) in g
;; Arity k; returns a fun of the other m - k args. Used for the
;; over-applied calls. Serials: a_j is j for j < k, g is k, a_j is
;; j + 1 for j >= k.
(define (mk-fun k m)
  (let ([g (id "g" k (apply arrs (make-list (+ (- m k) 1) int-t)) 'lifted)]
        [inner (map (lambda (j) (i-id (string-append "a" (number->string j)) (+ j 1)))
                    (iota-from k (- m k)))])
    (lam (int-params 0 k)
      (let-in g (lam inner (sum-body (append (int-params 0 k) inner) (+ m 1)))
        (var g)))))

(define (int-top k) (gvar (lib (string-append "i" (number->string k)))))

;; Int tops i0 ... i20: I# k. A con top whose field is (I# k) itself
;; is not static (the arg is not an atom): it would be a CAF.
(define int-tops
  (map (lambda (k)
         (top-bind (lib (string-append "i" (number->string k))) int-t (boxed k)))
       (iota 21)))

;; The element of con c (index j) of a type: a con top "v" ++ occ,
;; holding i(j + 1) if c has a field. A nullary con as a cell's atom
;; would make the cell a CAF too, so it gets a top as well.
(define (elem-name c) (lib (string-append "v" c)))

(define (elem-tops ty)
  (let ([cs (cons-of-type ty)])
    (map (lambda (c j)
           (top-bind (elem-name c) ty
                     (if (nullary? c)
                         (gvar (lib c))
                         (app (gvar (lib c)) (int-top (+ j 1))))))
         cs (iota (length cs)))))

(define (elem ty j) (gvar (elem-name (list-ref (cons-of-type ty) j))))

;; The name of cell i of the list occ: occ itself for 0, else occ_i.
(define (cell occ i)
  (lib (if (= i 0) occ (string-append occ "_" (number->string i)))))

;; A cyclic list occ of period cells: cell i holds (elem-of i).
(define (cyclic occ elem-ty elem-of)
  (let ([ty (list-t elem-ty)])
    (rec-tops
     (map (lambda (i)
            (list (cell occ i) ty
                  (cons-of elem-ty (elem-of i) (gvar (cell occ (mod (+ i 1) period))))))
          (reverse (iota period))))))

(define (pattern occ ty kind)
  (let ([k (length (cons-of-type ty))])
    (cyclic occ ty (lambda (i) (elem ty (pattern-con kind k i))))))

;;; Random lists

;; pickP = \s -> the element of seed s. Kind "r": con s rem k. Kind
;; "rl": the last con if s rem 10 /= 9, else con (s quot 10) rem (k - 1).
;;   case remInt# s k# of { DEFAULT -> v(k-1); 0# -> v0; ... }
(define (pick-top occ ty kind)
  (let* ([k (length (cons-of-type ty))]
         [s (u-id "s" 0)]
         ;; case remInt# X m# of { DEFAULT -> vD; 0# -> v0; ...; (m-2)# -> v(m-2) }
         [table (lambda (x m serial default)
                  (case-of (prim "remInt#" x (int m)) (u-id "r" serial) ty
                    (cons (alt-default default)
                          (map (lambda (j) (alt-int j (elem ty j))) (iota (- m 1))))))])
    (top-bind (lib (string-append "pick" occ)) (arr int-u ty)
      (lam (list s)
        (if (string=? kind "r")
            (table (var s) k 1 (elem ty (- k 1)))
            (case-of (prim "remInt#" (var s) (int 10)) (u-id "d" 1) ty
              (list (alt-default (elem ty (- k 1)))
                    (alt-int 9 (table (prim "quotInt#" (var s) (int 10)) (- k 1) 2
                                      (elem ty (- k 2)))))))))))

;; mkP = \i s acc -> case i of { DEFAULT -> case remInt# (s *# 48271#)
;;   2147483647# of s1 -> case pickP s1 of e -> mkP (i -# 1#) s1 (e : acc);
;;   0# -> acc }
(define (mk-top occ ty)
  (let* ([lt (list-t ty)]
         [self (lib (string-append "mk" occ))]
         [i (u-id "i" 0)] [s (u-id "s" 1)] [acc (id "acc" 2 lt 'lifted)]
         [s1 (u-id "s1" 4)] [e (id "e" 5 ty 'lifted)])
    (top-rec self (arrs int-u int-u lt lt)
      (lam (list i s acc)
        (case-of (var i) (u-id "i1" 3) lt
          (list (alt-default
                 (case-of (prim "remInt#" (prim "*#" (var s) (int 48271))
                                (int 2147483647))
                          s1 lt
                   (list (alt-default
                          (case-of (app (gvar (lib (string-append "pick" occ))) (var s1))
                                   e lt
                            (list (alt-default
                                   (app (gvar self) (minus (var i) (int 1)) (var s1)
                                        (cons-of ty (var e) (var acc))))))))))
                (alt-int 0 (var acc))))))))

;; The pick, mk and CAF tops of the random list occ.
(define (random-list occ ty kind)
  (list (pick-top occ ty kind)
        (mk-top occ ty)
        (top-bind (lib occ) (list-t ty)
          (app (gvar (lib (string-append "mk" occ))) (int random-length)
               (int (cdr (assoc occ random-seeds))) (nil-of ty)))))

;;; Other tops

;; box1 = Box i1: a Box whose field is a value.
(define box-top (top-bind (lib "box1") box-t (app (gvar (lib "Box")) (int-top 1))))

;; evOne = add1 i0: a CAF, an evaluated thunk after its first force.
(define ev-top (top-bind (lib "evOne") int-t (app (gvar (lib "add1")) (int-top 0))))

;; keepN = \c -> case c of { con1 ... -> 1#; con2 ... -> 2# }: a call
;; the alloc loops pass their new con to, so it can't be dropped.
(define (keep-top occ ty cons nfields)
  (top-bind (lib occ) (arr ty int-u)
    (lam (list (id "c" 0 ty 'lifted))
      (case-of (loc "c" 0) (id "c1" 1 ty 'lifted) int-u
        (map (lambda (c j)
               (alt-con (lib c)
                        (map (lambda (f) (i-id "a" (+ 2 (* j nfields) f))) (iota nfields))
                        (int (+ j 1))))
             cons '(0 1))))))

;;; Funs for S2Calls (S06.T01b)

;; twice = \f x -> f (f x)
(define twice-top
  (let ([f (id "f" 0 (arr int-t int-t) 'lifted)] [x (i-id "x" 1)])
    (top-bind (lib "twice") (arrs (arr int-t int-t) int-t int-t)
      (lam (list f x) (app (var f) (app (var f) (var x)))))))

;; addc = \a b -> case a of I# x -> case b of I# y ->
;;   case remInt# y 6# of { DEFAULT -> I# (x +# 1#); 1# -> I# (x +# 3#);
;;   ...; 5# -> I# (x +# 11#) }
;; Arm r adds 2r + 1. Big enough that cp0 doesn't inline it (see
;; regen.sh's opt/ output). Used by the linkage rows.
(define addc-top
  (let* ([a (i-id "a" 0)] [b (i-id "b" 1)] [x (u-id "x" 3)] [y (u-id "y" 5)]
         [arm (lambda (r)
                (let ([rhs (ibox (plus (var x) (int (+ 1 (* 2 r)))))])
                  (if (= r 0) (alt-default rhs) (alt-int r rhs))))])
    (top-bind (lib "addc") (ints 2)
      (lam (list a b)
        (case-of (var a) (i-id "a1" 2) int-t
          (list (alt-con (types-name "I#") (list x)
                  (case-of (var b) (i-id "b1" 4) int-t
                    (list (alt-con (types-name "I#") (list y)
                            (case-of (prim "remInt#" (var y) (int 6)) (u-id "r" 6) int-t
                              (map arm (iota 6)))))))))))))

;; mapI = \f xs -> case xs of { [] -> []; y : ys -> f y : mapI f ys }
(define map-top
  (let ([f (id "f" 0 (arr int-t int-t) 'lifted)]
        [xs (id "xs" 1 (list-t int-t) 'lifted)]
        [y (i-id "y" 3)]
        [ys (id "ys" 4 (list-t int-t) 'lifted)])
    (top-rec (lib "mapI") (arrs (arr int-t int-t) (list-t int-t) (list-t int-t))
      (lam (list f xs)
        (case-of (var xs) (id "xs1" 2 (list-t int-t) 'lifted) (list-t int-t)
          (list (alt-con (types-name "[]") '() (nil-of int-t))
                (alt-con (types-name ":") (list y ys)
                  (cons-of int-t (app (var f) (var y))
                           (app (gvar (lib "mapI")) (var f) (var ys))))))))))

;; sumAcc = \xs acc -> case xs of { [] -> acc;
;;   y : ys -> case y of I# v -> sumAcc ys (acc +# v) }
(define sum-top
  (let ([xs (id "xs" 0 (list-t int-t) 'lifted)] [acc (u-id "acc" 1)]
        [y (i-id "y" 3)] [ys (id "ys" 4 (list-t int-t) 'lifted)] [v (u-id "v" 6)])
    (top-rec (lib "sumAcc") (arrs (list-t int-t) int-u int-u)
      (lam (list xs acc)
        (case-of (var xs) (id "xs1" 2 (list-t int-t) 'lifted) int-u
          (list (alt-con (types-name "[]") '() (var acc))
                (alt-con (types-name ":") (list y ys)
                  (case-of (var y) (i-id "y1" 5) int-u
                    (list (alt-con (types-name "I#") (list v)
                            (app (gvar (lib "sumAcc")) (var ys)
                                 (plus (var acc) (var v)))))))))))))

;; xs3 = [i1, i2, i3], one static con top per cell (an arg that is not
;; an atom would make a cell a CAF).
(define xs3-tops
  (let ([cell (lambda (occ k rest)
                (top-bind (lib occ) (list-t int-t)
                          (cons-of int-t (int-top k) (gvar (lib rest)))))])
    (list (top-bind (lib "nil3") (list-t int-t) (nil-of int-t))
          (cell "xs3c" 3 "nil3")
          (cell "xs3b" 2 "xs3c")
          (cell "xs3" 1 "xs3b"))))

`((vhc-core 2)
  (header "main" "S2Lib" (flags 1 () ()) () () #t)
  ,@lib-decls
  ,@(sorted-extids
     (cons (primop-extid "remInt#")
           (ghc-extids '("+#" "-#" "*#" "quotInt#" "I#" ":" "[]"))))
  ,@ghc-extdecls
  ,(top-bind (lib "add1") (arr int-t int-t) (add-fun 1))
  ,(top-bind (lib "add3") (ints 3) (add-fun 3))
  ,(top-bind (lib "add8") (ints 8) (add-fun 8))
  ,(top-bind (lib "add2") (ints 2) (add-fun 2))
  ,(top-bind (lib "add4") (ints 4) (add-fun 4))
  ,(top-bind (lib "add5") (ints 5) (add-fun 5))
  ,(top-bind (lib "add9") (ints 9) (add-fun 9))
  ,(top-bind (lib "mk1") (ints 2) (mk-fun 1 2))
  ,(top-bind (lib "mk3") (ints 5) (mk-fun 3 5))
  ,twice-top
  ,addc-top
  ,map-top
  ,sum-top
  ,@xs3-tops
  ,(keep-top "keep1" t2-t '("A2" "B2") 1)
  ,(keep-top "keep2" p2-t '("Q1" "Q2") 2)
  ,@int-tops
  ,@(apply append (map elem-tops (list t2-t t5-t t20-t m5-t)))
  ,box-top
  ,ev-top
  ,(pattern "pat2u" t2-t "u")
  ,(pattern "pat5u" t5-t "u")
  ,(pattern "pat5f" t5-t "f")
  ,(pattern "pat5l" t5-t "l")
  ,(pattern "pat20u" t20-t "u")
  ,(pattern "pat20f" t20-t "f")
  ,(pattern "pat20l" t20-t "l")
  ,(pattern "patM5u" m5-t "u")
  ,@(random-list "pat5r" t5-t "r")
  ,@(random-list "pat5rl" t5-t "rl")
  ,@(random-list "pat20r" t20-t "r")
  ,@(random-list "pat20rl" t20-t "rl"))
