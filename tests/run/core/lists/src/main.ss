;;; The source of tests/run/core/lists/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main of the lists program: Lib's functions
;;; on infinite lists, strings, pairs, local and top-level cyclic
;;; lists (let rec), and lists whose tail raises.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
(define (lib occ) (main-name "Lib" occ))
(define (call occ . args) (apply app (gvar (lib occ)) args))
(define ints (list-t int-t))
(define (take-ints k xs) (call "take" (tyarg int-t) (boxed k) xs))
(define (raise-at ty) (app (gvar (prim-name "raiseDivZero#")) (tyarg lifted-rr) (tyarg ty)
                           (gvar (types-name "(##)"))))
(define (ints-of ks) (list-of int-t (map boxed ks)))
(define (forall-ab body)
  (forall "a" 0 type-lifted (forall "b" 1 type-lifted body)))

`((vhc-core 2)
  (header "main" "Main" (flags 1 () ()) ((dep "main" "Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("I#" "C#" ":" "[]" "(,)" "raiseDivZero#" "(##)"))
      (list (vanilla-extid (lib "from") (arr int-t ints))
            (vanilla-extid (lib "take")
                           (forall "a" 0 type-lifted
                             (arrs int-t (list-t (tv "a" 0)) (list-t (tv "a" 0)))))
            (vanilla-extid (lib "map") (forall-ab (arrs (arr (tv "a" 0) (tv "b" 1))
                                                        (list-t (tv "a" 0))
                                                        (list-t (tv "b" 1)))))
            (vanilla-extid (lib "sum") (arr ints int-t))
            (vanilla-extid (lib "zip") (forall-ab (arrs (list-t (tv "a" 0)) (list-t (tv "b" 1))
                                                        (list-t (tup2-t (tv "a" 0)
                                                                        (tv "b" 1))))))
            (vanilla-extid (lib "double") (arr int-t int-t)))))
  ,@ghc-extdecls
  ,(top-bind (me "nats") ints (call "from" (boxed 0)))
  ,(top-bind (me "firstFive") ints (take-ints 5 (call "from" (boxed 1))))
  ,(top-bind (me "doubles") ints
     (call "map" (tyarg int-t) (tyarg int-t) (gvar (lib "double"))
           (take-ints 4 (call "from" (boxed 1)))))
  ,(top-bind (me "total") int-t (call "sum" (take-ints 10 (call "from" (boxed 1)))))
  ,(top-bind (me "hello") (list-t char-t) (string-of "hello"))
  ;; a TAB, a quote, e-acute (233), then \128 before a digit: "\128\&1"
  ,(top-bind (me "escapes") (list-t char-t) (string-of "a\tb\"c\xe9;d\x80;1"))
  ,(top-bind (me "pairs") (list-t (tup2-t int-t char-t))
     (call "zip" (tyarg int-t) (tyarg char-t) (take-ints 3 (call "from" (boxed 0)))
           (string-of "abc")))
  ,(top-bind (me "strPair") (tup2-t (list-t char-t) char-t)
     (tup2 (list-t char-t) char-t (string-of "hi") (chr #\x)))
  ;; cyc = let xs = 1 : 2 : xs in take 5 xs
  ,(top-bind (me "cyc") ints
     (letrec-in (list (list (id "xs" 0 ints 'lifted)
                            (cons-of int-t (boxed 1) (cons-of int-t (boxed 2) (loc "xs" 0)))))
       (take-ints 5 (loc "xs" 0))))
  ;; mutual = let { xs = 1 : ys; ys = 2 : xs } in take 5 ys
  ,(top-bind (me "mutual") ints
     (letrec-in (list (list (id "xs" 0 ints 'lifted) (cons-of int-t (boxed 1) (loc "ys" 1)))
                      (list (id "ys" 1 ints 'lifted) (cons-of int-t (boxed 2) (loc "xs" 0))))
       (take-ints 5 (loc "ys" 1))))
  ;; ones = 1 : ones: a cyclic static list, cut at 100 elements
  ,(top-rec (me "ones") ints (cons-of int-t (boxed 1) (gvar (me "ones"))))
  ,(top-bind (me "empty") ints (nil-of int-t))
  ,(top-bind (me "nested") (list-t ints)
     (list-of ints (list (ints-of '(1)) (ints-of '(2 3)) (nil-of int-t))))
  ,(top-bind (me "negs") ints (ints-of '(-1 2)))
  ,(top-bind (me "boomTail") ints
     (cons-of int-t (boxed 1) (cons-of int-t (boxed 2) (raise-at ints))))
  ;; boomElem = [1, 2, raise]: an element raises, not the tail
  ,(top-bind (me "boomElem") ints
     (cons-of int-t (boxed 1)
              (cons-of int-t (boxed 2) (cons-of int-t (raise-at int-t) (nil-of int-t)))))
  ,(top-bind (me "boomStr") (list-t char-t)
     (cons-of char-t (chr #\a) (cons-of char-t (chr #\b) (raise-at (list-t char-t))))))
