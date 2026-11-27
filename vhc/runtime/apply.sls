;;; eval/apply: calls of unknown functions, and PAPs (spec §8.5,
;;; docs/runtime.md).
;;;
;;; (applyN f a1 ... aN), N = 1...4, and (apply-fn f a ...) apply the
;;; function value f to the arguments. f is a Chez procedure in WHNF:
;;; lowering writes the eval out (D123), so apply never forces f.
;;;   exact  the mask has bit N: the call, in tail position.
;;;   fewer  a PAP: a procedure whose mask is exactly 2^(arity - N).
;;;          Calling it with the rest calls f with all the arguments.
;;;   more   f is called with its arity's worth. The result (WHNF,
;;;          D123) is applied to the rest the same way. No force.
;;; A dummy argument (D29) counts like any other.
;;;
;;; f not a procedure is an error (a thunk gets its own message): a
;;; compiler bug, not a Haskell exception. So are arity 0 (mask 1),
;;; mask 0, a rest lambda off the fast path, and apply-fn with no
;;; args.
;;;
;;; A PAP is a plain lambda from the table below when it captures up
;;; to 4 arguments and f has up to 8 parameters. Else an arity wrapper
;;; procedure around a rest lambda: slower, rare. Both are procedures
;;; with an exact mask. A PAP of a PAP is a nested closure (GHC
;;; flattens it, we don't). Codegen builds PAPs of known functions as
;;; lambdas itself: the runtime builds them only for unknown calls.
;;;
;;; The only variant-dependent thing is arity-mask from prims, so the
;;; source is the same in both variants.
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; checker-only STYLE rules, and does:
;;; - procedure? and the bit procedures, which have no checker type;
;;; - apply on a list that is not a rest parameter (apply-list);
;;; - a value that is a procedure or not (f): that's the test.
;;; It also uses fixnum? and fxbit-set? in the fast path of applyN
;;; (STYLE allows fx ops in a hot spot): it is the path of every
;;; unknown call.
;;; The PAP table is written out, not made by a macro (STYLE: no new
;;; macros).
(library (vhc runtime apply)
  (export apply1 apply2 apply3 apply4 apply-fn)
  (import (chezscheme) (vhc runtime prims) (vhc runtime thunk))

  #| Note [One-bit masks]

  A Haskell function value has one arity, so its mask has one bit:
  generated lambdas, the table's PAPs and the wrapper PAPs all do. The
  slow paths read the arity as (bitwise-first-bit-set m).

  The fast path tests (fxbit-set? m N) only when m is a fixnum. A
  fixnum has 61 bits here (most-positive-fixnum is 2^60 - 1), so a
  lambda with 60 or more parameters has a bignum mask, and fxbit-set?
  would raise on it. The slow paths use bitwise-bit-set?, which takes
  bignums.

  A mask with several bits (a case-lambda) is not a function value.
  If it has bit N the call goes through. Else it is treated as its
  smallest arity. Codegen never makes one.

  A rest lambda has a negative mask: an error in the slow path. It
  can still pass the fast path when bit N is set. Not a function
  value either.

  An arity wrapper procedure keeps its mask in the closure. Prims'
  arity-mask reads it in both variants.
  |#

  ;;; Errors

  ;; f reached apply and is not a procedure. Out of line.
  (define (not-a-function who f)
    (if (thunk? f)
        (error who "a thunk reached apply: lowering must eval the function" f)
        (error who "not a function" f)))

  ;; The arity of f, from its mask m (Note [One-bit masks]).
  (define (function-arity who f m)
    (let ([a (bitwise-first-bit-set m)])
      (if (and (> a 0) (> m 0))
          a
          (error who "not a Haskell function value" f m))))

  ;;; PAPs

  ;; A PAP of f with the argument a1 and r arguments left.
  (define (pap1 f a1 r)
    (case r
      [(1) (lambda (b1) (f a1 b1))]
      [(2) (lambda (b1 b2) (f a1 b1 b2))]
      [(3) (lambda (b1 b2 b3) (f a1 b1 b2 b3))]
      [(4) (lambda (b1 b2 b3 b4) (f a1 b1 b2 b3 b4))]
      [(5) (lambda (b1 b2 b3 b4 b5) (f a1 b1 b2 b3 b4 b5))]
      [(6) (lambda (b1 b2 b3 b4 b5 b6) (f a1 b1 b2 b3 b4 b5 b6))]
      [(7) (lambda (b1 b2 b3 b4 b5 b6 b7) (f a1 b1 b2 b3 b4 b5 b6 b7))]
      [else (pap-rest f (list a1) r)]))

  ;; The same with a1 a2.
  (define (pap2 f a1 a2 r)
    (case r
      [(1) (lambda (b1) (f a1 a2 b1))]
      [(2) (lambda (b1 b2) (f a1 a2 b1 b2))]
      [(3) (lambda (b1 b2 b3) (f a1 a2 b1 b2 b3))]
      [(4) (lambda (b1 b2 b3 b4) (f a1 a2 b1 b2 b3 b4))]
      [(5) (lambda (b1 b2 b3 b4 b5) (f a1 a2 b1 b2 b3 b4 b5))]
      [(6) (lambda (b1 b2 b3 b4 b5 b6) (f a1 a2 b1 b2 b3 b4 b5 b6))]
      [else (pap-rest f (list a1 a2) r)]))

  ;; The same with a1 a2 a3.
  (define (pap3 f a1 a2 a3 r)
    (case r
      [(1) (lambda (b1) (f a1 a2 a3 b1))]
      [(2) (lambda (b1 b2) (f a1 a2 a3 b1 b2))]
      [(3) (lambda (b1 b2 b3) (f a1 a2 a3 b1 b2 b3))]
      [(4) (lambda (b1 b2 b3 b4) (f a1 a2 a3 b1 b2 b3 b4))]
      [(5) (lambda (b1 b2 b3 b4 b5) (f a1 a2 a3 b1 b2 b3 b4 b5))]
      [else (pap-rest f (list a1 a2 a3) r)]))

  ;; The same with a1 a2 a3 a4.
  (define (pap4 f a1 a2 a3 a4 r)
    (case r
      [(1) (lambda (b1) (f a1 a2 a3 a4 b1))]
      [(2) (lambda (b1 b2) (f a1 a2 a3 a4 b1 b2))]
      [(3) (lambda (b1 b2 b3) (f a1 a2 a3 a4 b1 b2 b3))]
      [(4) (lambda (b1 b2 b3 b4) (f a1 a2 a3 a4 b1 b2 b3 b4))]
      [else (pap-rest f (list a1 a2 a3 a4) r)]))

  ;; A PAP of f with the list args and r arguments left, off the
  ;; table: an arity wrapper with mask 2^r around a rest lambda. A
  ;; plain rest lambda would have mask -1.
  (define (pap-rest f args r)
    (let ([rest-pap (lambda more (apply-list f (append args more)))])
      (make-arity-wrapper-procedure rest-pap
                                    (bitwise-arithmetic-shift-left 1 r)
                                    #f)))

  ;; A PAP of f with the list args and r arguments left.
  (define (make-pap f args r)
    (case (length args)
      [(1) (pap1 f (car args) r)]
      [(2) (pap2 f (car args) (cadr args) r)]
      [(3) (pap3 f (car args) (cadr args) (caddr args) r)]
      [(4) (pap4 f (car args) (cadr args) (caddr args) (cadddr args) r)]
      [else (pap-rest f args r)]))

  ;;; The general entry

  ;; Applies f to the list args.
  (define (apply-list f args)
    (if (procedure? f)
        (let ([m (arity-mask f)] [n (length args)])
          (cond
            [(bitwise-bit-set? m n) (apply f args)]
            [else
             (let ([a (function-arity 'apply-fn f m)])
               (if (< a n)
                   (apply-list (apply f (list-head args a))
                               (list-tail args a))
                   (make-pap f args (- a n))))]))
        (not-a-function 'apply-fn f)))

  ;; Applies f to args. For calls with 5 or more arguments. No args
  ;; is an error: codegen never applies to nothing.
  (define (apply-fn f . args)
    (if (null? args)
        (error 'apply-fn "no arguments" f)
        (apply-list f args)))

  ;;; The fixed entries

  ;; The slow paths: m has no fixnum bit N. In each, a can't be N.

  (define (apply1-slow f m x1)
    (if (bitwise-bit-set? m 1)
        (f x1)
        (pap1 f x1 (- (function-arity 'apply1 f m) 1))))

  (define (apply2-slow f m x1 x2)
    (if (bitwise-bit-set? m 2)
        (f x1 x2)
        (let ([a (function-arity 'apply2 f m)])
          (case a
            [(1) (apply1 (f x1) x2)]
            [else (pap2 f x1 x2 (- a 2))]))))

  (define (apply3-slow f m x1 x2 x3)
    (if (bitwise-bit-set? m 3)
        (f x1 x2 x3)
        (let ([a (function-arity 'apply3 f m)])
          (case a
            [(1) (apply2 (f x1) x2 x3)]
            [(2) (apply1 (f x1 x2) x3)]
            [else (pap3 f x1 x2 x3 (- a 3))]))))

  (define (apply4-slow f m x1 x2 x3 x4)
    (if (bitwise-bit-set? m 4)
        (f x1 x2 x3 x4)
        (let ([a (function-arity 'apply4 f m)])
          (case a
            [(1) (apply3 (f x1) x2 x3 x4)]
            [(2) (apply2 (f x1 x2) x3 x4)]
            [(3) (apply1 (f x1 x2 x3) x4)]
            [else (pap4 f x1 x2 x3 x4 (- a 4))]))))

  ;; Applies f to x1. The fast path is the exact call.
  (define (apply1 f x1)
    (if (procedure? f)
        (let ([m (arity-mask f)])
          (if (and (fixnum? m) (fxbit-set? m 1))
              (f x1)
              (apply1-slow f m x1)))
        (not-a-function 'apply1 f)))

  ;; The same with x1 x2.
  (define (apply2 f x1 x2)
    (if (procedure? f)
        (let ([m (arity-mask f)])
          (if (and (fixnum? m) (fxbit-set? m 2))
              (f x1 x2)
              (apply2-slow f m x1 x2)))
        (not-a-function 'apply2 f)))

  ;; The same with x1 x2 x3.
  (define (apply3 f x1 x2 x3)
    (if (procedure? f)
        (let ([m (arity-mask f)])
          (if (and (fixnum? m) (fxbit-set? m 3))
              (f x1 x2 x3)
              (apply3-slow f m x1 x2 x3)))
        (not-a-function 'apply3 f)))

  ;; The same with x1 x2 x3 x4.
  (define (apply4 f x1 x2 x3 x4)
    (if (procedure? f)
        (let ([m (arity-mask f)])
          (if (and (fixnum? m) (fxbit-set? m 4))
              (f x1 x2 x3 x4)
              (apply4-slow f m x1 x2 x3 x4)))
        (not-a-function 'apply4 f))))
