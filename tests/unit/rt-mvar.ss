;;; Tests for (vhc runtime mvar): the MVar# primops, and the raise
;;; where GHC would block. An rt- test: make test runs it against
;;; both variants.
;;;
;;; The raising tests end with no frame, the head as they found it
;;; and mask 0 (check-clean!).
(import (chezscheme) (tests harness)
        (vhc runtime mvar)
        (vhc runtime control)
        (vhc runtime exception)
        (vhc runtime thunk)
        (vhc runtime thread))

;;; Exports

(define (sort-symbols xs)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
             xs))

(define exports (environment-symbols (environment '(vhc runtime mvar))))

(check-equal! "exports"
              (sort-symbols '(prim:newMVar^ prim:takeMVar^ prim:readMVar^ prim:putMVar^
                              prim:tryTakeMVar^ prim:tryPutMVar^ prim:tryReadMVar^
                              prim:isEmptyMVar^))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

;;; Helpers

(define base-head (update-list-head))

(define me (current-thread))

;; The condition that thunk raises, or #f if it returns.
(define (raised thunk)
  (call/cc
   (lambda (k)
     (with-exception-handler
      (lambda (c) (k c))
      (lambda () (thunk) #f)))))

(define (catch io h) (prim:catch^ io h))

;; No frame left, the head back where it was, unmasked.
(define (check-clean! label)
  (check-equal! (string-append label ": no frame") '() (thread-handlers me))
  (check! (string-append label ": head restored") (eq? base-head (update-list-head)))
  (check-equal! (string-append label ": unmasked") 0 (thread-mask me)))

;; The values of thunk, as a list.
(define (vals thunk) (call-with-values thunk list))

;; A new MVar# holding v.
(define (full v)
  (let ([m (prim:newMVar^)])
    (prim:putMVar^ m v)
    m))

(define (empty? m) (= 1 (prim:isEmptyMVar^ m)))

;;; newMVar#

(let ([m (prim:newMVar^)])
  (check-equal! "new: empty" 1 (prim:isEmptyMVar^ m))
  (check! "new: two are not eq?" (not (eq? m (prim:newMVar^)))))

;;; putMVar#, takeMVar#

(let* ([m (prim:newMVar^)]
       [p (list 'payload)])
  (check-equal! "put: one value" 1 (length (vals (lambda () (prim:putMVar^ m p)))))
  (check-equal! "put: now full" 0 (prim:isEmptyMVar^ m))
  (check-equal! "take: one value" 1 (length (vals (lambda () (prim:takeMVar^ m)))))
  (check! "take: now empty" (empty? m))
  (prim:putMVar^ m p)
  (check! "take: the same value (eq?)" (eq? p (prim:takeMVar^ m))))

;; A thunk payload is stored as it is, not forced.
(let* ([forced? #f]
       [t (make-thunk1 (lambda (self fv1) (set! forced? #t) 1) 0)]
       [m (full t)])
  (check! "thunk payload: the thunk back" (eq? t (prim:takeMVar^ m)))
  (check! "thunk payload: not forced" (not forced?)))

;; An unlifted payload passes as it is.
(let* ([bv (make-bytevector 3 7)]
       [m (full bv)])
  (check! "unlifted payload" (eq? bv (prim:takeMVar^ m))))

;;; readMVar#

(let* ([p (list 'r)]
       [m (full p)])
  (check! "read: the value" (eq? p (prim:readMVar^ m)))
  (check! "read: still full" (not (empty? m)))
  (check! "read: again" (eq? p (prim:readMVar^ m))))

;;; Would block: raises BlockedIndefinitelyOnMVar

(define blocked-message "thread blocked indefinitely in an MVar operation")

;; With no frame: a Scheme raise with the payload and the message.
(define (check-blocked! label thunk)
  (let ([c (raised thunk)])
    (check! (string-append label ": haskell-exception?") (haskell-exception? c))
    (check-equal! (string-append label ": payload") 'BlockedIndefinitelyOnMVar
                  (haskell-exception-payload c))
    (check-equal! (string-append label ": message") blocked-message
                  (condition-message c))))

(let ([m (prim:newMVar^)])
  (check-blocked! "take empty" (lambda () (prim:takeMVar^ m)))
  (check! "take empty: still empty" (empty? m))
  (check-blocked! "read empty" (lambda () (prim:readMVar^ m)))
  (check! "read empty: still empty" (empty? m))
  (check-clean! "take/read empty"))

(let* ([old (list 'old)]
       [m (full old)])
  (check-blocked! "put full" (lambda () (prim:putMVar^ m 'new)))
  (check! "put full: the old value kept" (eq? old (prim:readMVar^ m)))
  (check-clean! "put full"))

;; Inside catch#: the handler gets the payload.
(let ([m (prim:newMVar^)])
  (check-equal! "take empty caught" '(caught BlockedIndefinitelyOnMVar)
                (catch (lambda (s) (prim:takeMVar^ m))
                       (lambda (e s) (list 'caught e))))
  (check-clean! "take empty caught")
  (check-equal! "read empty caught" '(caught BlockedIndefinitelyOnMVar)
                (catch (lambda (s) (prim:readMVar^ m))
                       (lambda (e s) (list 'caught e))))
  (check-clean! "read empty caught")
  (prim:putMVar^ m 1)
  (check-equal! "put full caught" '(caught BlockedIndefinitelyOnMVar)
                (catch (lambda (s) (prim:putMVar^ m 2))
                       (lambda (e s) (list 'caught e))))
  (check-equal! "put full caught: old value" 1 (prim:readMVar^ m))
  (check-clean! "put full caught"))

;;; tryTakeMVar#

(let ([m (prim:newMVar^)])
  (check-equal! "tryTake empty: (0 0)" '(0 0) (vals (lambda () (prim:tryTakeMVar^ m))))
  (check! "tryTake empty: still empty" (empty? m)))

(let* ([p (list 'v)]
       [m (full p)]
       [r (vals (lambda () (prim:tryTakeMVar^ m)))])
  (check-equal! "tryTake full: two values" 2 (length r))
  (check-equal! "tryTake full: flag 1" 1 (car r))
  (check! "tryTake full: the value" (eq? p (cadr r)))
  (check! "tryTake full: now empty" (empty? m)))

;;; tryPutMVar#

(let* ([p (list 'v)]
       [m (prim:newMVar^)])
  (check-equal! "tryPut empty: 1" '(1) (vals (lambda () (prim:tryPutMVar^ m p))))
  (check! "tryPut empty: stored" (eq? p (prim:readMVar^ m)))
  (check-equal! "tryPut full: 0" '(0) (vals (lambda () (prim:tryPutMVar^ m 'new))))
  (check! "tryPut full: old value kept" (eq? p (prim:readMVar^ m))))

;;; tryReadMVar#

(let ([m (prim:newMVar^)])
  (check-equal! "tryRead empty: (0 0)" '(0 0) (vals (lambda () (prim:tryReadMVar^ m)))))

(let* ([p (list 'v)]
       [m (full p)]
       [r (vals (lambda () (prim:tryReadMVar^ m)))])
  (check-equal! "tryRead full: flag 1" 1 (car r))
  (check! "tryRead full: the value" (eq? p (cadr r)))
  (check-equal! "tryRead full: two values" 2 (length r))
  (check! "tryRead full: still full" (not (empty? m))))

;;; isEmptyMVar#

(check-equal! "isEmpty: full gives 0" 0 (prim:isEmptyMVar^ (full 1)))

;;; The shape of withHandle': mask (take, act, put). A re-entrant take
;;; inside act finds the MVar empty and raises. An outer catch# gets
;;; it, and the mask is 0 after.

(define (with-handle m act)
  (prim:maskAsyncExceptions^
   (lambda (s)
     (let* ([h (prim:takeMVar^ m)]
            [r (act h)])
       (prim:putMVar^ m h)
       r))))

(let ([m (full 'handle)])
  (check-equal! "withHandle: normal" '(used handle)
                (with-handle m (lambda (h) (list 'used h))))
  (check! "withHandle: full after" (eq? 'handle (prim:readMVar^ m)))
  (check-clean! "withHandle: normal")
  ;; The handler runs masked (2), as catch#'s do; 0 after.
  (check-equal! "withHandle: re-entrant raises"
                '(caught BlockedIndefinitelyOnMVar 2)
                (catch (lambda (s)
                         (with-handle m (lambda (h)
                                          (with-handle m (lambda (h2) 'inner)))))
                       (lambda (e s) (list 'caught e (thread-mask me)))))
  (check-clean! "withHandle: re-entrant"))
