;;; Tests for (vhc runtime prims). An rt- test: make test runs it
;;; against both variants. VHC_RTS_VARIANT says which one to expect.
(import (chezscheme) (tests harness) (vhc runtime prims))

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
                 make-pinned-bytevector pinned-bytevector-address))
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
