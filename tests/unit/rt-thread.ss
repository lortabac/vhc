;;; Tests for (vhc runtime thread). An rt- test: make test runs it
;;; against both variants (it uses nothing from prims).
(import (chezscheme) (tests harness) (vhc runtime thread))

;;; Exports

(define (sort-symbols xs)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
             xs))

(define exports (environment-symbols (environment '(vhc runtime thread))))

;; The list is a contract: M4 and codegen use these names.
(check-equal! "exports"
              (sort-symbols
               '(haskell-thread? thread-id
                 thread-label thread-label-set!
                 thread-status thread-status-set!
                 thread-mask thread-mask-set!
                 thread-handlers thread-handlers-set!
                 thread-saved-head thread-saved-head-set!
                 thread-errno thread-errno-set!
                 thread-alloc-counter thread-alloc-counter-set!
                 thread-trec thread-trec-set!
                 new-thread!
                 make-handler-frame handler-frame? handler-frame-handler
                 handler-frame-head handler-frame-mask handler-frame-escape
                 make-thrown thrown? thrown-frame thrown-payload thrown-message
                 status-running status-finished status-died
                 current-thread set-current-thread!
                 prim:myThreadId^ prim:threadStatus^ prim:labelThread^
                 prim:threadLabel^ prim:listThreads^ prim:isCurrentThreadBound^
                 prim:yield^ prim:noDuplicate^
                 rts:rts_getThreadId rts:eq_thread rts:cmp_thread))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

;; fork#, forkOn#, killThread# are M4's: no procedure (D215's stub).
(check-equal! "no fork#, forkOn#, killThread#" '()
              (filter (lambda (x) (memq x exports))
                      '(prim:fork^ prim:forkOn^ prim:killThread^)))

;;; Helpers

;; The main thread is not exported: it is the current thread at start.
(define main-thread (current-thread))

;; The values of thunk f, as a list.
(define (results f) (call-with-values f list))

;;; The main thread

(check! "main is a thread" (haskell-thread? main-thread))
(check! "a bytevector is not a thread" (not (haskell-thread? (make-bytevector 0))))
(check-equal! "main id" 1 (thread-id main-thread))
(check! "current is main" (eq? (current-thread) main-thread))
(check-equal! "main label" #f (thread-label main-thread))
(check-equal! "main status" status-running (thread-status main-thread))
(check-equal! "status codes" '(0 16 17)
              (list status-running status-finished status-died))
(check-equal! "main mask" 0 (thread-mask main-thread))
(check-equal! "main handlers" '() (thread-handlers main-thread))
(check-equal! "main saved head" #f (thread-saved-head main-thread))
(check-equal! "main errno" 0 (thread-errno main-thread))
(check-equal! "main alloc counter" 0 (thread-alloc-counter main-thread))
(check-equal! "main trec" #f (thread-trec main-thread))

;;; new-thread!

(define t2 (new-thread!))
(define t3 (new-thread!))

;; Other tests in the same process may have made threads: check the
;; order, not the numbers.
(check! "new ids count up"
        (and (> (thread-id t2) 1) (= (thread-id t3) (+ (thread-id t2) 1))))
(check! "a new thread is not main" (not (eq? t2 main-thread)))
(check! "new-thread! keeps the current thread" (eq? (current-thread) main-thread))
(check-equal! "a new thread starts clean" (list #f 0 0 '() #f 0 0 #f)
              (list (thread-label t2) (thread-status t2) (thread-mask t2)
                    (thread-handlers t2) (thread-saved-head t2) (thread-errno t2)
                    (thread-alloc-counter t2) (thread-trec t2)))

;;; myThreadId# and set-current-thread!

(check-equal! "myThreadId# is main, one value" (list main-thread)
              (results prim:myThreadId^))
(set-current-thread! t2)
(check! "myThreadId# after set-current-thread!" (eq? (prim:myThreadId^) t2))
(check! "current-thread after set-current-thread!" (eq? (current-thread) t2))
(set-current-thread! main-thread)
(set-current-thread! t2)
(check! "listThreads# after set-current-thread!"
        (eq? (vector-ref (prim:listThreads^) 0) t2))
(set-current-thread! main-thread)
(check! "set back to main" (eq? (prim:myThreadId^) main-thread))

;;; threadStatus#

(check-equal! "threadStatus# of main" '(0 0 0)
              (results (lambda () (prim:threadStatus^ main-thread))))
(thread-status-set! t2 status-finished)
(check-equal! "threadStatus# finished" '(16 0 0)
              (results (lambda () (prim:threadStatus^ t2))))
(thread-status-set! t2 status-died)
(check-equal! "threadStatus# died" '(17 0 0)
              (results (lambda () (prim:threadStatus^ t2))))
(thread-status-set! t2 status-running)

;;; labelThread#, threadLabel#

(check-equal! "no label" '(0 0)
              (results (lambda () (prim:threadLabel^ main-thread))))
(define worker (string->utf8 "worker"))
(check-equal! "labelThread# gives one value" 1
              (length (results (lambda () (prim:labelThread^ main-thread worker)))))
(let ([r (results (lambda () (prim:threadLabel^ main-thread)))])
  (check-equal! "label: 1 and the bytes" (list 1 worker) r)
  (check! "label: the same bytevector, no copy" (eq? (cadr r) worker)))
(define other (string->utf8 "other"))
(prim:labelThread^ main-thread other)
(check! "relabel replaces"
        (eq? other (cadr (results (lambda () (prim:threadLabel^ main-thread))))))
(thread-label-set! main-thread #f)

;;; listThreads#

(let ([v (prim:listThreads^)])
  (check! "listThreads# is a vector" (vector? v))
  (check-equal! "listThreads# has one element" 1 (vector-length v))
  (check! "listThreads#: main" (eq? (vector-ref v 0) main-thread))
  (check! "listThreads#: a fresh vector" (not (eq? v (prim:listThreads^)))))
(check! "listThreads#: no new thread"
        (not (memq t2 (vector->list (prim:listThreads^)))))

;;; The small ones

(check-equal! "isCurrentThreadBound#" '(0) (results prim:isCurrentThreadBound^))
(check-equal! "yield# gives one value" 1 (length (results prim:yield^)))
(check-equal! "noDuplicate# gives one value" 1 (length (results prim:noDuplicate^)))
(check-equal! "yield# and noDuplicate# change nothing"
              (list main-thread 0 0 '())
              (list (current-thread) (thread-status main-thread)
                    (thread-mask main-thread) (thread-handlers main-thread)))

;;; RTS entries

(check-equal! "rts_getThreadId main" 1 (rts:rts_getThreadId main-thread))
(check-equal! "rts_getThreadId new" (thread-id t3) (rts:rts_getThreadId t3))
(check-equal! "eq_thread same" 1 (rts:eq_thread main-thread main-thread))
(check-equal! "eq_thread different" 0 (rts:eq_thread main-thread t2))
(check-equal! "cmp_thread same" 0 (rts:cmp_thread t2 t2))
(check-equal! "cmp_thread lower id" -1 (rts:cmp_thread main-thread t2))
(check-equal! "cmp_thread higher id" 1 (rts:cmp_thread t3 t2))

;;; The mutable slots

(thread-mask-set! main-thread 2)
(check-equal! "mask" 2 (thread-mask main-thread))
(thread-errno-set! main-thread 11)
(check-equal! "errno" 11 (thread-errno main-thread))
(thread-alloc-counter-set! main-thread (- (expt 2 63)))
(check-equal! "alloc counter, a bignum" (- (expt 2 63))
              (thread-alloc-counter main-thread))
(thread-handlers-set! main-thread '(a b))
(check-equal! "handlers" '(a b) (thread-handlers main-thread))
(thread-saved-head-set! main-thread 'head)
(check-equal! "saved head" 'head (thread-saved-head main-thread))

(thread-mask-set! main-thread 0)
(thread-errno-set! main-thread 0)
(thread-alloc-counter-set! main-thread 0)
(thread-handlers-set! main-thread '())
(thread-saved-head-set! main-thread #f)
(check-equal! "main restored" (list #f 0 0 '() #f 0 0)
              (list (thread-label main-thread) (thread-status main-thread)
                    (thread-mask main-thread) (thread-handlers main-thread)
                    (thread-saved-head main-thread) (thread-errno main-thread)
                    (thread-alloc-counter main-thread)))

;;; The handler stack's records

(let* ([k (lambda (x) x)]
       [f (make-handler-frame 'h 'head 2 k)]
       [th (make-thrown f 'payload "msg")])
  (check! "handler-frame?" (handler-frame? f))
  (check-equal! "handler-frame-handler" 'h (handler-frame-handler f))
  (check-equal! "handler-frame-head" 'head (handler-frame-head f))
  (check-equal! "handler-frame-mask" 2 (handler-frame-mask f))
  (check! "handler-frame-escape" (eq? k (handler-frame-escape f)))
  (check! "thrown?" (thrown? th))
  (check! "thrown-frame" (eq? f (thrown-frame th)))
  (check-equal! "thrown-payload" 'payload (thrown-payload th))
  (check-equal! "thrown-message" "msg" (thrown-message th))
  (check! "a frame is not thrown?" (not (thrown? f)))
  (check! "a thrown is not handler-frame?" (not (handler-frame? th)))
  (check! "a pair is not thrown?" (not (thrown? (cons 1 2))))
  (check! "a procedure is not thrown?" (not (thrown? k)))
  (check! "handler-frame: sealed" (record-type-sealed? (record-rtd f)))
  (check! "thrown: sealed" (record-type-sealed? (record-rtd th)))
  (check-equal! "handler-frame: uid" 'vhc:handler-frame (record-type-uid (record-rtd f)))
  (check-equal! "thrown: uid" 'vhc:thrown (record-type-uid (record-rtd th))))
