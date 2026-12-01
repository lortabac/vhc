;;; The source of kernels/S2Calls.vcore (spike S2, S06.T01b). regen.sh
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; Module S2Calls: loops that call funs of S2Lib in the ways the
;;; calls, linkage, pap and alias rows measure.
;;;
;;; Per kernel, three copies A, B, C (Note [Loop copies] in
;;; spikes/chez-pin/micro.ss):
;;;   goKA = \n [f] acc -> case n of { DEFAULT -> STEP; 0# -> acc }
;;;   loopKA = \n -> case n of I# m -> case goKA m [F] 0# of r -> I# r
;;; f is a fun param (F, a fun of S2Lib, comes from loopKA): a call of
;;; f is an unknown call, eval + applyN. STEP ends in
;;; case E of I# v -> goKA (n -# 1#) [f] v.
;;;   Ap1    f = add1:  f (I# acc)                  apply1, exact
;;;   Ap1d   add1 (I# acc)                          known call
;;;   Ap1u   f = add2:  case f (I# acc) of g -> g (I# n)
;;;                                                 apply1 gives a pap
;;;   Ap1w   f = add9:  case f (I# acc) of g -> g (I# n) i0 ... i0
;;;                                                 a wrapper pap
;;;   Ap2    f = add2:  f (I# acc) (I# n)           apply2, exact
;;;   Ap2d   add2 (I# acc) (I# n)                   known call
;;;   Ap2o   f = mk1, the same body                 apply2, f arity 1
;;;   Ap3    f = add3:  f (I# acc) (I# n) i0
;;;   Ap4    f = add4:  f (I# acc) (I# n) i0 i0
;;;   Apf    f = add5:  f (I# acc) (I# n) i0 i0 i0  apply-fn, exact
;;;   Apfd   add5 (I# acc) (I# n) i0 i0 i0          known call
;;;   Apfo   f = mk3, the same body as Apf          apply-fn, arity 3
;;;   Apfu   f = add8:  case f (I# acc) (I# n) i0 i0 i0 of g ->
;;;                     g i0 i0 i0                  apply-fn gives a pap
;;;   Link   case addc (I# acc) (I# n) of I# v -> addc (I# v) (I# n):
;;;          two calls of S2Lib's addc through its top-level variable
;;;   PapI   let h = add2 (I# n) in twice h (I# acc): a pap of an
;;;          imported fun, a thunk today
;;;   PapO   the same with add2own, an own fun: a pap value
;;;   PapM   let h = add2 (I# n) in sumAcc (mapI h xs3) 0#, added to acc
;;;   Alias  inc (I# acc), inc = add1 a top here (a CAF)
;;;   AliasP plusOne acc, plusOne = (+#) 1# a top here
;;;   check = \n -> the sum of the A loops on n (compile.ss --check).
;;; Every step adds c + d*n to acc (bench.ss has c and d), except Link.
(import (chezscheme) (tests core-src) (s2 decls))

(define (me occ) (main-name "S2Calls" occ))

(define copies '("A" "B" "C"))
(define (go-name k copy) (me (string-append "go" k copy)))
(define (loop-name k copy) (me (string-append "loop" k copy)))

(define (zeros k) (make-list k (gvar (lib "i0"))))

;; A kernel:
;;   name  its name part (goNAME, loopNAME)
;;   fty   the type of its fun param, #f if none
;;   fval  the S2Lib fun the loop passes for that param
;;   step  (step n f acc next s) gives the DEFAULT arm. n, f and acc
;;         are the vars. next takes the new acc (an Int# expr) and
;;         gives the tail call. s is the first free serial.
(define-record-type kernel (fields name fty fval step))

;; case e of r { I# v -> next v }, r and v at serials s, s + 1.
(define (finish e s next)
  (case-of e (i-id "r" s) int-u
    (list (alt-con (types-name "I#") (list (u-id "v" (+ s 1)))
            (next (loc "v" (+ s 1)))))))

;; Serials: n 0, f 1 (if any), then acc, the case binder of n, and
;; the step.
(define (go-top k copy)
  (let* ([self (go-name (kernel-name k) copy)]
         [fty (kernel-fty k)]
         [n (u-id "n" 0)]
         [f (and fty (id "f" 1 fty 'lifted))]
         [a (if fty 2 1)]
         [acc (u-id "acc" a)]
         [fs (if f (list f) '())]
         [next (lambda (new-acc) (apply app (gvar self) (minus (var n) (int 1))
                                        (append (map var fs) (list new-acc))))])
    (top-rec self (apply arrs int-u (append (if fty (list fty) '()) (list int-u int-u)))
      (lam (append (list n) fs (list acc))
        (case-of (var n) (u-id "n1" (+ a 1)) int-u
          (list (alt-default
                 ((kernel-step k) (var n) (and f (var f)) (var acc) next (+ a 2)))
                (alt-int 0 (var acc))))))))

;; loopKC = \n -> case n of I# m -> case goKC m [F] 0# of r -> I# r
(define (loop-top k copy)
  (top-bind (loop-name (kernel-name k) copy) (arr int-t int-t)
    (lam (list (i-id "n" 0))
      (case-of (loc "n" 0) (i-id "n1" 1) int-t
        (list (alt-con (types-name "I#") (list (u-id "m" 2))
                (case-of (go-call k copy "m" 2) (u-id "r" 3) int-t
                  (list (alt-default (ibox (loc "r" 3)))))))))))

;; goKC m [F] 0#. occ and serial name the var m.
(define (go-call k copy occ serial)
  (apply app (gvar (go-name (kernel-name k) copy)) (loc occ serial)
         (append (if (kernel-fty k) (list (gvar (lib (kernel-fval k)))) '())
                 (list (int 0)))))

;; A step that calls fun (an expr) with (I# acc) (I# n) and more.
(define (call-step k-args)
  (lambda (fun)
    (lambda (n f acc next s)
      (finish (apply app (fun f) (ibox acc) (k-args n)) s next))))

(define (unknown f) f)
(define (known occ) (lambda (f) (gvar (lib occ))))

;; f (I# acc) [args], then the result g (a fun of gty) applied to more.
(define (under-step first-args gty more-args)
  (lambda (n f acc next s)
    (let ([g (id "g" s gty 'lifted)])
      (case-of (apply app f (ibox acc) (first-args n)) g int-u
        (list (alt-default
               (finish (apply app (var g) (more-args n)) (+ s 1) next)))))))

(define (link-step n f acc next s)
  (let ([addc (lambda (a) (app (gvar (lib "addc")) (ibox a) (ibox n)))])
    (finish (addc acc) s
            (lambda (v) (finish (addc v) (+ s 2) next)))))

;; let h = FUN (I# n) in BODY h: FUN is an occ of S2Lib or of here.
(define (pap-let fun n s body)
  (let ([h (id "h" s (arr int-t int-t) 'lifted)])
    (let-in h (app (gvar fun) (ibox n)) (body (var h)))))

(define (pap-step fun)
  (lambda (n f acc next s)
    (pap-let fun n s
             (lambda (h) (finish (app (gvar (lib "twice")) h (ibox acc)) (+ s 1) next)))))

(define (map-step n f acc next s)
  (pap-let (lib "add2") n s
           (lambda (h)
             (case-of (app (gvar (lib "sumAcc"))
                           (app (gvar (lib "mapI")) h (gvar (lib "xs3")))
                           (int 0))
                      (u-id "r" (+ s 1)) int-u
               (list (alt-default (next (plus acc (loc "r" (+ s 1))))))))))

(define (alias-step n f acc next s)
  (finish (app (gvar (me "inc")) (ibox acc)) s next))

(define (prim-alias-step n f acc next s)
  (case-of (app (gvar (me "plusOne")) acc) (u-id "r" s) int-u
    (list (alt-default (next (loc "r" s))))))

(define (n-and k) (lambda (n) (cons (ibox n) (zeros k))))

(define kernels
  (list (make-kernel "Ap1" (ints 1) "add1" ((call-step (lambda (n) '())) unknown))
        (make-kernel "Ap1d" #f #f ((call-step (lambda (n) '())) (known "add1")))
        (make-kernel "Ap1u" (ints 2) "add2"
                     (under-step (lambda (n) '()) (ints 1) (n-and 0)))
        (make-kernel "Ap1w" (ints 9) "add9"
                     (under-step (lambda (n) '()) (ints 8) (n-and 7)))
        (make-kernel "Ap2" (ints 2) "add2" ((call-step (n-and 0)) unknown))
        (make-kernel "Ap2d" #f #f ((call-step (n-and 0)) (known "add2")))
        (make-kernel "Ap2o" (ints 2) "mk1" ((call-step (n-and 0)) unknown))
        (make-kernel "Ap3" (ints 3) "add3" ((call-step (n-and 1)) unknown))
        (make-kernel "Ap4" (ints 4) "add4" ((call-step (n-and 2)) unknown))
        (make-kernel "Apf" (ints 5) "add5" ((call-step (n-and 3)) unknown))
        (make-kernel "Apfd" #f #f ((call-step (n-and 3)) (known "add5")))
        (make-kernel "Apfo" (ints 5) "mk3" ((call-step (n-and 3)) unknown))
        (make-kernel "Apfu" (ints 8) "add8"
                     (under-step (n-and 3) (ints 3) (lambda (n) (zeros 3))))
        (make-kernel "Link" #f #f link-step)
        (make-kernel "PapI" #f #f (pap-step (lib "add2")))
        (make-kernel "PapO" #f #f (pap-step (me "add2own")))
        (make-kernel "PapM" #f #f map-step)
        (make-kernel "Alias" #f #f alias-step)
        (make-kernel "AliasP" #f #f prim-alias-step)))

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
                     (case-of (go-call k "A" "m" 2) r int-t (list (alt-default body))))
                   (ibox sum) kernels rs))))))))

(define lib-funs
  '(("add1" . 1) ("add2" . 2) ("add3" . 3) ("add4" . 4) ("add5" . 5) ("add8" . 8)
    ("add9" . 9) ("mk1" . 2) ("mk3" . 5) ("addc" . 2)))

`((vhc-core 2)
  (header "main" "S2Calls" (flags 1 () ()) ((dep "main" "S2Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("+#" "-#" "I#"))
      (map (lambda (p) (vanilla-extid (lib (car p)) (ints (cdr p)))) lib-funs)
      (list (vanilla-extid (lib "twice") (arrs (arr int-t int-t) int-t int-t))
            (vanilla-extid (lib "mapI")
                           (arrs (arr int-t int-t) (list-t int-t) (list-t int-t)))
            (vanilla-extid (lib "sumAcc") (arrs (list-t int-t) int-u int-u))
            (vanilla-extid (lib "xs3") (list-t int-t))
            (vanilla-extid (lib "i0") int-t))))
  ,@(sorted-extdecls ghc-extdecls)
  ;; add2own = \a0 a1 -> 1 + a0 + a1, as S2Lib's add2
  ,(top-bind (me "add2own") (ints 2) (add-fun 2))
  ;; inc = add1: an alias top, a CAF (D216)
  ,(top-bind (me "inc") (ints 1) (gvar (lib "add1")))
  ;; plusOne = (+#) 1#
  ,(top-bind (me "plusOne") (arr int-u int-u) (prim "+#" (int 1)))
  ,@(apply append
           (map (lambda (k)
                  (append (map (lambda (c) (go-top k c)) copies)
                          (map (lambda (c) (loop-top k c)) copies)))
                kernels))
  ,check-top)
