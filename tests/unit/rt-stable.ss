;;; Tests for (vhc runtime stable): StablePtr#, StableName#,
;;; hs_free_stable_ptr, and the StablePtr element ops. An rt- test:
;;; make test runs it against both variants.
;;;
;;; All tests/unit files share one process, so one table. Numbers are
;;; compared to the test's own pointers, never to absolute values. An
;;; object that must die is made inside a helper (a fresh heap
;;; object), and there are two full collections (gc!).
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime stable)
        (vhc runtime exception)
        (vhc runtime control)
        (vhc runtime thunk)
        (vhc runtime primops-addr)
        (vhc runtime primops-bytearray)
        (vhc runtime prims))

;;; Exports

(define exports (environment-symbols (environment '(vhc runtime stable))))

(check-equal! "exports"
              (sort-symbols '(prim:makeStablePtr^ prim:deRefStablePtr^
                              prim:eqStablePtr^ prim:makeStableName^
                              prim:stableNameToInt^ prim:anyToAddr^
                              prim:addrToAny^ rts:hs_free_stable_ptr))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

;;; Helpers

(define free! rts:hs_free_stable_ptr)

;;; Make and deref

(let* ([x (box 1)]
       [p (prim:makeStablePtr^ x)])
  (check! "make: a fixnum >= 1" (and (fixnum? p) (>= p 1)))
  (check-equal! "make: one value" 1 (length (vals (lambda () (prim:makeStablePtr^ x)))))
  (check! "deref: the same object" (eq? x (prim:deRefStablePtr^ p)))
  (check-equal! "deref: one value" 1
                (length (vals (lambda () (prim:deRefStablePtr^ p)))))
  (let ([q (prim:makeStablePtr^ x)])
    (check! "two makes on one object: different numbers" (not (= p q)))
    (check-equal! "eqStablePtr#: different" 0 (prim:eqStablePtr^ p q))
    (check-equal! "eqStablePtr#: same" 1 (prim:eqStablePtr^ p p))
    (free! q))
  (free! p))

;; A thunk is stored as it is, not forced.
(let* ([forced? #f]
       [t (make-thunk1 (lambda (self fv1) (set! forced? #t) 1) 0)]
       [p (prim:makeStablePtr^ t)])
  (check! "thunk: the thunk back" (eq? t (prim:deRefStablePtr^ p)))
  (check! "thunk: not forced" (and (not forced?) (eq? 'unevaluated (thunk-state t))))
  (free! p))

;; An unlifted object works, and so does a fixnum.
(let* ([bv (make-bytevector 3 7)]
       [p (prim:makeStablePtr^ bv)]
       [q (prim:makeStablePtr^ 42)])
  (check! "unlifted object" (eq? bv (prim:deRefStablePtr^ p)))
  (check-equal! "fixnum" 42 (prim:deRefStablePtr^ q))
  (free! p)
  (free! q))

;;; Free and reuse

(let* ([x (box 1)]
       [p (prim:makeStablePtr^ x)])
  (check-equal! "free: one value" 1 (length (vals (lambda () (free! p)))))
  (let ([q (prim:makeStablePtr^ x)])
    (check-equal! "free then make: the same number (LIFO)" p q)
    (free! q)))

(let* ([x (box 1)]
       [a (prim:makeStablePtr^ x)]
       [b (prim:makeStablePtr^ x)])
  (free! a)
  (free! b)
  (let* ([c (prim:makeStablePtr^ x)]
         [d (prim:makeStablePtr^ x)])
    (check-equal! "free a, b: the next make gives b" b c)
    (check-equal! "free a, b: then a" a d)
    (free! c)
    (free! d)))

(check-equal! "free of 0 does nothing" 1
              (length (vals (lambda () (free! 0)))))

;;; Errors

(let ([p (prim:makeStablePtr^ (box 1))])
  (free! p)
  (check! "deref after free: a Chez error"
          (chez-error? (lambda () (prim:deRefStablePtr^ p))))
  (check! "deref after free: catch# lets it through"
          (through-catch? (lambda () (prim:deRefStablePtr^ p))))
  (check! "double free: a Chez error" (chez-error? (lambda () (free! p))))
  (check! "double free: catch# lets it through"
          (through-catch? (lambda () (free! p)))))

(check! "deref of 0" (chez-error? (lambda () (prim:deRefStablePtr^ 0))))
(check! "deref past the end"
        (chez-error? (lambda () (prim:deRefStablePtr^ (expt 10 9)))))
(check! "deref of a bignum"
        (chez-error? (lambda () (prim:deRefStablePtr^ (expt 2 64)))))
(check! "free past the end" (chez-error? (lambda () (free! (expt 10 9)))))

;;; anyToAddr# and addrToAny#

(let* ([x (cons 1 2)]
       [a (prim:anyToAddr^ x)])
  (check! "anyToAddr#: a fixnum >= 1" (and (fixnum? a) (>= a 1)))
  (check-equal! "anyToAddr#: one value" 1
                (length (vals (lambda () (prim:anyToAddr^ x)))))
  (check! "round trip: the same object" (eq? x (prim:addrToAny^ a)))
  (check-equal! "addrToAny#: one value" 1
                (length (vals (lambda () (prim:addrToAny^ a)))))
  (let ([b (prim:anyToAddr^ x)])
    (check! "two anyToAddr# of one object: different (the leak)" (not (= a b)))
    (free! b))
  (free! a))

(let* ([forced? #f]
       [t (make-thunk1 (lambda (self fv1) (set! forced? #t) 1) 0)]
       [a (prim:anyToAddr^ t)])
  (check! "thunk round trip" (eq? t (prim:addrToAny^ a)))
  (check! "thunk: not forced" (not forced?))
  (free! a))

;; hs_spt_lookup gives makeStablePtr#'s index (tests/unit/rt-spt.ss).
(let* ([v (box 7)]
       [p (prim:makeStablePtr^ v)])
  (check! "addrToAny# of a stable pointer" (eq? v (prim:addrToAny^ p)))
  (free! p))

(let* ([p (prim:anyToAddr^ (box 1))])
  (free! p)
  (check! "addrToAny# of a freed index: a Chez error"
          (chez-error? (lambda () (prim:addrToAny^ p))))
  (check! "addrToAny# of a freed index: through catch#"
          (through-catch? (lambda () (prim:addrToAny^ p)))))
(check! "addrToAny# of 0: a Chez error" (chez-error? (lambda () (prim:addrToAny^ 0))))
(check! "addrToAny# of 0: through catch#"
        (through-catch? (lambda () (prim:addrToAny^ 0))))

;;; Growth

(let* ([xs (map (lambda (i) (box i)) (iota 300))]
       [ps (map prim:makeStablePtr^ xs)])
  (check! "growth: all numbers differ"
          (let ([sorted (list-sort < ps)])
            (let loop ([xs sorted])
              (or (null? (cdr xs))
                  (and (< (car xs) (cadr xs)) (loop (cdr xs)))))))
  (check! "growth: each deref gives its object"
          (andmap (lambda (p x) (eq? x (prim:deRefStablePtr^ p))) ps xs))
  (for-each free! ps)
  (let ([qs (map prim:makeStablePtr^ xs)])
    (check-equal! "growth: the numbers are reused"
                  (list-sort < ps) (list-sort < qs))
    (for-each free! qs)))

;;; The table keeps its values alive

;; A weak pair on a fresh object, and a stable pointer to it.
(define (hold-object)
  (let ([x (make-bytevector 8)])
    (cons (weak-cons x '()) (prim:makeStablePtr^ x))))

(define (drop-object)
  (weak-cons (make-bytevector 8) '()))

(let* ([h (hold-object)]
       [wp (car h)]
       [p (cdr h)]
       [u (drop-object)])
  (gc!)
  (check! "held by a stable pointer: alive" (not (bwp-object? (car wp))))
  (check! "no stable pointer: dead" (bwp-object? (car u)))
  (free! p)
  (gc!)
  (check! "after free: dead" (bwp-object? (car wp))))

;;; Round trip through Addr# and arrays

(define buffer (make-pinned-bytevector 64 0))
(define buffer-address (pinned-bytevector-address buffer))

(let* ([x (box 1)]
       [p (prim:makeStablePtr^ x)])
  (prim:writeStablePtrOffAddr^ buffer-address 1 p)
  (check-equal! "OffAddr: readAddr gives p" p (prim:readAddrOffAddr^ buffer-address 1))
  (check-equal! "OffAddr: readStablePtr gives p" p
                (prim:readStablePtrOffAddr^ buffer-address 1))
  (check-equal! "OffAddr: indexStablePtr gives p" p
                (prim:indexStablePtrOffAddr^ buffer-address 1))
  (check! "OffAddr: deref of the value read"
          (eq? x (prim:deRefStablePtr^ (prim:readStablePtrOffAddr^ buffer-address 1))))
  (check-equal! "plusAddr# p 0 = p" p (prim:plusAddr^ p 0))
  (check-equal! "eqAddr# p p" 1 (prim:eqAddr^ p p))
  (let ([b (make-bytevector 16 0)])
    (prim:writeStablePtrArray^ b 1 p)
    (check-equal! "array: the bytes" p (bytevector-u64-native-ref b 8))
    (check-equal! "array: readStablePtr gives p" p (prim:readStablePtrArray^ b 1))
    (check-equal! "array: indexStablePtr gives p" p (prim:indexStablePtrArray^ b 1))
    (prim:writeStablePtrArray^ b 0 (- (expt 2 64) 1))
    (check-equal! "array: 2^64-1 round trip" (- (expt 2 64) 1)
                  (prim:readStablePtrArray^ b 0)))
  (prim:writeStablePtrOffAddr^ buffer-address 0 (- (expt 2 64) 1))
  (check-equal! "OffAddr: 2^64-1 round trip" (- (expt 2 64) 1)
                (prim:readStablePtrOffAddr^ buffer-address 0))
  (free! p))

(keep-live buffer)

;;; StableName: one object

(let* ([x (box 1)]
       [y (box 1)]
       [a (prim:makeStableName^ x)]
       [b (prim:makeStableName^ x)]
       [c (prim:makeStableName^ y)])
  (check! "name: two names of one object are eq?" (eq? a b))
  (check-equal! "name: same number" (prim:stableNameToInt^ a) (prim:stableNameToInt^ b))
  (gc!)
  (check! "name: still eq? after a collection" (eq? a (prim:makeStableName^ x)))
  (check! "name: two objects, two names" (not (eq? a c)))
  (check! "name: two objects, two numbers"
          (not (= (prim:stableNameToInt^ a) (prim:stableNameToInt^ c))))
  (check! "name: numbers >= 1"
          (and (>= (prim:stableNameToInt^ a) 1) (>= (prim:stableNameToInt^ c) 1)))
  (check-equal! "name: one value" 1
                (length (vals (lambda () (prim:makeStableName^ x)))))
  (check-equal! "stableNameToInt#: one value" 1
                (length (vals (lambda () (prim:stableNameToInt^ a))))))

;;; StableName and thunks

(let* ([v (box 5)]
       [t (make-thunk1 (lambda (self fv1) v) 0)]
       [n1 (prim:makeStableName^ t)])
  (check! "thunk: the same name again" (eq? n1 (prim:makeStableName^ t)))
  (check! "thunk: not forced by naming" (eq? 'unevaluated (thunk-state t)))
  (force-thunk t)
  (let ([n2 (prim:makeStableName^ t)])
    (check! "thunk, forced: the name of the value" (eq? n2 (prim:makeStableName^ v)))
    (check! "thunk, forced: not the old name" (not (eq? n1 n2)))))

(let* ([v (box 6)]
       [t (make-thunk1 (lambda (self fv1) v) 0)])
  (force-thunk t)
  (check! "evaluated thunk and its value share a name"
          (eq? (prim:makeStableName^ t) (prim:makeStableName^ v))))

(let* ([t (make-thunk1 (lambda (self fv1) (box 7)) 0)]
       [code (thunk-code t)]
       [n1 (prim:makeStableName^ t)])
  (thunk-code-set! t (current-blackhole))
  (check! "blackholed thunk: named as itself" (eq? n1 (prim:makeStableName^ t)))
  (thunk-code-set! t code)
  (check! "restored thunk: named as itself" (eq? n1 (prim:makeStableName^ t))))

;;; The name does not keep its object alive

(define (name-object)
  (let ([x (make-bytevector 8)])
    (cons (weak-cons x '()) (prim:makeStableName^ x))))

(let* ([r (name-object)]
       [wp (car r)]
       [n (cdr r)]
       [num (prim:stableNameToInt^ n)])
  (gc!)
  (check! "name: the object dies" (bwp-object? (car wp)))
  (check-equal! "name: the number still works" num (prim:stableNameToInt^ n)))

;;; Fixnum keys: equal fixnums share a name (spec §11)

(let ([a (prim:makeStableName^ 5)]
      [b (prim:makeStableName^ 5)]
      [c (prim:makeStableName^ 6)])
  (check! "fixnum: same value, same name" (eq? a b))
  (check! "fixnum: other value, other name" (not (eq? a c))))
