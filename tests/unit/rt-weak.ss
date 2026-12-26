;;; Tests for (vhc runtime weak): Weak#, the guardian poll, C
;;; finalizers, touch#, keepAlive#. An rt- test: make test runs it
;;; against both variants.
;;;
;;; All tests/unit files share one process, so one guardian. The rules
;;; here:
;;; - a key that must die is made inside a helper, a fresh heap object
;;;   (never a constant, fixnum, char or symbol);
;;; - two full collections (gc!);
;;; - take-dead-weaks! is checked with memq of our own finalizers,
;;;   never by counts: other files may leave dead cells;
;;; - each finalizer has its own identity;
;;; - the only C finalizers recorded are the two locked callables
;;;   below, which live for good.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime weak)
        (vhc runtime control)
        (vhc runtime thunk))

;;; Exports

(define exports (environment-symbols (environment '(vhc runtime weak))))

(check-equal! "exports"
              (sort-symbols '(haskell-weak? take-dead-weaks! drain-dead-cells!
                              kill-dead-cells! run-c-work! detach-live-c-work!
                              cells-undecided? reregister-cells!
                              prim:mkWeak^
                              prim:mkWeakNoFinalizer^ prim:addCFinalizerToWeak^
                              prim:deRefWeak^ prim:finalizeWeak^ prim:touch^
                              prim:keepAlive^))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

;;; Helpers

;; The results of deRefWeak# and finalizeWeak# as a list.
(define (deref w) (call-with-values (lambda () (prim:deRefWeak^ w)) list))
(define (finalize w) (call-with-values (lambda () (prim:finalizeWeak^ w)) list))

;; A new finalizer with its own identity.
(define (new-finalizer name)
  (let ([t (box name)])
    (lambda (s) t)))

;; Is the first value of deRefWeak# 1?
(define (alive? w) (= (car (deref w)) 1))

;; Polls once. Kept, so a check can look at it more than once.
(define (poll!) (take-dead-weaks!))

(define (has? f fs) (and (memq f fs) #t))

;;; A live key

(define k2 (make-bytevector 8))
(define v2 (box 'v2))
(define w2a (prim:mkWeakNoFinalizer^ k2 v2))
(define f2 (new-finalizer 'f2))
(define w2b (prim:mkWeak^ k2 v2 f2))
(check! "haskell-weak?" (and (haskell-weak? w2a) (haskell-weak? w2b)
                             (not (haskell-weak? v2))))
(gc!)
(let ([r (deref w2a)])
  (check-equal! "live key, no finalizer: flag 1" 1 (car r))
  (check! "live key, no finalizer: the value" (eq? v2 (cadr r))))
(let ([r (deref w2b)])
  (check-equal! "live key, finalizer: flag 1" 1 (car r))
  (check! "live key, finalizer: the value" (eq? v2 (cadr r))))
(check! "live key: finalizer not handed out" (not (has? f2 (poll!))))
(keep-live k2)

;;; A dead key, no finalizer

(define (weak-dead-plain)
  (prim:mkWeakNoFinalizer^ (make-bytevector 8) (box 'v3)))

(define w3 (weak-dead-plain))
(gc!)
(check-equal! "dead key: deRefWeak# gives 0" 0 (car (deref w3)))

;; The value refers to the key (mkWeakIORef's shape).
(define (weak-dead-value-refs-key)
  (let ([k (make-bytevector 8)])
    (prim:mkWeakNoFinalizer^ k (list k))))

(define w4 (weak-dead-value-refs-key))
(gc!)
(check-equal! "dead key, value refers to it: deRefWeak# gives 0" 0 (car (deref w4)))

;;; A dead key with a finalizer

(define f5 (new-finalizer 'f5))
(define (weak-dead-finalizer f)
  (prim:mkWeak^ (make-bytevector 8) (box 'v5) f))

(define w5 (weak-dead-finalizer f5))
(gc!)
(check-equal! "dead key, finalizer: deRefWeak# gives 0" 0 (car (deref w5)))
(check! "dead key: the poll hands out the finalizer" (has? f5 (poll!)))
(check! "dead key: a second poll doesn't" (not (has? f5 (poll!))))
(check-equal! "dead key, polled: finalizeWeak# gives 0" 0 (car (finalize w5)))

;;; The finalizer refers to the key, the weak is held

;; The finalizer is seen only through f6-pair, a weak pair: holding it
;; would keep the key.
(define (weak-finalizer-refs-key)
  (let* ([k (make-bytevector 8)]
         [f (lambda (s) k)])
    (values (prim:mkWeak^ k 0 f) (weak-cons f '()))))

(define-values (w6 f6-pair) (weak-finalizer-refs-key))
(gc!)
;; With no collection step (a plain collect): the cell keeps the key
;; until a poll marks it dead. GHC gives 0 here, and so does gc's step
;; (rt-gc.ss).
(check! "finalizer refers to key: still alive before the poll" (alive? w6))
(check! "finalizer refers to key: the poll finds the key dead"
        (has? (car f6-pair) (poll!)))
(check! "finalizer refers to key: dead after the poll" (not (alive? w6)))

;;; The weak dropped, the key alive

(define k7 (make-bytevector 8))
(define f7 (new-finalizer 'f7))
(define (drop-weak! k f) (prim:mkWeak^ k 0 f) (void))
(drop-weak! k7 f7)
(gc!)
(check! "weak dropped, key alive: no finalizer" (not (has? f7 (poll!))))
(set! k7 #f)
(gc!)
(check! "weak dropped, key dead: the finalizer" (has? f7 (poll!)))

;;; A dropped weak keeps its finalizer and value while its key lives

;; As GHC: the key holds them, not the weak record. So a key reachable
;; only from them is not found dead. Weak A on held key ka is dropped;
;; its finalizer refers to key kb, whose weak B is held.
(define ka (make-bytevector 8))
(define fb (new-finalizer 'fb))
(define (weak-b-via-a-finalizer)
  (let* ([kb (make-bytevector 8)]
         [wb (prim:mkWeak^ kb 0 fb)])
    (prim:mkWeak^ ka 0 (lambda (s) kb))
    wb))

(define wb (weak-b-via-a-finalizer))
(gc!)
(check! "dropped weak's finalizer keeps a key: alive" (alive? wb))
(check! "dropped weak's finalizer keeps a key: not handed out" (not (has? fb (poll!))))
(keep-live ka)

;; The same through the value of a dropped weak with no finalizer.
(define kc (make-bytevector 8))
(define fd (new-finalizer 'fd))
(define (weak-d-via-c-value)
  (let* ([kd (make-bytevector 8)]
         [wd (prim:mkWeak^ kd 0 fd)])
    (prim:mkWeakNoFinalizer^ kc (list kd))
    wd))

(define wd (weak-d-via-c-value))
(gc!)
(check! "dropped weak's value keeps a key: alive" (alive? wd))
(check! "dropped weak's value keeps a key: not handed out" (not (has? fd (poll!))))
(keep-live kc)

;;; finalizeWeak#

(define k8 (box 'k8))
(define f8 (new-finalizer 'f8))
(define w8 (prim:mkWeak^ k8 0 f8))
(let ([r (finalize w8)])
  (check-equal! "finalizeWeak#: flag 1" 1 (car r))
  (check! "finalizeWeak#: the finalizer" (eq? f8 (cadr r))))
(check-equal! "finalizeWeak# twice: flag 0" 0 (car (finalize w8)))
(check-equal! "finalized: deRefWeak# gives 0" 0 (car (deref w8)))
(check-equal! "finalized: addCFinalizerToWeak# gives 0" 0
              (prim:addCFinalizerToWeak^ 0 0 0 0 w8))
(set! k8 #f)
(gc!)
(check! "finalized, then the key dies: not handed out again"
        (not (has? f8 (poll!))))

;; A finalized weak, dropped, dies while its key lives: the dead cell
;; left in the guardian doesn't hold it.
(define k8b (box 'k8b))
(define (finalized-weak-pair)
  (let ([w (prim:mkWeak^ k8b 0 (new-finalizer 'f8b))])
    (prim:finalizeWeak^ w)
    (weak-cons w '())))

(define w8b-pair (finalized-weak-pair))
(gc!)
(check! "finalized and dropped: the weak record dies" (bwp-object? (car w8b-pair)))
(keep-live k8b)

(define k9 (box 'k9))
(define w9 (prim:mkWeakNoFinalizer^ k9 0))
(check-equal! "finalizeWeak# with no finalizer: flag 0" 0 (car (finalize w9)))
(check! "finalizeWeak# with no finalizer: dead" (not (alive? w9)))
(keep-live k9)

;;; C finalizers

;; Two C entry points that log their args. Locked for good: any poll
;; later in this process may call them.
(define c-log '())
(define c-one
  (let ([c (foreign-callable (lambda (p) (set! c-log (cons (list p) c-log)))
                             (uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))
(define c-two
  (let ([c (foreign-callable (lambda (e p) (set! c-log (cons (list e p) c-log)))
                             (uptr uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))

;; The log since the last call, oldest first.
(define (take-log!)
  (let ([l (reverse c-log)])
    (set! c-log '())
    l))

(define k10 (box 'k10))
(define w10 (prim:mkWeakNoFinalizer^ k10 0))
(check-equal! "addCFinalizerToWeak#: 1" 1
              (prim:addCFinalizerToWeak^ c-one 1 0 0 w10))
(check-equal! "addCFinalizerToWeak#: 1 again" 1
              (prim:addCFinalizerToWeak^ c-two 2 1 3 w10))
(check-equal! "C finalizers not run yet" '() (take-log!))
(check-equal! "finalizeWeak#, C only: flag 0" 0 (car (finalize w10)))
(check-equal! "finalizeWeak# runs C finalizers, newest first" '((3 2) (1)) (take-log!))
(check-equal! "finalizeWeak# twice: C finalizers not run again" 0 (car (finalize w10)))
(check-equal! "the log is empty" '() (take-log!))
(keep-live k10)

(define k11 (box 'k11))
(define f11 (new-finalizer 'f11))
(define w11 (prim:mkWeak^ k11 0 f11))
(prim:addCFinalizerToWeak^ c-one 4 0 0 w11)
(let ([r (finalize w11)])
  (check-equal! "finalizeWeak#, both kinds: flag 1" 1 (car r))
  (check! "finalizeWeak#, both kinds: the finalizer" (eq? f11 (cadr r))))
(check-equal! "finalizeWeak#, both kinds: C ran" '((4)) (take-log!))
(keep-live k11)

;; A C finalizer on a weak with no finalizer registers the key.
(define (weak-dead-c-only)
  (let ([w (prim:mkWeakNoFinalizer^ (make-bytevector 8) 0)])
    (prim:addCFinalizerToWeak^ c-two 5 1 6 w)
    w))

(define w12 (weak-dead-c-only))
(gc!)
(poll!)
(check-equal! "key dead: the poll runs the C finalizer once" '((6 5)) (take-log!))
(poll!)
(check-equal! "a second poll runs nothing" '() (take-log!))
(check-equal! "C finalizer run: deRefWeak# gives 0" 0 (car (deref w12)))

;; The value is kept while there are C finalizers (GHC #10904), even
;; when the key dies.
(define (weak-c-value v)
  (let ([w (prim:mkWeakNoFinalizer^ (make-bytevector 8) v)])
    (prim:addCFinalizerToWeak^ c-one 7 0 0 w)
    w))

(define v13-pair
  (let* ([v (box 'v13-pair)] [wp (weak-cons v '())])
    (weak-c-value v)
    wp))
(gc!)
(check! "C finalizers keep the value" (not (bwp-object? (car v13-pair))))
(poll!)
(check-equal! "the poll runs it" '((7)) (take-log!))
(gc!)
(check! "after the poll the value dies" (bwp-object? (car v13-pair)))

;;; A fixnum key never dies (D122, spec §11)

(define f14 (new-finalizer 'f14))
(define w14 (prim:mkWeak^ 5 'v14 f14))
(gc!)
(check! "fixnum key: still alive" (alive? w14))
(check! "fixnum key: the finalizer is never handed out" (not (has? f14 (poll!))))

;;; touch#

(check-equal! "touch#: one value" 1
              (length (call-with-values (lambda () (prim:touch^ (box 0))) list)))

;;; keepAlive#

(check-equal! "keepAlive#: k's result, one value" '(42)
              (call-with-values (lambda () (prim:keepAlive^ 0 (lambda (s) 42))) list))
(check-equal! "keepAlive#: a thunk k is forced" 43
              (prim:keepAlive^ 0 (make-thunk1 (lambda (self fv1) (lambda (s) 43)) 0)))

;; Is x dead when k runs, with x under keepAlive#?
(define (dies-under-keep-alive?)
  (let* ([x (make-bytevector 8)]
         [wp (weak-cons x '())])
    (prim:keepAlive^ x (lambda (s) (gc!) (bwp-object? (car wp))))))

;; The same with no keepAlive#: shows the test can see a death.
(define (dies-without-keep-alive?)
  (let* ([x (make-bytevector 8)]
         [wp (weak-cons x '())])
    ((lambda (s) (gc!) (bwp-object? (car wp))) 0)))

(check! "keepAlive#: x stays alive while k runs" (not (dies-under-keep-alive?)))
(check! "without keepAlive#: x dies" (dies-without-keep-alive?))

(check-equal! "keepAlive#: an exception from k passes through" 'boom
              (prim:catch^ (lambda (s)
                             (prim:keepAlive^ 0 (lambda (s) (prim:raiseIO^ 'boom))))
                           (lambda (e s) e)))
