;;; Shared parts of the S2 kernel sources (spike S2, S06.T01a, T01b):
;;; the data decls of S2Lib, the pattern formulas and small Core
;;; helpers.
;;; The sources import it; regen.sh puts kernels/src on the libdirs
;;; (no object is written: compile-imported-libraries is off).
;;;
;;; bench.ss has the same pattern formulas and LCG for the expected
;;; values: change both.
(library (s2 decls)
  (export
    ;; Names and sizes
    lib period random-length random-seeds
    ;; Types and decls
    t2-t t5-t t20-t m5-t box-t p2-t
    t2-decl t5-decl t20-decl m5-decl box-decl p2-decl lib-decls
    cons-of-type nullary? field-count
    ints ints3 ints8 int-op
    ;; Patterns
    pattern-con
    ;; Helpers
    i-id u-id var prim ibox plus minus rec-tops primop-extid iota-from
    ;; Funs
    sum-body int-params add-fun)
  (import (chezscheme) (tests core-src))

  ;;; Names and sizes

  ;; The Core name of occ in module S2Lib.
  (define (lib occ) (main-name "S2Lib" occ))

  ;; Length of every static pattern list. Divisible by 2, 5, 10, 20.
  (define period 200)

  ;; Length of the random lists, built at load by a CAF: longer than
  ;; any branch predictor's history.
  (define random-length (expt 2 20))

  ;; The LCG seed of each random list (minstd: s' = s * 48271 rem
  ;; 2^31 - 1).
  (define random-seeds
    '(("pat5r" . 12345) ("pat5rl" . 23456) ("pat20r" . 34567) ("pat20rl" . 45678)))

  ;;; Types and decls

  ;; The types of S2Lib.
  (define t2-t `(tcon ,(lib "T2")))
  (define t5-t `(tcon ,(lib "T5")))
  (define t20-t `(tcon ,(lib "T20")))
  (define m5-t `(tcon ,(lib "M5")))
  (define box-t `(tcon ,(lib "Box")))
  (define p2-t `(tcon ,(lib "P2")))

  ;; Con occs, in tag order.
  (define t2-cons '("A2" "B2"))
  (define t5-cons '("A5" "B5" "C5" "D5" "E5"))
  (define t20-cons
    (map (lambda (i) (string-append "C" (if (< i 9) "0" "") (number->string (+ i 1))))
         (iota 20)))
  (define m5-cons '("N0" "N1" "R2" "R3" "R4"))

  ;; The con occs of a dispatch type, in tag order.
  (define (cons-of-type ty)
    (cond
      [(equal? ty t2-t) t2-cons]
      [(equal? ty t5-t) t5-cons]
      [(equal? ty t20-t) t20-cons]
      [(equal? ty m5-t) m5-cons]
      [else (error 'cons-of-type "unknown" ty)]))

  ;; Is con occ c nullary? Only M5's first two are.
  (define (nullary? c) (and (member c '("N0" "N1")) #t))

  ;; The number of cons of ty that have a field.
  (define (field-count ty)
    (length (filter (lambda (c) (not (nullary? c))) (cons-of-type ty))))

  ;; A data decl whose cons each have one lazy Int field.
  (define (int-data occ ty occs)
    (data (lib occ) '()
          (map (lambda (c tag) (con (lib c) tag ty `((,int-t lifted))))
               occs (map (lambda (i) (+ i 1)) (iota (length occs))))))

  ;; The data decls of S2Lib.
  (define t2-decl (int-data "T2" t2-t t2-cons))
  (define t5-decl (int-data "T5" t5-t t5-cons))
  (define t20-decl (int-data "T20" t20-t t20-cons))
  ;; data M5 = N0 | N1 | R2 Int | R3 Int | R4 Int
  (define m5-decl
    (data (lib "M5") '()
          (list (con (lib "N0") 1 m5-t '())
                (con (lib "N1") 2 m5-t '())
                (con (lib "R2") 3 m5-t `((,int-t lifted)))
                (con (lib "R3") 4 m5-t `((,int-t lifted)))
                (con (lib "R4") 5 m5-t `((,int-t lifted))))))
  ;; data Box = Box Int (lazy field)
  (define box-decl (int-data "Box" box-t '("Box")))
  ;; data P2 = Q1 Int Int | Q2 Int Int: two fields, for the alloc rows.
  (define p2-decl
    (data (lib "P2") '()
          (list (con (lib "Q1") 1 p2-t `((,int-t lifted) (,int-t lifted)))
                (con (lib "Q2") 2 p2-t `((,int-t lifted) (,int-t lifted))))))

  (define lib-decls (list t2-decl t5-decl t20-decl m5-decl box-decl p2-decl))

  ;; Fun types: Int -> ... -> Int with k Int args, the ones with 3
  ;; and 8 args, and Int# -> Int# -> Int#.
  (define (ints k) (apply arrs (make-list (+ k 1) int-t)))
  (define ints3 (ints 3))
  (define ints8 (ints 8))
  (define int-op (arrs int-u int-u int-u))

  ;;; Patterns

  ;; The con index (0-based) of element i of a static pattern of kind
  ;; ("u" uniform, "f" 90% first con, "l" 90% last con) over k cons.
  (define (pattern-con kind k i)
    (cond
      [(string=? kind "u") (mod i k)]
      [(string=? kind "f")
       (if (< (mod i 10) 9) 0 (+ 1 (mod (div i 10) (- k 1))))]
      [(string=? kind "l")
       (if (< (mod i 10) 9) (- k 1) (mod (div i 10) (- k 1)))]
      [else (error 'pattern-con "unknown kind" kind)]))

  ;;; Helpers

  ;; Binders: a lifted Int, an Int#.
  (define (i-id occ k) (id occ k int-t 'lifted))
  (define (u-id occ k) (id occ k int-u 'int))
  ;; The var of a binder made by id.
  (define (var b) `(var ,(cadr b)))
  ;; A primop call, I# x, x +# y, x -# y.
  (define (prim op . args) (apply app (gvar (prim-name op)) args))
  (define (ibox x) (app (gvar (types-name "I#")) x))
  (define (plus a b) (prim "+#" a b))
  (define (minus a b) (prim "-#" a b))

  ;; The extid of a primop of type Int# -> Int# -> Int# that
  ;; (tests core-src) has no entry for.
  (define (primop-extid occ) `(extid ,(prim-name occ) ,int-op lifted primop))

  ;; One rec group of top binds: each is (name ty rhs).
  (define (rec-tops binds)
    `(rec ,@(map (lambda (b) `(def (id ,(car b) ,(cadr b) lifted #f) ,(caddr b)))
                 binds)))

  ;;; Funs

  ;; case a0 of I# x0 -> ... I# (1# +# x0 +# ... +# x(k-1)), where as
  ;; holds the k binders a0 ... a(k-1). Serials from base: the case
  ;; binder of a_j is base + 2j, x_j is base + 2j + 1.
  (define (sum-body as base)
    (define (name s j) (string-append s (number->string j)))
    (let* ([k (length as)]
           [bs (map (lambda (j) (i-id (name "b" j) (+ base (* 2 j)))) (iota k))]
           [xs (map (lambda (j) (u-id (name "x" j) (+ base (* 2 j) 1))) (iota k))]
           [sum (fold-left (lambda (acc x) (plus acc (var x))) (int 1) xs)])
      (fold-right (lambda (a b x body)
                    (case-of (var a) b int-t
                      (list (alt-con (types-name "I#") (list x) body))))
                  (ibox sum) as bs xs)))

  ;; The Int binders a<from> ... a<from+k-1>, serial = the number.
  (define (int-params from k)
    (map (lambda (j) (i-id (string-append "a" (number->string j)) j)) (iota-from from k)))

  ;; The n numbers from, from + 1, ..., from + n - 1.
  (define (iota-from from n) (map (lambda (i) (+ from i)) (iota n)))

  ;; addK = \a0 ... a(k-1) -> 1 + a0 + ... + a(k-1).
  (define (add-fun k) (lam (int-params 0 k) (sum-body (int-params 0 k) k))))
