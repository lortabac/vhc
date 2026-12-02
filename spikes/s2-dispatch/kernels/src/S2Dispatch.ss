;;; The source of kernels/S2Dispatch.vcore (spike S2, S06.T01a).
;;; regen.sh builds it with tools/vcore-build.ss. Edit this, not the
;;; .vcore. Module S2Dispatch: loops that walk a pattern list of S2Lib
;;; and dispatch on each element, and loops that allocate cons.
;;;
;;; Per kernel, three copies A, B, C (Note [Loop copies] in
;;; spikes/chez-pin/micro.ss):
;;;   goKA = \n xs acc -> case n of { DEFAULT -> case xs of
;;;     { [] -> acc; x : rest -> case x of
;;;       { C1 a -> goKA (n -# 1#) rest (acc +# 1#); ...
;;;         Ck a -> goKA (n -# 1#) rest (acc +# k#) } };
;;;     0# -> acc }
;;;   loopKA = \n -> case n of I# m -> case goKA m PAT 0# of r -> I# r
;;; Con j (from 1) adds j. The field a is not used: no write-back here.
;;; The random lists end: their go also takes the head, and [] goes
;;; on from it: goKA n head acc head.
;;; floor has no con alt, only DEFAULT: codegen emits no dispatch, only
;;; the whnf of x.
;;;   allocNA = \n -> a loop that builds a con with N fields per step
;;;     (A2 or Q1) and passes it to S2Lib's keepN: gives n.
;;;   check = \n -> the sum of the A loops on n (compile.ss --check).
(import (chezscheme) (tests core-src) (s2 decls))

(define (me occ) (main-name "S2Dispatch" occ))

;; A dispatch kernel: its name part, the element type, the S2Lib list
;; it walks, whether it dispatches (#f: the floor), and whether the
;; list ends (a random list: restart at the head).
(define-record-type kernel (fields name ty pat dispatch? restart?))

(define kernels
  (list (make-kernel "K2u" t2-t "pat2u" #t #f)
        (make-kernel "K5u" t5-t "pat5u" #t #f)
        (make-kernel "K5f" t5-t "pat5f" #t #f)
        (make-kernel "K5l" t5-t "pat5l" #t #f)
        (make-kernel "K5r" t5-t "pat5r" #t #t)
        (make-kernel "K5rl" t5-t "pat5rl" #t #t)
        (make-kernel "K20u" t20-t "pat20u" #t #f)
        (make-kernel "K20f" t20-t "pat20f" #t #f)
        (make-kernel "K20l" t20-t "pat20l" #t #f)
        (make-kernel "K20r" t20-t "pat20r" #t #t)
        (make-kernel "K20rl" t20-t "pat20rl" #t #t)
        (make-kernel "M5u" m5-t "patM5u" #t #f)
        (make-kernel "floor" t20-t "pat20u" #f #f)))

(define (go-t ty restart?)
  (if restart?
      (arrs int-u (list-t ty) int-u (list-t ty) int-u)
      (arrs int-u (list-t ty) int-u int-u)))

(define (go-name k copy) (me (string-append "go" (kernel-name k) copy)))
(define (loop-name k copy) (me (string-append "loop" (kernel-name k) copy)))

;; The go top of kernel k. Params n xs acc, and head for a restart.
;; Serials in binding order: the params 0..3, then the case binders
;; from b: n1, xs1, x, rest, x1, the field binders.
(define (go-top k copy)
  (define ty (kernel-ty k))
  (define lt (list-t ty))
  (define self (go-name k copy))
  (define restart? (kernel-restart? k))
  (define b (if restart? 4 3))
  (define head (if restart? (list (loc "head" 3)) '()))
  (define (next w)
    (apply app (gvar self) (minus (loc "n" 0) (int 1)) (loc "rest" (+ b 3))
           (plus (loc "acc" 2) (int w)) head))
  (define alts
    (if (kernel-dispatch? k)
        ;; Nullary cons have no field binder.
        (let* ([cs (cons-of-type ty)]
               [skip (- (length cs) (field-count ty))])
          (map (lambda (c j)
                 (alt-con (lib c)
                          (if (nullary? c) '() (list (i-id "a" (+ b 5 (- j skip)))))
                          (next (+ j 1))))
               cs (iota (length cs))))
        (list (alt-default (next 1)))))
  (define nil-rhs
    (if restart?
        (app (gvar self) (loc "n" 0) (loc "head" 3) (loc "acc" 2) (loc "head" 3))
        (loc "acc" 2)))
  (top-rec self (go-t ty restart?)
    (lam (append (list (u-id "n" 0) (id "xs" 1 lt 'lifted) (u-id "acc" 2))
                 (if restart? (list (id "head" 3 lt 'lifted)) '()))
      (case-of (loc "n" 0) (u-id "n1" b) int-u
        (list (alt-default
               (case-of (loc "xs" 1) (id "xs1" (+ b 1) lt 'lifted) int-u
                 (list (alt-con (types-name "[]") '() nil-rhs)
                       (alt-con (types-name ":")
                                (list (id "x" (+ b 2) ty 'lifted)
                                      (id "rest" (+ b 3) lt 'lifted))
                         (case-of (loc "x" (+ b 2)) (id "x1" (+ b 4) ty 'lifted) int-u
                                  alts)))))
              (alt-int 0 (loc "acc" 2)))))))

;; The args of goK after n: the list, 0#, and the list again for a
;; restart.
(define (go-args k)
  (let ([pat (gvar (lib (kernel-pat k)))])
    (if (kernel-restart? k) (list pat (int 0) pat) (list pat (int 0)))))

;; loopNC = \n -> case n of I# m -> case GO m ARGS of r -> I# r
(define (loop-top name go args)
  (top-bind name (arr int-t int-t)
    (lam (list (i-id "n" 0))
      (case-of (loc "n" 0) (i-id "n1" 1) int-t
        (list (alt-con (types-name "I#") (list (u-id "m" 2))
                (case-of (apply app (gvar go) (loc "m" 2) args)
                         (u-id "r" 3) int-t
                  (list (alt-default (ibox (loc "r" 3)))))))))))

;;; Alloc loops

;; An alloc kernel: its name part, the con, its field count, the
;; keep fun of S2Lib.
(define-record-type alloc (fields name con nfields keep))

(define allocs
  (list (make-alloc "Alloc1" "A2" 1 "keep1")
        (make-alloc "Alloc2" "Q1" 2 "keep2")))

;; goAllocNC = \n acc -> case n of { DEFAULT -> let c = CON (I# n) ...
;;   in case keepN c of r -> goAllocNC (n -# 1#) (acc +# r); 0# -> acc }
(define (alloc-go a copy)
  (define self (me (string-append "go" (alloc-name a) copy)))
  (define ty (if (= (alloc-nfields a) 1) t2-t p2-t))
  (top-rec self (arrs int-u int-u int-u)
    (lam (list (u-id "n" 0) (u-id "acc" 1))
      (case-of (loc "n" 0) (u-id "n1" 2) int-u
        (list (alt-default
               (let-in (id "c" 3 ty 'lifted)
                       (apply app (gvar (lib (alloc-con a)))
                              (make-list (alloc-nfields a) (ibox (loc "n" 0))))
                 (case-of (app (gvar (lib (alloc-keep a))) (loc "c" 3)) (u-id "r" 4) int-u
                   (list (alt-default
                          (app (gvar self) (minus (loc "n" 0) (int 1))
                               (plus (loc "acc" 1) (loc "r" 4))))))))
              (alt-int 0 (loc "acc" 1)))))))

(define (alloc-go-name a copy) (me (string-append "go" (alloc-name a) copy)))
(define (alloc-loop-name a copy) (me (string-append "loop" (alloc-name a) copy)))

;;; check

;; check = \n -> case n of I# m -> case GO1 m ARGS1 of r1 -> ...
;;   I# (r1 +# ... +# rk), over the A copies of every loop.
(define check-top
  (let* ([calls (append (map (lambda (k) (cons (go-name k "A") (go-args k))) kernels)
                        (map (lambda (a) (cons (alloc-go-name a "A") (list (int 0))))
                             allocs))]
         [rs (map (lambda (j) (u-id (string-append "r" (number->string j)) (+ 3 j)))
                  (iota (length calls)))]
         [sum (fold-left (lambda (acc r) (plus acc (var r))) (var (car rs)) (cdr rs))])
    (top-bind (me "check") (arr int-t int-t)
      (lam (list (i-id "n" 0))
        (case-of (loc "n" 0) (i-id "n1" 1) int-t
          (list (alt-con (types-name "I#") (list (u-id "m" 2))
                  (fold-right
                   (lambda (c r body)
                     (case-of (apply app (gvar (car c)) (loc "m" 2) (cdr c))
                              r int-t (list (alt-default body))))
                   (ibox sum) calls rs))))))))

(define copies '("A" "B" "C"))

`((vhc-core 2)
  (header "main" "S2Dispatch" (flags 1 () ()) ((dep "main" "S2Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("+#" "-#" "I#" ":" "[]"))
      (list (worker-extid (lib "A2") (arr int-t t2-t))
            (worker-extid (lib "Q1") (arrs int-t int-t p2-t))
            (vanilla-extid (lib "keep1") (arr t2-t int-u))
            (vanilla-extid (lib "keep2") (arr p2-t int-u)))
      (map (lambda (k) (vanilla-extid (lib (kernel-pat k)) (list-t (kernel-ty k))))
           (filter kernel-dispatch? kernels))))
  ,@(sorted-extdecls (append ghc-extdecls (map (lambda (d) `(extdecl ,d)) lib-decls)))
  ,@(apply append
           (map (lambda (k)
                  (append (map (lambda (c) (go-top k c)) copies)
                          (map (lambda (c)
                                 (loop-top (loop-name k c) (go-name k c) (go-args k)))
                               copies)))
                kernels))
  ,@(apply append
           (map (lambda (a)
                  (append (map (lambda (c) (alloc-go a c)) copies)
                          (map (lambda (c)
                                 (loop-top (alloc-loop-name a c) (alloc-go-name a c)
                                           (list (int 0))))
                               copies)))
                allocs))
  ,check-top)
