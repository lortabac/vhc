;;; The source of tests/run/core/share/lib.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Lib of the share program: a counter in a
;;; MutableByteArray#, so a test can count how often a thunk runs, a
;;; pair P Int Int, addI to make paps of, and an alias of a CAF that
;;; bumps.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Lib" occ))
(define cell-t `(tcon ,(me "Cell")))
(define p-t `(tcon ,(me "P")))
(define (u-id occ k) (id occ k int-u 'int))
(define (s-id occ k) (id occ k state-t 'zero))
(define (prim op . args) (apply app (gvar (prim-name op)) (tyarg (prim-t "RealWorld")) args))
(define rw (gvar (prim-name "realWorld#")))
(define s-int-t (utup2-t zero-rr int-rr state-t int-u))
(define s-mba-t (utup2-t zero-rr unlifted-rr state-t mba-t))

;; case readIntArray# m 0# s of t { (# s1, k #) -> rhs }, the serials
;; of t, s1 and k from n
(define (read-cell m s n ty rhs)
  (case-of (prim "readIntArray#" m (int 0) s) (id "t" n s-int-t '(tuple zero int)) ty
    (list (alt-con (types-name "(#,#)") (list (s-id "s1" (+ n 1)) (u-id "k" (+ n 2))) rhs))))

`((vhc-core 2)
  (header "main" "Lib" (flags 1 () ()) () () #t)
  ;; data Cell = Cell (MutableByteArray# RealWorld)
  ,(data (me "Cell") '() (list (con (me "Cell") 1 cell-t `((,mba-t unlifted)))))
  ;; data P = P Int Int
  ,(data (me "P") '() (list (con (me "P") 1 p-t `((,int-t lifted) (,int-t lifted)))))
  ,@(ghc-extids '("+#" "I#" "(#,#)" "realWorld#" "newByteArray#" "readIntArray#"
                  "writeIntArray#"))
  ,@ghc-extdecls
  ;; addI = \a b -> case a of { I# x -> case b of { I# y -> I# (x +# y) } }
  ,(top-bind (me "addI") (arrs int-t int-t int-t)
     (lam (list (id "a" 0 int-t 'lifted) (id "b" 1 int-t 'lifted))
       (case-of (loc "a" 0) (id "a1" 2 int-t 'lifted) int-t
         (list (alt-con (types-name "I#") (list (u-id "x" 3))
                 (case-of (loc "b" 1) (id "b1" 4 int-t 'lifted) int-t
                   (list (alt-con (types-name "I#") (list (u-id "y" 5))
                           (app (gvar (types-name "I#"))
                                (app (gvar (prim-name "+#"))
                                     (loc "x" 3) (loc "y" 5)))))))))))
  ;; theCell = case newByteArray# 8# realWorld# of { (# s, m #) ->
  ;;   case writeIntArray# m 0# 0# s of s2 { DEFAULT -> Cell m } }: a CAF
  ,(top-bind (me "theCell") cell-t
     (case-of (prim "newByteArray#" (int 8) rw) (id "t" 0 s-mba-t '(tuple zero unlifted))
              cell-t
       (list (alt-con (types-name "(#,#)") (list (s-id "s" 1) (id "m" 2 mba-t 'unlifted))
               (case-of (prim "writeIntArray#" (loc "m" 2) (int 0) (int 0) (loc "s" 1))
                        (s-id "s2" 3) cell-t
                 (list (alt-default (app (gvar (me "Cell")) (loc "m" 2)))))))))
  ;; bump = \c -> case c of { Cell m -> case readIntArray# m 0# realWorld# of
  ;;   { (# s1, k #) -> case writeIntArray# m 0# (k +# 1#) s1 of s2
  ;;   { DEFAULT -> I# (k +# 1#) } } }: adds 1, gives the new count
  ,(top-bind (me "bump") (arr cell-t int-t)
     (lam (list (id "c" 0 cell-t 'lifted))
       (case-of (loc "c" 0) (id "c1" 1 cell-t 'lifted) int-t
         (list (alt-con (me "Cell") (list (id "m" 2 mba-t 'unlifted))
                 (read-cell (loc "m" 2) rw 3 int-t
                   (case-of (prim "writeIntArray#" (loc "m" 2) (int 0)
                                  (app (gvar (prim-name "+#")) (loc "k" 5) (int 1))
                                  (loc "s1" 4))
                            (s-id "s2" 6) int-t
                     (list (alt-default
                            (app (gvar (types-name "I#"))
                                 (app (gvar (prim-name "+#")) (loc "k" 5) (int 1))))))))))))
  ;; count = \c -> case c of { Cell m -> case readIntArray# m 0# realWorld# of
  ;;   { (# s1, k #) -> I# k } }
  ,(top-bind (me "count") (arr cell-t int-t)
     (lam (list (id "c" 0 cell-t 'lifted))
       (case-of (loc "c" 0) (id "c1" 1 cell-t 'lifted) int-t
         (list (alt-con (me "Cell") (list (id "m" 2 mba-t 'unlifted))
                 (read-cell (loc "m" 2) rw 3 int-t
                   (app (gvar (types-name "I#")) (loc "k" 5))))))))
  ;; fcaf = case bump theCell of k { DEFAULT -> addI k }: a CAF that
  ;; does work, its value a fun
  ,(top-bind (me "fcaf") (arr int-t int-t)
     (case-of (app (gvar (me "bump")) (gvar (me "theCell"))) (id "k" 0 int-t 'lifted)
              (arr int-t int-t)
       (list (alt-default (app (gvar (me "addI")) (loc "k" 0))))))
  ;; aliasF = fcaf: an alias top (S06.T01e)
  ,(top-bind (me "aliasF") (arr int-t int-t) (gvar (me "fcaf")))
  ;; useAF = \x -> aliasF x: forces fcaf, then an apply
  ,(top-bind (me "useAF") (arr int-t int-t)
     (lam (list (id "x" 0 int-t 'lifted)) (app (gvar (me "aliasF")) (loc "x" 0)))))
