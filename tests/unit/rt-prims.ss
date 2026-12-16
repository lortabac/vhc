;;; Tests for (vhc runtime prims). An rt- test: make test runs it
;;; against both variants. VHC_RTS_VARIANT says which one to expect.
(import (chezscheme) (tests harness) (vhc runtime prims)
        (only (tests rt-util) interrupts-on?))

(define expected-variant
  (let ([v (getenv "VHC_RTS_VARIANT")])
    (if (and v (> (string-length v) 0)) (string->symbol v) 'internal)))

(check-equal! "prims-variant" expected-variant prims-variant)

;;; Exports

(define (sort-symbols xs)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
             xs))

(define exports (environment-symbols (environment '(vhc runtime prims))))

;; The list is a contract: checker/prims/vhc-runtime-prims.scm has a
;; type for each name.
(check-equal! "exports"
              (sort-symbols
               '(prims-variant arity-mask
                 record-ref/unchecked record-set!/unchecked record-cas!/unchecked
                 make-pinned-bytevector pinned-bytevector-address
                 pinned-bytevector? bytevector-shrink!
                 run-in-empty-continuation
                 current-stack-words stack-words-reach? exact-stack-words stack-walk))
              (sort-symbols exports))

;; Importing it next to (chezscheme) gives no duplicate import.
(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

;; Values and procedures only, no macros (the checker knows no macro
;; of this library).
(check-equal! "no export is a keyword" '()
              (filter (lambda (x)
                        (guard (e [else #t])
                          (eval x (environment '(vhc runtime prims)))
                          #f))
                      exports))

;;; arity-mask

;; (lambda (x0 ... x63) 0)
(define lambda-64
  (eval `(lambda ,(map (lambda (i) (string->symbol (format "x~a" i))) (iota 64))
           0)))

(define procedures
  (list
   (cons "car" car)
   (cons "+" +)
   (cons "values" values)
   (cons "apply" apply)
   (cons "fixed lambda" (lambda (a b) a))
   (cons "rest lambda" (lambda (a . rest) a))
   (cons "case-lambda" (case-lambda [(a) a] [(a b c) a]))
   (cons "64 parameters" lambda-64)
   (cons "call/cc continuation" (call/cc (lambda (k) k)))
   (cons "call/1cc continuation" (call/1cc (lambda (k) k)))
   (cons "parameter" (make-parameter 1))
   (cons "wrapper procedure" (make-wrapper-procedure car 2 #f))
   (cons "arity wrapper procedure" (make-arity-wrapper-procedure car 6 #f))))

(for-each
 (lambda (p)
   (check-equal! (string-append "arity-mask: " (car p))
                 (procedure-arity-mask (cdr p))
                 (arity-mask (cdr p))))
 procedures)

;; Code that reads a mask must use bitwise-bit-set?: this one is a
;; bignum.
(check-equal! "arity-mask: 64 parameters is 2^64" (expt 2 64) (arity-mask lambda-64))

;;; Records, by flat index

(define-record-type base (fields (mutable a) (mutable b)))
(define-record-type child (parent base) (fields (mutable c)))

(let ([r (make-child 'a 'b 'c)])
  (check-equal! "ref: parent field 0" 'a (record-ref/unchecked r 0))
  (check-equal! "ref: parent field 1" 'b (record-ref/unchecked r 1))
  (check-equal! "ref: child field" 'c (record-ref/unchecked r 2))
  (record-set!/unchecked r 1 'b2)
  (check-equal! "set: parent field" 'b2 (base-b r))
  (record-set!/unchecked r 2 'c2)
  (check-equal! "set: child field" 'c2 (child-c r))
  (check-equal! "cas: success is #t" #t (record-cas!/unchecked r 0 'a 'a2))
  (check-equal! "cas: success writes" 'a2 (base-a r))
  (check-equal! "cas: failure is #f" #f (record-cas!/unchecked r 2 'nope 'c3))
  (check-equal! "cas: failure writes nothing" 'c2 (child-c r)))

;; Portable only: there a cas on an immutable field raises, and it
;; must raise outside the window. In the internal variant it is
;; undefined behaviour. The handler records the state at the raise
;; point: a guard outside would run after any dynamic-wind exit had
;; turned interrupts back on.
(define-record-type frozen (fields a))

;; Calls (f) and gives (raised? . interrupts-on-at-the-raise).
(define (raise-state f)
  (let ([on? 'no-raise])
    (guard (c [#t (cons #t on?)])
      (with-exception-handler
       (lambda (c)
         (set! on? (interrupts-on?))
         (raise c))
       (lambda () (f) (cons #f on?))))))

(when (eq? prims-variant 'portable)
  (let ([r (make-frozen 'a)])
    (check-equal! "cas: an immutable field raises, interrupts on at the raise"
                  '(#t . #t)
                  (raise-state (lambda () (record-cas!/unchecked r 0 'a 'b))))
    (check! "cas: interrupts on after the raise" (interrupts-on?))
    (check-equal! "cas: the immutable field is unchanged" 'a (frozen-a r))))

;;; Pinned bytevectors

(let ([bv (make-pinned-bytevector 16 7)])
  (check-equal! "pinned: length" 16 (bytevector-length bv))
  (check-equal! "pinned: fill" (make-bytevector 16 7) bv)
  (check-equal! "pinned: length, no fill" 5
                (bytevector-length (make-pinned-bytevector 5)))
  (let ([addr (pinned-bytevector-address bv)])
    (bytevector-u8-set! bv 3 42)
    (check-equal! "pinned: foreign-ref reads the data" 42
                  (foreign-ref 'unsigned-8 addr 3))
    (foreign-set! 'unsigned-8 addr 5 99)
    (check-equal! "pinned: foreign-set! writes the data" 99
                  (bytevector-u8-ref bv 5))
    (collect (collect-maximum-generation))
    (check-equal! "pinned: address unchanged after a collect" addr
                  (pinned-bytevector-address bv))))

;;; pinned-bytevector?

(let ([small (make-pinned-bytevector 16)]
      [big (make-pinned-bytevector 100000)]
      [empty (make-pinned-bytevector 0)]
      [filled-empty (make-pinned-bytevector 0 7)])
  (check! "pinned?: a small pinned one" (pinned-bytevector? small))
  (check! "pinned?: a 100 KB pinned one" (pinned-bytevector? big))
  (check! "pinned?: a pinned one of size 0" (pinned-bytevector? empty))
  (check-equal! "pinned: size 0 has length 0" 0 (bytevector-length empty))
  (check-equal! "pinned: size 0 with a fill has length 0" 0
                (bytevector-length filled-empty))
  (check! "pinned: size 0 is not the shared #vu8()" (not (eq? empty #vu8())))
  (check! "pinned: two of size 0 are two objects" (not (eq? empty filled-empty)))
  (check! "pinned?: a movable one is not" (not (pinned-bytevector? (make-bytevector 16))))
  (check! "pinned?: a 100 KB movable one is not"
          (not (pinned-bytevector? (make-bytevector 100000))))
  (check! "pinned?: #vu8() is not" (not (pinned-bytevector? #vu8())))
  (check! "pinned?: (make-bytevector 0) is not"
          (not (pinned-bytevector? (make-bytevector 0))))
  (let ([old (make-bytevector 16)])
    (collect (collect-maximum-generation))
    (check! "pinned?: still after a full collection"
            (and (pinned-bytevector? small) (pinned-bytevector? big)
                 (pinned-bytevector? empty)))
    (check! "pinned?: a promoted movable one is not" (not (pinned-bytevector? old))))
  (keep-live big)
  (keep-live filled-empty))

;;; bytevector-shrink!

;; A bytevector of n bytes 0, 1, 2, ...
(define (counting n make)
  (let ([bv (make n)])
    (let loop ([i 0])
      (when (< i n)
        (bytevector-u8-set! bv i (mod i 256))
        (loop (+ i 1))))
    bv))

(let ([bv (counting 64 make-bytevector)])
  (bytevector-shrink! bv 10)
  (check-equal! "shrink: length" 10 (bytevector-length bv))
  (check-equal! "shrink: bytes kept" (counting 10 make-bytevector) bv)
  (bytevector-shrink! bv 10)
  (check-equal! "shrink: to the same length" 10 (bytevector-length bv))
  (bytevector-shrink! bv 0)
  (check-equal! "shrink to 0: length" 0 (bytevector-length bv))
  (check! "shrink to 0: not #vu8()" (not (eq? bv #vu8())))
  (check-equal! "shrink to 0: equal to #vu8()" #vu8() bv)
  (collect (collect-maximum-generation))
  (check-equal! "shrink to 0: length after a full collection" 0 (bytevector-length bv))
  (check-equal! "shrink to 0: a copy" #vu8() (bytevector-copy bv))
  (bytevector-shrink! bv 0)
  (check-equal! "shrink to 0 again" 0 (bytevector-length bv)))

(check-equal! "shrink: one value" 1
              (length (call-with-values
                       (lambda () (bytevector-shrink! (make-bytevector 4) 0))
                       list)))
(check-error! "shrink: past the length raises"
              (lambda () (bytevector-shrink! (make-bytevector 4) 5)))
(check-error! "shrink: a negative length raises"
              (lambda () (bytevector-shrink! (make-bytevector 4) -1)))

(let* ([bv (counting 100 make-pinned-bytevector)]
       [addr (pinned-bytevector-address bv)])
  (bytevector-shrink! bv 3)
  (check-equal! "shrink pinned: address kept" addr (pinned-bytevector-address bv))
  (check! "shrink pinned: still pinned" (pinned-bytevector? bv))
  (bytevector-shrink! bv 0)
  (collect (collect-maximum-generation))
  (check-equal! "shrink pinned to 0: length" 0 (bytevector-length bv))
  (check-equal! "shrink pinned to 0: address kept" addr (pinned-bytevector-address bv))
  (check! "shrink pinned to 0: still pinned" (pinned-bytevector? bv)))

;; Many shrinks to 0 under collections: the heap stays sound.
(let ([kept (map (lambda (i)
                   (let ([bv (if (even? i)
                                 (make-bytevector (+ 1 (mod i 50)) 9)
                                 (make-pinned-bytevector (+ 1 (mod i 50)) 9))])
                     (bytevector-shrink! bv 0)
                     bv))
                 (iota 10000))])
  (collect 1)
  (for-each (lambda (i) (make-bytevector 100)) (iota 20000))
  (collect (collect-maximum-generation))
  (check! "shrink to 0: 10,000 stay length 0 after collections"
          (for-all (lambda (bv) (= 0 (bytevector-length bv))) kept)))

;;; Inlining (internal only)

;; Does the s-expression x hold a symbol named name? By name, since a
;; call that is not inlined shows up as a gensym, like
;; ($top-level-value '#{arity-mask ...}).
(define (holds? x name)
  (cond
    [(symbol? x) (string=? (symbol->string x) name)]
    [(pair? x) (or (holds? (car x) name) (holds? (cdr x) name))]
    [else #f]))

;; The code of (lambda args body) at optimize level n, with prims
;; imported.
(define (optimize-code n args body)
  (parameterize ([optimize-level n])
    (expand/optimize
     `(lambda ,args (import (vhc runtime prims)) ,body))))

;; Each case: the export, a call to it, the internal it becomes.
(define inline-cases
  '((arity-mask (f) (arity-mask f) $code-arity-mask)
    (record-ref/unchecked (r) (record-ref/unchecked r 1) $record-ref)
    (record-set!/unchecked (r) (record-set!/unchecked r 1 2) $record-set!)
    (record-cas!/unchecked (r) (record-cas!/unchecked r 1 2 3) $record-cas!)))

(when (eq? prims-variant 'internal)
  ;; The check can fail: a call that stays is a gensym. (Every export
  ;; is inlined here, so a real one can't show it.)
  (check! "inline: a call that stays is seen"
          (holds? `($top-level-value ',(gensym "arity-mask")) "arity-mask"))
  ;; Level 2 is the runtime's build level.
  (for-each
   (lambda (n)
     (for-each
      (lambda (c)
        (let* ([name (symbol->string (car c))]
               [args (cadr c)]
               [call (caddr c)]
               [prim (symbol->string (cadddr c))]
               [code (optimize-code n args call)])
          (check! (format "inline ~a: ~a uses ~a" n name prim) (holds? code prim))
          (check! (format "inline ~a: ~a is not called" n name)
                  (not (holds? code name)))))
      inline-cases))
   '(2 3)))

;;; run-in-empty-continuation
;;; Internal only: in the portable variant the first call captures the
;;; base, and that should be a thread start in rt-sched.ss, not here
;;; (Note [The empty continuation] in (vhc runtime prims)).

(when (eq? prims-variant 'internal)
  (check-equal! "empty continuation: an escape gets out" 42
                (call/1cc (lambda (k) (run-in-empty-continuation (lambda () (k 42))))))
  ;; No handler of the caller: the raise goes to base-exception-handler.
  ;; Set, not parameterize: a parameterize is undone in the empty
  ;; continuation.
  (let* ([old (base-exception-handler)]
         [r (guard (e [else 'tool-guard])
              (call/1cc
               (lambda (k)
                 (base-exception-handler (lambda (c) (k 'base)))
                 (run-in-empty-continuation (lambda () (raise 'x))))))])
    (base-exception-handler old)
    (check-equal! "empty continuation: no caller's handler" 'base r)
    (check! "empty continuation: interrupts on" (interrupts-on?))))
