;;; Tests for (vhc runtime apply). An rt- test: make test runs it
;;; against both variants (only prims' arity-mask differs, so both
;;; must give the same results).
(import (chezscheme) (tests harness) (only (tests unit-util) contains?)
        (vhc runtime prims) (vhc runtime thunk) (vhc runtime apply))

(printf "prims-variant: ~a\n" prims-variant)

;;; Exports

(define (sort-symbols xs)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
             xs))

(define exports (environment-symbols (environment '(vhc runtime apply))))

;; The list is a contract: codegen (S04) emits these names.
(check-equal! "exports"
              (sort-symbols '(apply1 apply2 apply3 apply4 apply-fn))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

(check-equal! "no export is a keyword" '()
              (filter (lambda (x)
                        (guard (e [else #t])
                          (eval x (environment '(vhc runtime apply)))
                          #f))
                      exports))

;;; Helpers

;; The parameter names x0 ... x(n-1).
(define (params n)
  (map (lambda (i) (string->symbol (format "x~a" i))) (iota n)))

;; A lambda of n parameters that gives the list of its arguments. Its
;; calls are counted in box b.
(define (list-fn n b)
  ((eval `(lambda (b)
            (lambda ,(params n)
              (set-box! b (+ (unbox b) 1))
              (list ,@(params n)))))
   b))

;; Applies f to the list args with applyN, N = (length args) <= 4,
;; else with apply-fn.
(define (apply-n f args)
  (case (length args)
    [(1) (apply1 f (car args))]
    [(2) (apply2 f (car args) (cadr args))]
    [(3) (apply3 f (car args) (cadr args) (caddr args))]
    [(4) (apply4 f (car args) (cadr args) (caddr args) (cadddr args))]
    [else (apply apply-fn f args)]))

;; The list from..(to-1).
(define (range from to)
  (map (lambda (i) (+ from i)) (iota (- to from))))

;; What the call (thunk) raises, or #f if it returns.
(define (raised thunk)
  (call/cc
   (lambda (k)
     (with-exception-handler
      (lambda (c) (k c))
      (lambda () (thunk) #f)))))

;; Does (thunk) raise an error whose message holds sub?
(define (error-with? thunk sub)
  (let ([c (raised thunk)])
    (and c (message-condition? c) (contains? (condition-message c) sub))))

;;; Exact

(for-each
 (lambda (n)
   (let* ([b (box 0)] [f (list-fn n b)] [args (range 0 n)])
     (check-equal! (format "exact ~a: result" n) args (apply-n f args))
     (check-equal! (format "exact ~a: one call" n) 1 (unbox b))))
 '(1 2 3 4))

(for-each
 (lambda (n)
   (let* ([b (box 0)] [f (list-fn n b)] [args (range 0 n)])
     (check-equal! (format "exact apply-fn ~a: result" n) args
                   (apply apply-fn f args))
     (check-equal! (format "exact apply-fn ~a: one call" n) 1 (unbox b))))
 '(1 4 5 9))

;;; Under: every table clause, and the wrapper beyond

;; Applies f to the list args with apply-fn, whatever the count.
(define (apply-fn-list f args) (apply apply-fn f args))

;; Applies f (arity a) to n args with first (apply-n or
;; apply-fn-list), then the PAP to the rest with apply-n.
(define (check-under! name first a n)
  (let* ([b (box 0)] [f (list-fn a b)] [pap (first f (range 0 n))]
         [r (- a n)] [mask (expt 2 r)])
    (check-equal! (format "~a: no call yet" name) 0 (unbox b))
    (check! (format "~a: a procedure" name) (procedure? pap))
    (check-equal! (format "~a: arity-mask" name) mask (arity-mask pap))
    (check-equal! (format "~a: procedure-arity-mask" name) mask
                  (procedure-arity-mask pap))
    (check-equal! (format "~a: wrapper only off the table" name)
                  (or (> n 4) (> a 8))
                  (wrapper-procedure? pap))
    (check-equal! (format "~a: result" name) (range 0 a)
                  (apply-n pap (range n a)))
    (check-equal! (format "~a: one call" name) 1 (unbox b))))

(for-each
 (lambda (n)
   (for-each
    (lambda (a)
      (check-under! (format "under ~a of ~a" n a) apply-n a n)
      (check-under! (format "under apply-fn ~a of ~a" n a) apply-fn-list a n))
    (range (+ n 1) 9)))
 '(1 2 3 4))

;; apply-fn with 5 args: off the table.
(check-under! "under 5 of 7" apply-n 7 5)

;; n + r > 8 with n <= 4: off the table too.
(check-under! "under 1 of 9" apply-n 9 1)
(check-under! "under 4 of 10" apply-n 10 4)

;; A wrapper PAP with 2 left, given 1: a table PAP of the wrapper.
(let* ([b (box 0)] [f (list-fn 7 b)] [w (apply apply-fn f (range 0 5))]
       [p (apply1 w 5)])
  (check! "wrapper given less: wrapper" (wrapper-procedure? w))
  (check-equal! "wrapper given less: a PAP of arity 1" 2 (arity-mask p))
  (check-equal! "wrapper given less: no call yet" 0 (unbox b))
  (check-equal! "wrapper given less: result" (range 0 7) (apply1 p 6)))

;; Called directly with a wrong count, a wrapper PAP is an error
;; (Chez checks its mask).
(let ([w (apply apply-fn (list-fn 7 (box 0)) (range 0 5))])
  (check-error! "wrapper: wrong count called directly" (lambda () (w 1))))

;;; Nested PAPs

(let* ([b (box 0)] [f3 (list-fn 3 b)])
  (check-equal! "nested: one by one" '(1 2 3)
                (apply1 (apply1 (apply1 f3 1) 2) 3))
  (check-equal! "nested: one call" 1 (unbox b)))

;; A PAP of a PAP via apply2 on a 5-ary.
(let* ([b (box 0)] [f5 (list-fn 5 b)] [p (apply2 (apply1 f5 1) 2 3)])
  (check-equal! "pap of pap: mask" 4 (arity-mask p))
  (check-equal! "pap of pap: result" '(1 2 3 4 5) (apply2 p 4 5))
  (check-equal! "pap of pap: one call" 1 (unbox b)))

;; A PAP of a wrapper PAP.
(let* ([b (box 0)] [f9 (list-fn 9 b)] [w (apply1 f9 0)] [p (apply3 w 1 2 3)])
  (check! "pap of wrapper: the inner is a wrapper" (wrapper-procedure? w))
  (check-equal! "pap of wrapper: mask" 32 (arity-mask p))
  (check-equal! "pap of wrapper: result" (range 0 9) (apply-n p (range 4 9)))
  (check-equal! "pap of wrapper: one call" 1 (unbox b)))

;;; Over

;; A function that counts its calls in box b, checks it gets n args,
;; and gives (k args).
(define (counted n b k)
  (let ([f (list-fn n b)])
    (lambda args
      (unless (= (length args) n) (error 'counted "wrong count" n args))
      (k (apply f args)))))

;; (counted ...) has a rest mask: wrap it to arity n. The calls through
;; apply must still give exactly n args.
(define (wrapped-counted n b k)
  (make-arity-wrapper-procedure (counted n b k) (expt 2 n) #f))

;; apply2 on arity 1 returning a function.
(let* ([b1 (box 0)] [b2 (box 0)]
       [g (wrapped-counted 1 b2 (lambda (xs) xs))]
       [f (wrapped-counted 1 b1 (lambda (xs) g))])
  (check-equal! "over 2 on 1: result" '(y) (apply2 f 'x 'y))
  (check-equal! "over 2 on 1: f once" 1 (unbox b1))
  (check-equal! "over 2 on 1: g once" 1 (unbox b2)))

;; apply3 and apply4 on each smaller arity: the result gets the rest.
(for-each
 (lambda (n)
   (for-each
    (lambda (a)
      (let* ([b1 (box 0)] [b2 (box 0)]
             [g (wrapped-counted (- n a) b2 (lambda (xs) xs))]
             [f (wrapped-counted a b1 (lambda (xs) g))]
             [name (format "over ~a on ~a" n a)])
        (check-equal! (format "~a: result" name) (range a n)
                      (apply-n f (range 0 n)))
        (check-equal! (format "~a: f once" name) 1 (unbox b1))
        (check-equal! (format "~a: g once" name) 1 (unbox b2))))
    (range 1 n)))
 '(3 4))

;; apply-fn with 7 args: arity 2, then 3, then 2.
(let* ([b1 (box 0)] [b2 (box 0)] [b3 (box 0)]
       [h (wrapped-counted 2 b3 (lambda (xs) xs))]
       [g (wrapped-counted 3 b2 (lambda (xs) h))]
       [f (wrapped-counted 2 b1 (lambda (xs) g))])
  (check-equal! "over chain: result" '(5 6) (apply apply-fn f (range 0 7)))
  (check-equal! "over chain: calls" '(1 1 1)
                (list (unbox b1) (unbox b2) (unbox b3))))

;; Over then under: the rest makes a PAP of the result.
(let* ([b (box 0)] [g (list-fn 3 b)] [f (lambda (x) g)] [p (apply2 f 0 1)])
  (check-equal! "over then under: mask" 4 (arity-mask p))
  (check-equal! "over then under: result" '(1 2 3) (apply2 p 2 3)))

;; The intermediate result is not forced (D123): a thunk there is an
;; error.
(check! "over: a thunk result is not forced"
        (error-with? (lambda ()
                       (apply2 (lambda (x) (make-thunk1 (lambda (t fv1) car) 0))
                               1 2))
                     "thunk"))

;;; Dummies (D29)

(let* ([b (box 0)] [io (lambda (s) (set-box! b (+ (unbox b) 1)) 'done)])
  (check-equal! "dummy: io runs" 'done (apply1 io 0))
  (check-equal! "dummy: once" 1 (unbox b)))

(let* ([b (box 0)] [rio (lambda (r s) (set-box! b r) 'done)])
  (check-equal! "dummy: r -> IO" 'done (apply2 rio 'env 0))
  (check-equal! "dummy: r -> IO saw env" 'env (unbox b)))

;; ReaderT r IO: the PAP is an action, the effect happens when it runs.
(let* ([b (box 0)]
       [reader (lambda (r s) (set-box! b (+ (unbox b) 1)) r)]
       [action (apply1 reader 'env)])
  (check-equal! "dummy: no effect at the partial application" 0 (unbox b))
  (check-equal! "dummy: the PAP is IO" 2 (arity-mask action))
  (check-equal! "dummy: running it" 'env (apply1 action 0))
  (check-equal! "dummy: the effect once" 1 (unbox b)))

;;; Many parameters: bignum masks

(for-each
 (lambda (a)
   (let* ([b (box 0)] [f (list-fn a b)] [name (format "~a params" a)])
     (check! (format "~a: bignum mask" name) (not (fixnum? (arity-mask f))))
     (check-equal! (format "~a: exact" name) (range 0 a)
                   (apply apply-fn f (range 0 a)))
     (let ([p (apply1 f 0)])
       (check-equal! (format "~a: under mask" name) (expt 2 (- a 1))
                     (arity-mask p))
       (check-equal! (format "~a: under result" name) (range 0 a)
                     (apply apply-fn p (range 1 a))))
     (check-equal! (format "~a: calls" name) 2 (unbox b))))
 '(60 64))

(check! "59 params: fixnum mask" (fixnum? (arity-mask (list-fn 59 (box 0)))))

;; Over onto a 64-ary: a 2-ary giving l64, with 66 args.
(let* ([b (box 0)] [l64 (list-fn 64 b)] [f (lambda (x y) l64)])
  (check-equal! "64 params: over" (range 2 66) (apply apply-fn f (range 0 66)))
  (check-equal! "64 params: over, one call" 1 (unbox b)))

;; A bignum mask through applyN: the slow path, under then exact.
(let* ([b (box 0)] [f (list-fn 61 b)] [p (apply4 f 0 1 2 3)])
  (check-equal! "61 params: apply4 mask" (expt 2 57) (arity-mask p))
  (check-equal! "61 params: apply4 result" (range 0 61)
                (apply apply-fn p (range 4 61))))

;;; Errors

(check! "error: not a function"
        (error-with? (lambda () (apply1 42 0)) "not a function"))
(check! "error: apply-fn not a function"
        (error-with? (lambda () (apply-fn 'x 1 2)) "not a function"))
(check! "error: apply4 not a function"
        (error-with? (lambda () (apply4 "s" 1 2 3 4)) "not a function"))
(check! "error: a thunk"
        (error-with? (lambda () (apply1 (make-thunk1 (lambda (t fv1) car) 0) 0))
                     "thunk"))
(check! "error: arity 0"
        (error-with? (lambda () (apply1 (lambda () 0) 1))
                     "not a Haskell function"))
(check! "error: apply-fn with no args"
        (error-with? (lambda () (apply-fn (lambda (a) a))) "no arguments"))
(check! "error: arity 0, apply-fn"
        (error-with? (lambda () (apply-fn (lambda () 0) 1 2 3 4 5))
                     "not a Haskell function"))
;; Too few args for its required ones: the slow path, mask -8.
(check! "error: rest lambda"
        (error-with? (lambda () (apply2 (lambda (a b c . rest) 0) 1 2))
                     "not a Haskell function"))
(check! "error: the condition is a Chez error, not a Haskell one"
        (error? (raised (lambda () (apply1 42 0)))))

;; A rest lambda with bit N set takes the fast path (not a function
;; value, but it works).
(check-equal! "rest lambda: fast path" '(1) (apply1 (lambda args args) 1))

;;; Many-bit masks (Note [One-bit masks]): not supported, documented

(let ([cl (case-lambda [(a) (list 'one a)] [(a b c) (list 'three a b c)])])
  (check-equal! "case-lambda: bit 1" '(one 1) (apply1 cl 1))
  (check-equal! "case-lambda: bit 3" '(three 1 2 3) (apply3 cl 1 2 3))
  ;; No bit 2: treated as arity 1, so (cl 1) is applied to 2.
  (check! "case-lambda: no bit 2, over-applied as arity 1"
          (error-with? (lambda () (apply2 cl 1 2)) "not a function")))

;; Arities 2 and 60: a bignum mask with bit 2. apply2 takes the slow
;; path, whose bit test makes the call.
(let ([cl (eval `(case-lambda
                   [(a b) (list 'two a b)]
                   [,(params 60) 'sixty]))])
  (check! "case-lambda 2 and 60: bignum mask" (not (fixnum? (arity-mask cl))))
  (check-equal! "case-lambda 2 and 60: apply2 calls" '(two 1 2) (apply2 cl 1 2)))

;;; Tail position

;; 10^6 unknown calls through apply1 in tail position. It only runs
;; them: it does not measure stack growth. Peak memory would show it,
;; but needs its own process.
(define (count-down n)
  (if (= n 0) 'done (apply1 count-down (- n 1))))
(check-equal! "tail: 10^6 calls" 'done (apply1 count-down 1000000))

;;; Inlining (internal only): record what cp0 does, no rule

;; Does the s-expression x hold a symbol named name?
(define (holds? x name)
  (cond
    [(symbol? x) (string=? (symbol->string x) name)]
    [(pair? x) (or (holds? (car x) name) (holds? (cdr x) name))]
    [else #f]))

(when (eq? prims-variant 'internal)
  (for-each
   (lambda (n)
     (let* ([code (parameterize ([optimize-level n])
                    (expand/optimize
                     '(lambda (f a) (import (vhc runtime apply)) (apply1 f a))))]
            [called? (holds? code "apply1")]
            [inlined? (holds? code "$code-arity-mask")])
       (printf "inline ~a: apply1 ~a\n" n
               (if called? "stays a call" "is inlined"))
       (check! (format "inline ~a: a call or the mask code" n)
               (or called? inlined?))))
   '(2 3)))
