;;; The source of kernels/S2Force.vcore (spike S2, S06.T01a). regen.sh
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; Module S2Force: loops for the forcing and thunk-slot rows. Each
;;; gives n for loopXA n, in three copies A, B, C (Note [Loop copies]
;;; in spikes/chez-pin/micro.ss).
;;;
;;; The forced value is a loop parameter, passed on unchanged. Not a
;;; list element: the list's write-back would replace an evaluated
;;; thunk by its value after one pass.
;;;   Value  x = i1: case x of I# v -> ... (whnf x on a fixnum)
;;;   Evald  x = evOne, an evaluated thunk: the same body
;;;   Cheap  let t = add1 (I# acc) in case t of I# v -> ... (a thunk1
;;;          built and forced per step)
;;;   Fieldwb   b = box1: case b of Box f -> case f of I# v -> ...
;;;             (a lazy field that holds a value: write-back test)
;;;   FieldwbT  t = evOne: let b = Box t in case b of Box f -> ...
;;;             (a fresh Box of an evaluated thunk: the store runs)
;;;   Slot1/3/8 let t = addK x ... in case t of I# v -> ... with x
;;;             the counter and the other args i0: a thunk1, thunk3,
;;;             thunk8 built and forced per step, whose code reads its
;;;             slots.
;;;   check = \n -> the sum of the A loops on n: 8n.
(import (chezscheme) (tests core-src) (s2 decls))

(define (me occ) (main-name "S2Force" occ))

(define copies '("A" "B" "C"))
(define (go-name k copy) (me (string-append "go" k copy)))
(define (loop-name k copy) (me (string-append "loop" k copy)))

;; Value and Evald: \n x acc -> case n of { DEFAULT -> case x of
;;   I# v -> go (n -# 1#) x (acc +# v); 0# -> acc }
(define (go-force k copy)
  (let ([self (go-name k copy)] [n (u-id "n" 0)] [x (i-id "x" 1)] [acc (u-id "acc" 2)])
    (top-rec self (arrs int-u int-t int-u int-u)
      (lam (list n x acc)
        (case-of (var n) (u-id "n1" 3) int-u
          (list (alt-default
                 (case-of (var x) (i-id "x1" 4) int-u
                   (list (alt-con (types-name "I#") (list (u-id "v" 5))
                           (app (gvar self) (minus (var n) (int 1)) (var x)
                                (plus (var acc) (loc "v" 5)))))))
                (alt-int 0 (var acc))))))))

;; Cheap: \n acc -> case n of { DEFAULT -> let t = add1 (I# acc) in
;;   case t of I# v -> go (n -# 1#) v; 0# -> acc }
(define (go-cheap copy)
  (let ([self (go-name "Cheap" copy)] [n (u-id "n" 0)] [acc (u-id "acc" 1)])
    (top-rec self (arrs int-u int-u int-u)
      (lam (list n acc)
        (case-of (var n) (u-id "n1" 2) int-u
          (list (alt-default
                 (let-in (i-id "t" 3) (app (gvar (lib "add1")) (ibox (var acc)))
                   (case-of (loc "t" 3) (i-id "t1" 4) int-u
                     (list (alt-con (types-name "I#") (list (u-id "v" 5))
                             (app (gvar self) (minus (var n) (int 1)) (loc "v" 5)))))))
                (alt-int 0 (var acc))))))))

;; Fieldwb: \n b acc -> case n of { DEFAULT -> case b of Box f ->
;;   case f of I# v -> go (n -# 1#) b (acc +# v); 0# -> acc }
(define (go-fieldwb copy)
  (let ([self (go-name "Fieldwb" copy)] [n (u-id "n" 0)] [b (id "b" 1 box-t 'lifted)]
        [acc (u-id "acc" 2)])
    (top-rec self (arrs int-u box-t int-u int-u)
      (lam (list n b acc)
        (case-of (var n) (u-id "n1" 3) int-u
          (list (alt-default
                 (case-of (var b) (id "b1" 4 box-t 'lifted) int-u
                   (list (alt-con (lib "Box") (list (i-id "f" 5))
                           (case-of (loc "f" 5) (i-id "f1" 6) int-u
                             (list (alt-con (types-name "I#") (list (u-id "v" 7))
                                     (app (gvar self) (minus (var n) (int 1)) (var b)
                                          (plus (var acc) (loc "v" 7))))))))))
                (alt-int 0 (var acc))))))))

;; FieldwbT: \n t acc -> case n of { DEFAULT -> let b = Box t in
;;   case b of Box f -> case f of I# v -> go (n -# 1#) t (acc +# v);
;;   0# -> acc }
(define (go-fieldwbt copy)
  (let ([self (go-name "FieldwbT" copy)] [n (u-id "n" 0)] [t (i-id "t" 1)]
        [acc (u-id "acc" 2)])
    (top-rec self (arrs int-u int-t int-u int-u)
      (lam (list n t acc)
        (case-of (var n) (u-id "n1" 3) int-u
          (list (alt-default
                 (let-in (id "b" 4 box-t 'lifted) (app (gvar (lib "Box")) (var t))
                   (case-of (loc "b" 4) (id "b1" 5 box-t 'lifted) int-u
                     (list (alt-con (lib "Box") (list (i-id "f" 6))
                             (case-of (loc "f" 6) (i-id "f1" 7) int-u
                               (list (alt-con (types-name "I#") (list (u-id "v" 8))
                                       (app (gvar self) (minus (var n) (int 1)) (var t)
                                            (plus (var acc) (loc "v" 8)))))))))))
                (alt-int 0 (var acc))))))))

;; SlotK: \n x a1 ... -> case n of { DEFAULT -> let t = addK x a1 ...
;;   in case t of I# v -> go (n -# 1#) (I# v) a1 ...;
;;   0# -> case x of I# r -> r }
;; k is 1, 3 or 8: the thunk has k free variables. base is the
;; first serial after the params.
(define (go-slot k copy)
  (let* ([self (go-name (string-append "Slot" (number->string k)) copy)]
         [n (u-id "n" 0)]
         [x (i-id "x" 1)]
         [rest (map (lambda (j) (i-id (string-append "a" (number->string j)) (+ 2 j)))
                    (iota (- k 1)))]
         [base (+ 1 k)]
         [fun (lib (string-append "add" (number->string k)))]
         [ty (apply arrs int-u (append (make-list k int-t) (list int-u)))])
    (top-rec self ty
      (lam (cons n (cons x rest))
        (case-of (var n) (u-id "n1" base) int-u
          (list (alt-default
                 (let-in (i-id "t" (+ base 1))
                         (apply app (gvar fun) (var x) (map var rest))
                   (case-of (loc "t" (+ base 1)) (i-id "t1" (+ base 2)) int-u
                     (list (alt-con (types-name "I#") (list (u-id "v" (+ base 3)))
                             (apply app (gvar self) (minus (var n) (int 1))
                                    (ibox (loc "v" (+ base 3))) (map var rest)))))))
                (alt-int 0
                  (case-of (var x) (i-id "x1" (+ base 4)) int-u
                    (list (alt-con (types-name "I#") (list (u-id "r" (+ base 5)))
                            (loc "r" (+ base 5))))))))))))

;; loopKC = \n -> case n of I# m -> case goKC m ARG... of r -> I# r
(define (loop-top k copy args)
  (top-bind (loop-name k copy) (arr int-t int-t)
    (lam (list (i-id "n" 0))
      (case-of (loc "n" 0) (i-id "n1" 1) int-t
        (list (alt-con (types-name "I#") (list (u-id "m" 2))
                (case-of (apply app (gvar (go-name k copy)) (loc "m" 2) args)
                         (u-id "r" 3) int-t
                  (list (alt-default (ibox (loc "r" 3)))))))))))

;; A kernel: its name part, its go top of a copy, and the args of
;; its go after n.
(define-record-type kernel (fields name go args))

(define kernels
  (list (make-kernel "Value" (lambda (c) (go-force "Value" c))
                     (list (gvar (lib "i1")) (int 0)))
        (make-kernel "Evald" (lambda (c) (go-force "Evald" c))
                     (list (gvar (lib "evOne")) (int 0)))
        (make-kernel "Cheap" go-cheap (list (int 0)))
        (make-kernel "Fieldwb" go-fieldwb (list (gvar (lib "box1")) (int 0)))
        (make-kernel "FieldwbT" go-fieldwbt (list (gvar (lib "evOne")) (int 0)))
        (make-kernel "Slot1" (lambda (c) (go-slot 1 c)) (list (gvar (lib "i0"))))
        (make-kernel "Slot3" (lambda (c) (go-slot 3 c)) (make-list 3 (gvar (lib "i0"))))
        (make-kernel "Slot8" (lambda (c) (go-slot 8 c)) (make-list 8 (gvar (lib "i0"))))))

;; check = \n -> case n of I# m -> case goK1A m ... of r1 -> ...
;;   I# (r1 +# ... +# rk)
(define check-top
  (let* ([rs (map (lambda (j) (u-id (string-append "r" (number->string j)) (+ 3 j)))
                  (iota (length kernels)))]
         [sum (fold-left (lambda (acc r) (plus acc (var r))) (var (car rs)) (cdr rs))])
    (top-bind (me "check") (arr int-t int-t)
      (lam (list (i-id "n" 0))
        (case-of (loc "n" 0) (i-id "n1" 1) int-t
          (list (alt-con (types-name "I#") (list (u-id "m" 2))
                  (fold-right
                   (lambda (k r body)
                     (case-of (apply app (gvar (go-name (kernel-name k) "A")) (loc "m" 2)
                                     (kernel-args k))
                              r int-t (list (alt-default body))))
                   (ibox sum) kernels rs))))))))

`((vhc-core 2)
  (header "main" "S2Force" (flags 1 () ()) ((dep "main" "S2Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("+#" "-#" "I#"))
      (list (worker-extid (lib "Box") (arr int-t box-t))
            (vanilla-extid (lib "add1") (arr int-t int-t))
            (vanilla-extid (lib "add3") ints3)
            (vanilla-extid (lib "add8") ints8)
            (vanilla-extid (lib "i0") int-t)
            (vanilla-extid (lib "i1") int-t)
            (vanilla-extid (lib "evOne") int-t)
            (vanilla-extid (lib "box1") box-t))))
  ,@(sorted-extdecls (append ghc-extdecls (list `(extdecl ,box-decl))))
  ,@(apply append
           (map (lambda (k)
                  (append (map (lambda (c) ((kernel-go k) c)) copies)
                          (map (lambda (c) (loop-top (kernel-name k) c (kernel-args k)))
                               copies)))
                kernels))
  ,check-top)
