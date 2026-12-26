;;; Tests for (vhc runtime stm): TVars, atomically#, retry#,
;;; catchRetry#, catchSTM#, the log (validation, re-runs, the nested
;;; levels) and the wait (Note [The wait]). An rt- test: make test
;;; runs it against both variants.
;;;
;;; Every test ends with no frame, the head as it found it, mask 0
;;; and no transaction (check-clean!). A test that breaks that on
;;; purpose resets.
;;;
;;; This file's thread is the main thread. A retry that reaches
;;; atomically# waits, so the waits run in children: main checks them
;;; and wakes them (a commit) or kills them. Always before a reset:
;;; reset-scheduler! sets the live count to 1, so a child that exits
;;; later breaks join! (rt-mvar.ss's rule). Every wait is bounded. It
;;; sets base-exception-handler like rt-sched.ss, and restores it and
;;; the quantum at the end.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime stm)
        (vhc runtime control)
        (vhc runtime exception)
        (vhc runtime thunk)
        (vhc runtime thread)
        (vhc runtime sched)
        (only (vhc runtime async) prim:killThread^)
        (only (vhc runtime mvar) prim:newMVar^ prim:takeMVar^ prim:putMVar^)
        (only (vhc runtime prims) stack-walk prims-variant))

;;; Exports

(define exports (environment-symbols (environment '(vhc runtime stm))))

(check-equal! "exports"
              (sort-symbols '(prim:atomically^ prim:retry^ prim:catchRetry^ prim:catchSTM^
                              prim:newTVar^ prim:readTVar^ prim:readTVarIO^
                              prim:writeTVar^ remove-from-tvar-queues!
                              tvar-watcher-count))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

;;; Helpers

(define (atomically stm) (prim:atomically^ stm))
(define (retry) (prim:retry^))
(define (or-else a b) (prim:catchRetry^ a b))
(define (catch-stm a h) (prim:catchSTM^ a h))
(define (read-tv tv) (prim:readTVar^ tv))
(define (write! tv v) (prim:writeTVar^ tv v))

;; A handler that gives (caught payload).
(define (caught e s) (list 'caught e))

(define stm-message "thread blocked indefinitely in an STM transaction")

;; The message of the Chez error f raises, or #f.
(define (chez-message f)
  (guard (c [(and (error? c) (not (haskell-exception? c))) (condition-message c)])
    (f)
    #f))

;; Commits tv := v in another thread: forks it and yields, so the
;; child runs to its end. Inside a transaction too: yield# switches
;; there. Gives #t if the child ran.
(define (commit-elsewhere! tv v)
  (let ([done? #f])
    (prim:fork^ (act (lambda () (atomically (lambda (s) (write! tv v))) (set! done? #t))))
    (prim:yield^)
    done?))

;; Commits tv := v in another thread while the current one blocks
;; on an MVar. There is no switch-in validation after a block (D288),
;; so a transaction goes on to its commit, raise or retry, and that
;; must find it invalid. The timer is off until main blocks, so the
;; child runs only then.
(define (commit-blocking! tv v)
  (let ([m (prim:newMVar^)])
    (disable-interrupts)
    (prim:fork^ (act (lambda ()
                       (atomically (lambda (s) (write! tv v)))
                       (prim:putMVar^ m 0))))
    (set-timer 0)
    (enable-interrupts)
    (prim:takeMVar^ m)))

;;; Threads

;; Chez errors seen in forked threads, as text.
(define child-errors '())

(define old-handler (base-exception-handler))

(define old-quantum (scheduler-quantum))

;; The text of the condition (or other value) c.
(define (text-of c)
  (call-with-string-output-port
   (lambda (p) (if (condition? c) (display-condition c p) (write c p)))))

;; A Chez error in a forked thread is recorded and ends the thread.
;; Anything else goes to Chez's handler.
(define (report c)
  (let ([t (current-thread)])
    (if (and t (not (main-thread? t)))
        (begin
          (set! child-errors (cons (text-of c) child-errors))
          (thread-exit! status-died))
        (old-handler c))))

(base-exception-handler (lambda (c) (handle-uncaught! c report)))

;; This file tests the wait, not the timer.
(set-scheduler-quantum! long-quantum)

(define (spawn f) (prim:fork^ (act f)))

(define (kill t e) (prim:killThread^ t e))

;; Yields until (pred), at most 20000 times. #f if it never held.
(define (wait-until pred)
  (let loop ([n 0])
    (cond
      [(pred) #t]
      [(= n 20000) #f]
      [else (prim:yield^) (loop (+ n 1))])))

;; Does t wait in retry (status 6)?
(define (waiting? t) (= (thread-status t) status-blocked-on-stm))

;; Yields until t waits in retry. #f if it never does.
(define (waits? t) (wait-until (lambda () (waiting? t))))

;; A log: log! adds to it, logged gives it in order.
(define (new-log) (box '()))
(define (log! b x) (set-box! b (cons x (unbox b))))
(define (logged b) (reverse (unbox b)))

;; Commits tv := v in the current thread.
(define (set-tv! tv v) (atomically (lambda (s) (write! tv v))))

;; tv's value if it is not 0, else a retry. Inside a transaction.
(define (await tv)
  (let ([v (read-tv tv)])
    (if (eqv? v 0) (retry) v)))

;; A child that runs (atomically stm) under catch#. It logs the
;; result, or (caught e), in b.
(define (spawn-tx b stm)
  (spawn (lambda () (log! b (catch (lambda (s) (atomically stm)) caught)))))

;; Inside a transaction: do all of tvs hold 0?
(define (zeros? . tvs) (for-all (lambda (tv) (eqv? 0 (read-tv tv))) tvs))

;; The watcher counts of tvs.
(define (counts . tvs) (map tvar-watcher-count tvs))

(define internal? (eq? prims-variant 'internal))

;; The words of the current thread's stack. Internal variant only.
(define (stack-words)
  (disable-interrupts)
  (let-values ([(w marks hops) (stack-walk (most-positive-fixnum) '())])
    (enable-interrupts)
    w))

;;; TVars

(let ([tv (prim:newTVar^ 1)])
  (check-equal! "tvar: readIO" 1 (prim:readTVarIO^ tv))
  (check-equal! "tvar: read" 1 (atomically (lambda (s) (read-tv tv))))
  (check-equal! "tvar: write gives one value" 1
                (atomically (lambda (s) (length (vals (lambda () (write! tv 2)))))))
  (check-equal! "tvar: read after write" 2 (prim:readTVarIO^ tv))
  (check! "tvar: two are not eq?" (not (eq? tv (prim:newTVar^ 1))))
  (check-clean! "tvar"))

;; A thunk payload is stored as it is.
(let* ([forced? #f]
       [t (make-thunk1 (lambda (self fv1) (set! forced? #t) 1) 0)]
       [tv (prim:newTVar^ t)])
  (check! "tvar: thunk back" (eq? t (atomically (lambda (s) (read-tv tv)))))
  (check! "tvar: not forced" (not forced?)))

;; readTVar# and writeTVar# outside a transaction: Chez errors.
(let ([tv (prim:newTVar^ 1)])
  (check-equal! "tvar: read outside" "outside atomically#"
                (chez-message (lambda () (read-tv tv))))
  (check-equal! "tvar: write outside" "outside atomically#"
                (chez-message (lambda () (write! tv 2))))
  (check-equal! "tvar: write outside, no write" 1 (prim:readTVarIO^ tv))
  (check-clean! "tvar: outside"))

;;; atomically#

(let* ([tv (prim:newTVar^ 0)]
       [inside #f]
       [frames #f]
       [r (vals (lambda ()
                  (atomically (lambda (s)
                                (set! inside (thread-trec me))
                                (set! frames (length (thread-handlers me)))
                                (write! tv 5)
                                'done))))])
  (check-equal! "atomically: one value" '(done) r)
  (check! "atomically: a trec inside" (not (not inside)))
  (check-equal! "atomically: one frame inside" 1 frames)
  (check-equal! "atomically: the write persists" 5 (prim:readTVarIO^ tv))
  (check-clean! "atomically"))

;; stm given as a thunk is forced.
(let ([stm (make-thunk1 (lambda (self fv1) (lambda (s) 'from-thunk)) 0)])
  (check-equal! "atomically: thunk stm" 'from-thunk (atomically stm))
  (check-clean! "atomically: thunk stm"))

;; The mask is unchanged.
(check-equal! "atomically: mask inside" 2
              (prim:maskAsyncExceptions^
               (lambda (s) (atomically (lambda (s) (thread-mask me))))))
(check-clean! "atomically: mask")

;;; Nested atomically#

(check-equal! "nested: caught" '(caught NestedAtomically)
              (catch (lambda (s) (atomically (lambda (s) (atomically (lambda (s) 1)))))
                     caught))
(check-clean! "nested: caught")

(let ([c (raised (lambda () (atomically (lambda (s) (atomically (lambda (s) 1))))))])
  (check! "nested: no frame, haskell-exception?" (haskell-exception? c))
  (check-equal! "nested: message" "Control.Concurrent.STM.atomically was nested"
                (condition-message c))
  (check-clean! "nested: no frame"))

;; A catchSTM# in the outer transaction catches it (GHC).
(check-equal! "nested: catchSTM# catches" '(caught NestedAtomically)
              (atomically
               (lambda (s)
                 (catch-stm (lambda (s) (atomically (lambda (s) 1))) caught))))
(check-clean! "nested: catchSTM#")

;;; retry# reaching atomically# waits

;; The child waits with the frame popped, no trec, the writes undone
;; and the catchSTM# handler not run. It waits on tv (a blind write is
;; validated too) and on go. A commit to go wakes it, and it runs
;; again.
(let* ([tv (prim:newTVar^ 0)]
       [go (prim:newTVar^ 0)]
       [h-ran? #f]
       [b (new-log)]
       [c (spawn-tx b (lambda (s)
                        (write! tv 1)
                        (catch-stm (lambda (s) (write! tv 2) (await go))
                                   (lambda (e s) (set! h-ran? #t) 'h))))])
  (check! "retry: waits" (waits? c))
  (check-equal! "retry: no trec, catch#'s frame only, writes undone"
                '(#f 1 0) (list (thread-trec c) (length (thread-handlers c))
                                (prim:readTVarIO^ tv)))
  (check-equal! "retry: on tv and go" '(1 1) (counts tv go))
  (set-tv! go 5)
  (check! "retry: join" (join!))
  (check-equal! "retry: woken, ran again" '(5) (logged b))
  (check-equal! "retry: committed" 2 (prim:readTVarIO^ tv))
  (check! "retry: catchSTM# handler never ran" (not h-ran?))
  (check-equal! "retry: no watcher left" '(0 0) (counts tv go))
  (check-clean! "retry"))

;; With no frame at all it waits too.
(let* ([go (prim:newTVar^ 0)]
       [r #f]
       [c (spawn (lambda () (set! r (atomically (lambda (s) (await go))))))])
  (check! "retry, no frame: waits" (waits? c))
  (check-equal! "retry, no frame: no frame, no trec" '(() #f)
                (list (thread-handlers c) (thread-trec c)))
  (set-tv! go 7)
  (check! "retry, no frame: join" (join!))
  (check-equal! "retry, no frame: the value" 7 r)
  (check-clean! "retry, no frame"))

;; A retry under a mask primop: the thread waits at the mask of the
;; push, and runs again at it.
(let* ([go (prim:newTVar^ 0)]
       [masks '()]
       [c (spawn (lambda ()
                   (atomically
                    (lambda (s)
                      (set! masks (cons (thread-mask (current-thread)) masks))
                      (prim:maskAsyncExceptions^ (lambda (s) (await go)))))))])
  (check! "retry, mask: waits" (waits? c))
  (check-equal! "retry, mask: waits at 0" 0 (thread-mask c))
  (set-tv! go 1)
  (check! "retry, mask: join" (join!))
  (check-equal! "retry, mask: both runs at 0" '(0 0) masks)
  (check-clean! "retry, mask"))

;;; retry# outside a transaction

(let ([c (raised (lambda () (retry)))])
  (check! "retry outside: haskell-exception?" (haskell-exception? c))
  (check-equal! "retry outside: payload" 'BlockedIndefinitelyOnSTM
                (haskell-exception-payload c))
  (check-equal! "retry outside: message" stm-message (condition-message c))
  (check-clean! "retry outside"))

;;; catchRetry#

(let* ([alt-ran? #f]
       [r (atomically
           (lambda (s)
             (or-else (lambda (s) 'first)
                      (lambda (s) (set! alt-ran? #t) 'alt))))])
  (check-equal! "orElse: first returns" 'first r)
  (check! "orElse: alt never ran" (not alt-ran?))
  (check-clean! "orElse: first"))

(let* ([tv (prim:newTVar^ 0)]
       [other (prim:newTVar^ 0)]
       [r (atomically
           (lambda (s)
             (write! other 7)
             (or-else (lambda (s) (write! tv 1) (write! tv 2) (retry))
                      (lambda (s) (list 'alt (read-tv tv) (read-tv other))))))])
  (check-equal! "orElse: alt sees the old value, earlier writes kept" '(alt 0 7) r)
  (check-equal! "orElse: after" '(0 7)
                (list (prim:readTVarIO^ tv) (prim:readTVarIO^ other)))
  (check-clean! "orElse: abort"))

;; A thunk first and alt are forced.
(check-equal! "orElse: thunks" 'alt
              (atomically
               (lambda (s)
                 (or-else (make-thunk1 (lambda (self fv1) (lambda (s) (retry))) 0)
                          (make-thunk1 (lambda (self fv1) (lambda (s) 'alt)) 0)))))
(check-clean! "orElse: thunks")

;; alt retries: the next escape out gets it.
(check-equal! "orElse: alt retries, outer orElse" 'outer-alt
              (atomically
               (lambda (s)
                 (or-else (lambda (s)
                            (or-else (lambda (s) (retry)) (lambda (s) (retry))))
                          (lambda (s) 'outer-alt)))))
(check-clean! "orElse: alt retries")

;; Both retry: the thread waits, nothing written. Woken, the first
;; branch commits.
(let* ([tv (prim:newTVar^ 0)]
       [go (prim:newTVar^ 0)]
       [b (new-log)]
       [c (spawn-tx b (lambda (s)
                        (or-else (lambda (s) (write! tv 1) (await go))
                                 (lambda (s) (write! tv 2) (await go)))))])
  (check! "orElse: alt retries to atomically#, waits" (waits? c))
  (check-equal! "orElse: all undone" 0 (prim:readTVarIO^ tv))
  (set-tv! go 3)
  (check! "orElse: alt retries to atomically#, join" (join!))
  (check-equal! "orElse: woken, first commits" '((3) 1)
                (list (logged b) (prim:readTVarIO^ tv)))
  (check-clean! "orElse: alt retries to atomically#"))

;; Nested in the first branch: the inner one handles its own retry.
(let ([tv (prim:newTVar^ 0)])
  (check-equal! "orElse: nested in first" '(inner-alt 1)
                (atomically
                 (lambda (s)
                   (or-else (lambda (s)
                              (write! tv 1)
                              (let ([x (or-else (lambda (s) (write! tv 2) (retry))
                                                (lambda (s) 'inner-alt))])
                                (list x (read-tv tv))))
                            (lambda (s) 'outer-alt)))))
  (check-clean! "orElse: nested in first"))

;; 10000 nested catchRetry# with a retry at the bottom: each alt
;; retries again, so the outermost alt answers.
(let ([tv (prim:newTVar^ 0)])
  (check-equal! "orElse: 10000 nested" '(bottom 0)
                (atomically
                 (lambda (s)
                   (or-else
                    (lambda (s)
                      (let loop ([n 10000])
                        (if (= n 0)
                            (retry)
                            (or-else (lambda (s) (write! tv n) (loop (- n 1)))
                                     (lambda (s) (retry))))))
                    (lambda (s) (list 'bottom (read-tv tv)))))))
  (check-clean! "orElse: 10000 nested"))

;; alt's write commits.
(let ([tv (prim:newTVar^ 0)])
  (atomically (lambda (s) (or-else (lambda (s) (retry)) (lambda (s) (write! tv 5) 0))))
  (check-equal! "orElse: alt's write commits" 5 (prim:readTVarIO^ tv))
  (check-clean! "orElse: alt's write"))

;; alt writes, then raises: catchSTM#'s handler outside sees the old
;; value, and nothing is committed.
(let* ([tv (prim:newTVar^ 0)]
       [r (atomically
           (lambda (s)
             (catch-stm (lambda (s)
                          (or-else (lambda (s) (retry))
                                   (lambda (s) (write! tv 5) (prim:raiseIO^ 'e))))
                        (lambda (e s) (read-tv tv)))))])
  (check-equal! "orElse: alt raises, handler sees the old value" 0 r)
  (check-equal! "orElse: alt raises, after" 0 (prim:readTVarIO^ tv))
  (check-clean! "orElse: alt raises"))

;; alt writes, then retries: the outer orElse's alt sees the old value.
(let* ([tv (prim:newTVar^ 0)]
       [r (atomically
           (lambda (s)
             (or-else (lambda (s)
                        (or-else (lambda (s) (retry))
                                 (lambda (s) (write! tv 5) (retry))))
                      (lambda (s) (read-tv tv)))))])
  (check-equal! "orElse: alt retries, outer alt sees the old value" 0 r)
  (check-equal! "orElse: alt retries, after" 0 (prim:readTVarIO^ tv))
  (check-clean! "orElse: alt retries, old value"))

;; A retry under mask_ inside first: alt runs at the mask of the
;; catchRetry# push (back-to!, D235).
(check-equal! "orElse: retry under mask_, alt's mask" 0
              (atomically
               (lambda (s)
                 (or-else (lambda (s) (prim:maskAsyncExceptions^ (lambda (s) (retry))))
                          (lambda (s) (thread-mask me))))))
(check-clean! "orElse: retry under mask_")

;;; catchSTM#

(check-equal! "catchSTM: normal" '(ok)
              (vals (lambda ()
                      (atomically (lambda (s) (catch-stm (lambda (s) 'ok) caught))))))
(check-clean! "catchSTM: normal")

(let* ([tv (prim:newTVar^ 0)]
       [p (list 'payload)]
       [r (atomically
           (lambda (s)
             (write! tv 1)
             (catch-stm (lambda (s) (write! tv 2) (prim:raiseIO^ p))
                        (lambda (e s) (list (eq? e p) (read-tv tv))))))])
  (check-equal! "catchSTM: handler gets the payload, the old value" '(#t 1) r)
  (check-equal! "catchSTM: earlier write kept" 1 (prim:readTVarIO^ tv))
  (check-clean! "catchSTM: raise"))

;; The handler runs with the mask as outside: not masked, unlike
;; catch#'s.
(check-equal! "catchSTM: handler unmasked" 0
              (atomically
               (lambda (s)
                 (catch-stm (lambda (s) (prim:raiseIO^ 'x))
                            (lambda (e s) (thread-mask me))))))
(check-clean! "catchSTM: mask 0")

(check-equal! "catchSTM: handler under mask 1" 1
              (prim:maskUninterruptible^
               (lambda (s)
                 (atomically
                  (lambda (s)
                    (catch-stm (lambda (s) (prim:raiseIO^ 'x))
                               (lambda (e s) (thread-mask me))))))))
(check-clean! "catchSTM: mask 1")

;; A raise under a mask primop inside code: the landing puts the mask
;; back to the one at the push.
(check-equal! "catchSTM: mask put back" 0
              (atomically
               (lambda (s)
                 (catch-stm (lambda (s)
                              (prim:maskAsyncExceptions^ (lambda (s) (prim:raiseIO^ 'x))))
                            (lambda (e s) (thread-mask me))))))
(check-clean! "catchSTM: mask put back")

;; A raise in the handler goes out, and atomically# undoes all.
(let ([tv (prim:newTVar^ 0)])
  (check-equal! "catchSTM: raise in handler" '(caught second)
                (catch (lambda (s)
                         (atomically
                          (lambda (s)
                            (write! tv 1)
                            (catch-stm (lambda (s) (prim:raiseIO^ 'first))
                                       (lambda (e s)
                                         (write! tv 2)
                                         (prim:raiseIO^ 'second))))))
                       caught))
  (check-equal! "catchSTM: raise in handler, undone" 0 (prim:readTVarIO^ tv))
  (check-clean! "catchSTM: raise in handler"))

;; A shared thunk raising inside code is updated to re-raise.
(let* ([runs 0]
       [boom (make-thunk1 (lambda (self fv1)
                            (set! runs (+ runs 1))
                            (prim:raise^ 'boom))
                          0)]
       [r (atomically
           (lambda (s)
             (catch-stm (lambda (s) (whnf boom)) (lambda (e s) e))))])
  (check-equal! "catchSTM: re-raise update, first" 'boom r)
  (check-equal! "catchSTM: re-raise update, again" '(caught boom)
                (catch (lambda (s) (whnf boom)) caught))
  (check-equal! "catchSTM: the code ran once" 1 runs)
  (check-clean! "catchSTM: re-raise update"))

;;; After catchSTM#: the handler's retry must reach atomically#, not
;;; the catchRetry# inside code (its frame is gone).

(let* ([go (prim:newTVar^ 0)]
       [b-ran 0]
       [b (new-log)]
       [c (spawn-tx b (lambda (s)
                        (catch-stm (lambda (s)
                                     (or-else (lambda (s) (prim:raiseIO^ 'e))
                                              (lambda (s) (set! b-ran (+ b-ran 1)) 'b)))
                                   (lambda (e s) (await go)))))])
  (check! "after catchSTM: reaches atomically#, waits" (waits? c))
  (set-tv! go 1)
  (check! "after catchSTM: join" (join!))
  (check-equal! "after catchSTM: the handler's value" '(1) (logged b))
  (check-equal! "after catchSTM: b never ran" 0 b-ran)
  (check-clean! "after catchSTM"))

;; After orElse's first returns, its escape is dead: a later retry
;; reaches atomically#, and alt never runs.
(let* ([go (prim:newTVar^ 0)]
       [alt-ran 0]
       [b (new-log)]
       [c (spawn-tx b (lambda (s)
                        (or-else (lambda (s) 'first)
                                 (lambda (s) (set! alt-ran (+ alt-ran 1)) 'alt))
                        (await go)))])
  (check! "retry after orElse: reaches atomically#, waits" (waits? c))
  (set-tv! go 1)
  (check! "retry after orElse: join" (join!))
  (check-equal! "retry after orElse: the value" '(1) (logged b))
  (check-equal! "retry after orElse: alt never ran" 0 alt-ran)
  (check-clean! "retry after orElse"))

;; A retry from a catchSTM# handler inside orElse's first: the handler
;; sees the value before the raise, alt sees the value before orElse.
(let* ([tv (prim:newTVar^ 0)]
       [in-h #f]
       [r (atomically
           (lambda (s)
             (write! tv 1)
             (or-else (lambda (s)
                        (catch-stm (lambda (s) (write! tv 2) (prim:raiseIO^ 'e))
                                   (lambda (e s)
                                     (set! in-h (read-tv tv))
                                     (write! tv 3)
                                     (retry))))
                      (lambda (s) (list 'alt (read-tv tv))))))])
  (check-equal! "retry from handler: handler saw" 1 in-h)
  (check-equal! "retry from handler: alt saw" '(alt 1) r)
  (check-equal! "retry from handler: after" 1 (prim:readTVarIO^ tv))
  (check-clean! "retry from handler"))

;;; STM frames on handlers (D285)

;; The innermost frame's handler slot.
(define (top-tag) (handler-frame-handler (car (thread-handlers me))))

;; Each STM primop pushes one frame with its tag. alt and a catchSTM#
;; handler run with the frame popped.
(let ([shapes '()])
  (define (note! what tag)
    (set! shapes (cons (list what (length (thread-handlers me)) (eq? (top-tag) tag))
                       shapes)))
  (atomically
   (lambda (s)
     (note! 'atomically atomically-frame-tag)
     (or-else (lambda (s) (note! 'first catch-retry-frame-tag) (retry))
              (lambda (s) (note! 'alt atomically-frame-tag) 0))
     (catch-stm (lambda (s) (note! 'code catch-stm-frame-tag) (prim:raiseIO^ 'x))
                (lambda (e s) (note! 'handler atomically-frame-tag) 0))))
  (check-equal! "frames: shapes"
                '((atomically 1 #t) (first 2 #t) (alt 1 #t) (code 2 #t) (handler 1 #t))
                (reverse shapes))
  (check-clean! "frames: shapes"))

;; An IO catch# (as through unsafeIOToSTM) inside the transaction
;; catches a raise from inside a nested orElse's first branch. That
;; orElse's landing has run: its write is undone, its frame is gone.
;; A later retry reaches the enclosing orElse's alt. The inner alt
;; never runs.
(let* ([tv (prim:newTVar^ 0)]
       [inner-alt 0]
       [seen #f]
       [r (atomically
           (lambda (s)
             (or-else
              (lambda (s)
                (let ([c (catch (lambda (s)
                                  (or-else (lambda (s) (write! tv 1) (prim:raiseIO^ 'e))
                                           (lambda (s)
                                             (set! inner-alt (+ inner-alt 1))
                                             'inner-alt)))
                                caught)])
                  (set! seen (list c (read-tv tv) (length (thread-handlers me))))
                  (retry)))
              (lambda (s) 'outer-alt))))])
  (check-equal! "catch# in orElse: caught, undone, 2 frames" '((caught e) 0 2) seen)
  (check-equal! "catch# in orElse: retry reaches outer alt" 'outer-alt r)
  (check-equal! "catch# in orElse: inner alt never ran" 0 inner-alt)
  (check-clean! "catch# in orElse"))

;; The same with no enclosing orElse: the retry reaches atomically#.
(let* ([tv (prim:newTVar^ 0)]
       [go (prim:newTVar^ 0)]
       [inner-alt 0]
       [b (new-log)]
       [c (spawn-tx b (lambda (s)
                        (catch (lambda (s)
                                 (or-else (lambda (s) (write! tv 1) (prim:raiseIO^ 'e))
                                          (lambda (s)
                                            (set! inner-alt (+ inner-alt 1))
                                            0)))
                               caught)
                        (await go)))])
  (check! "catch# in orElse: retry reaches atomically#, waits" (waits? c))
  (check-equal! "catch# in orElse: undone" 0 (prim:readTVarIO^ tv))
  (set-tv! go 1)
  (check! "catch# in orElse: to atomically#, join" (join!))
  (check-equal! "catch# in orElse: the value" '(1) (logged b))
  (check-equal! "catch# in orElse: inner alt never ran, again" 0 inner-alt)
  (check-equal! "catch# in orElse: still undone" 0 (prim:readTVarIO^ tv))
  (check-clean! "catch# in orElse: to atomically#"))

;; retry# with a catch# frame on the way: a Chez error.
(let ([r (guard (c [(and (error? c) (not (haskell-exception? c)))
                    (condition-message c)])
           (atomically (lambda (s) (catch (lambda (s) (retry)) caught))))])
  (check-equal! "retry across catch#: Chez error"
                "retry# across a catch# frame (unsupported)" r)
  (reset!)
  (check-clean! "retry across catch#"))

;; 10000 nested orElse with a raise at the bottom: each landing
;; aborts its level and raises again, catchSTM# gets it.
(let ([tv (prim:newTVar^ 0)])
  (check-equal! "orElse: 10000 nested, a raise" '(caught bottom 0)
                (atomically
                 (lambda (s)
                   (catch-stm
                    (lambda (s)
                      (let loop ([n 10000])
                        (if (= n 0)
                            (prim:raiseIO^ 'bottom)
                            (or-else (lambda (s) (write! tv n) (loop (- n 1)))
                                     (lambda (s) 'alt)))))
                    (lambda (e s) (list 'caught e (read-tv tv)))))))
  (check-equal! "orElse: 10000 nested, a raise, after" 0 (prim:readTVarIO^ tv))
  (check-clean! "orElse: 10000 nested, a raise"))

;; An orElse loop through alt, 100000 deep: alt runs after the pop,
;; so handlers stays at one frame in alt, two in first.
(let ([most 0])
  (define (note!) (set! most (max most (length (thread-handlers me)))))
  (check-equal! "orElse loop: 100000" 'done
                (atomically
                 (lambda (s)
                   (let loop ([n 100000])
                     (if (= n 0)
                         'done
                         (or-else (lambda (s) (note!) (retry))
                                  (lambda (s) (note!) (loop (- n 1)))))))))
  (check-equal! "orElse loop: handlers bounded" 2 most)
  (check-clean! "orElse loop"))

;; A shared thunk raising inside orElse's first, caught by catchSTM#
;; outside: forced again, it raises the same payload. The re-raise
;; update crosses the catchRetry# landing.
(let* ([runs 0]
       [p (list 'boom)]
       [boom (make-thunk1 (lambda (self fv1)
                            (set! runs (+ runs 1))
                            (prim:raise^ p))
                          0)]
       [r (atomically
           (lambda (s)
             (catch-stm (lambda (s)
                          (or-else (lambda (s) (whnf boom)) (lambda (s) 'alt)))
                        (lambda (e s) e))))])
  (check! "orElse: re-raise update, first" (eq? p r))
  (check! "orElse: re-raise update, again"
          (eq? p (cadr (catch (lambda (s) (whnf boom)) caught))))
  (check-equal! "orElse: the code ran once" 1 runs)
  (check-clean! "orElse: re-raise update"))

;; A raise under a mask primop inside orElse's first, caught by
;; catchSTM# outside: the mask is put back to catchSTM#'s.
(check-equal! "orElse: mask put back by catchSTM#" 0
              (atomically
               (lambda (s)
                 (catch-stm (lambda (s)
                              (or-else (lambda (s)
                                         (prim:maskAsyncExceptions^
                                          (lambda (s) (prim:raiseIO^ 'x))))
                                       (lambda (s) 'alt)))
                            (lambda (e s) (thread-mask me))))))
(check-clean! "orElse: mask put back by catchSTM#")

;;; An exception escaping atomically#

(let ([tv (prim:newTVar^ 0)])
  (check-equal! "escape: caught" '(caught x)
                (catch (lambda (s)
                         (atomically
                          (lambda (s) (write! tv 1) (write! tv 2) (prim:raiseIO^ 'x))))
                       caught))
  (check-equal! "escape: all undone" 0 (prim:readTVarIO^ tv))
  (check-clean! "escape"))

;; Uncaught: the message is kept.
(let* ([tv (prim:newTVar^ 0)]
       [c (raised (lambda ()
                    (atomically (lambda (s) (write! tv 1) (raise-div-zero)))))])
  (check-equal! "escape uncaught: payload" 'divZero (haskell-exception-payload c))
  (check-equal! "escape uncaught: message" "divide by zero" (condition-message c))
  (check-equal! "escape uncaught: undone" 0 (prim:readTVarIO^ tv))
  (check-clean! "escape uncaught"))

;; The outer catch# does the re-raise update of a thunk outside
;; atomically#.
(let* ([t (make-thunk1 (lambda (self fv1)
                         (atomically (lambda (s) (prim:raiseIO^ 'in-thunk))))
                       0)]
       [r (catch (lambda (s) (whnf t)) caught)])
  (check-equal! "escape: through a thunk" '(caught in-thunk) r)
  (check-equal! "escape: thunk re-raises" '(caught in-thunk)
                (catch (lambda (s) (whnf t)) caught))
  (check-clean! "escape: through a thunk"))

;;; A Chez error inside atomically# leaves the trec set:
;;; reset-haskell-state! clears it (the tool rule). No write reached
;;; the TVars.

(let* ([tv (prim:newTVar^ 0)]
       [r (guard (c [(error? c) 'chez])
            (atomically (lambda (s) (write! tv 1) (error 'x "boom"))))])
  (check-equal! "Chez error: passes" 'chez r)
  (check! "Chez error: trec left set" (not (not (thread-trec me))))
  (reset!)
  (check-equal! "Chez error: the TVar untouched" 0 (prim:readTVarIO^ tv))
  (check-equal! "Chez error: next atomically# works" 'ok (atomically (lambda (s) 'ok)))
  (check-clean! "Chez error"))

;;; catchRetry#, catchSTM# outside a transaction

(check! "catchRetry outside: Chez error"
        (guard (c [(error? c) #t])
          (or-else (lambda (s) 1) (lambda (s) 2))
          #f))
(check! "catchSTM outside: Chez error"
        (guard (c [(error? c) #t])
          (catch-stm (lambda (s) 1) caught)
          #f))
(check-clean! "outside")

;;; 10000 transactions in a row

(let ([tv (prim:newTVar^ 0)])
  (let loop ([n 10000])
    (unless (= n 0)
      (atomically (lambda (s) (write! tv (+ 1 (read-tv tv)))))
      (loop (- n 1))))
  (check-equal! "10000 transactions" 10000 (prim:readTVarIO^ tv))
  (check-clean! "10000 transactions"))

;;; One transaction over 10000 TVars: the log is linear, as GHC's
;;; get_entry_for, so this is O(n²). About 0.2 s; the bound is loose.

(let* ([tvs (let loop ([n 10000] [acc '()])
              (if (= n 0) acc (loop (- n 1) (cons (prim:newTVar^ n) acc))))]
       [t0 (real-time)])
  (atomically (lambda (s) (for-each (lambda (tv) (write! tv (+ 1 (read-tv tv)))) tvs)))
  (check! "10000 TVars: within 10 s" (< (- (real-time) t0) 10000))
  (check! "10000 TVars: all written"
          (let loop ([tvs tvs] [n 1])
            (or (null? tvs)
                (and (= (prim:readTVarIO^ (car tvs)) (+ n 1)) (loop (cdr tvs) (+ n 1))))))
  (check-clean! "10000 TVars"))

;;; Validation: another thread commits between a read and the commit

;; The child's commit lands while main yields inside the transaction.
;; The switch-in validation finds it invalid, and it runs again at
;; once, with the new value (D288): the rest of run 1 never runs.
;; rt-stm-async.ss has the commit-time case.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [after-yield? #f]
       [n (restart-count)]
       [r (atomically
           (lambda (s)
             (set! runs (+ runs 1))
             (let ([x (read-tv tv)])
               (when (= runs 1)
                 (commit-elsewhere! tv 10)
                 (set! after-yield? #t))
               (write! tv (+ x 1))
               x)))])
  (check-equal! "re-run: restarted at the yield" '(#f 1)
                (list after-yield? (- (restart-count) n)))
  (check-equal! "re-run: two runs, the second saw 10" '(2 10) (list runs r))
  (check-equal! "re-run: no write lost" 11 (prim:readTVarIO^ tv))
  (check! "re-run: join" (join!))
  (check-clean! "re-run"))

;; A blind write is validated too: its entry keeps the value seen at
;; the write, as GHC's. Two runs, ours wins.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0])
  (atomically
   (lambda (s)
     (set! runs (+ runs 1))
     (write! tv 1)
     (when (= runs 1) (commit-blocking! tv 10))
     0))
  (check-equal! "blind write: two runs, ours wins" '(2 1)
                (list runs (prim:readTVarIO^ tv)))
  (check! "blind write: join" (join!))
  (check-clean! "blind write"))

;; 1000 forced re-runs at the commit: one frame each time, so the
;; re-run is a tail call.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [most 0])
  (atomically
   (lambda (s)
     (set! runs (+ runs 1))
     (set! most (max most (length (thread-handlers me))))
     (read-tv tv)
     (when (<= runs 1000) (commit-blocking! tv runs))
     0))
  (check-equal! "1000 re-runs: runs" 1001 runs)
  (check-equal! "1000 re-runs: one frame" 1 most)
  (check! "1000 re-runs: join" (join!))
  (check-clean! "1000 re-runs"))

;;; readTVarIO# gives the committed value

(let* ([tv (prim:newTVar^ 0)]
       [inside #f]
       [seen-by-child #f])
  (atomically
   (lambda (s)
     (write! tv 7)
     (set! inside (prim:readTVarIO^ tv))
     (prim:fork^ (act (lambda () (set! seen-by-child (prim:readTVarIO^ tv)))))
     (prim:yield^)
     0))
  (check-equal! "readTVarIO#: inside, the committed value" 0 inside)
  (check-equal! "readTVarIO#: another thread, mid-transaction" 0 seen-by-child)
  (check-equal! "readTVarIO#: after" 7 (prim:readTVarIO^ tv))
  (check! "readTVarIO#: join" (join!))
  (check-clean! "readTVarIO#"))

;;; The levels (GHC #7493)

;; An outer write, an inner read and the inner level's commit: the
;; outer write stays.
(let ([tv (prim:newTVar^ 0)])
  (check-equal! "levels: inner read of an outer write" 1
                (atomically
                 (lambda (s)
                   (write! tv 1)
                   (or-else (lambda (s) (read-tv tv)) (lambda (s) 'alt)))))
  (check-equal! "levels: the outer write stays" 1 (prim:readTVarIO^ tv))
  (check-clean! "levels: inner read"))

;; An inner write back to the original value wins over the outer
;; write.
(let ([tv (prim:newTVar^ 0)])
  (atomically
   (lambda (s)
     (write! tv 3)
     (catch-stm (lambda (s) (write! tv 0) 0) caught)))
  (check-equal! "levels: inner write back to the original" 0 (prim:readTVarIO^ tv))
  (check-clean! "levels: write back"))

;; Two levels deep: the innermost write, merged twice.
(let ([tv (prim:newTVar^ 0)])
  (check-equal! "levels: two deep" '(1 2)
                (atomically
                 (lambda (s)
                   (write! tv 1)
                   (or-else (lambda (s)
                              (let ([a (read-tv tv)])
                                (catch-stm (lambda (s) (write! tv 2) 0) caught)
                                (list a (read-tv tv))))
                            (lambda (s) 'alt)))))
  (check-equal! "levels: two deep, after" 2 (prim:readTVarIO^ tv))
  (check-clean! "levels: two deep"))

;;; The read set of an aborted level goes to the parent

;; orElse: first reads tv and retries. A commit elsewhere changes tv
;; during alt: the transaction must run again.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0])
  (atomically
   (lambda (s)
     (set! runs (+ runs 1))
     (or-else (lambda (s) (read-tv tv) (retry))
              (lambda (s) (when (= runs 1) (commit-elsewhere! tv 1)) 0))))
  (check-equal! "read set: orElse" 2 runs)
  (check! "read set: orElse, join" (join!))
  (check-clean! "read set: orElse"))

;; catchSTM: code reads tv and raises; the handler sees a commit
;; elsewhere.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0])
  (atomically
   (lambda (s)
     (set! runs (+ runs 1))
     (catch-stm (lambda (s) (read-tv tv) (prim:raiseIO^ 'e))
                (lambda (e s) (when (= runs 1) (commit-elsewhere! tv 1)) 0))))
  (check-equal! "read set: catchSTM" 2 runs)
  (check! "read set: catchSTM, join" (join!))
  (check-clean! "read set: catchSTM"))

;; A catchSTM# level that a retry passes: its reads go up too.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0])
  (atomically
   (lambda (s)
     (set! runs (+ runs 1))
     (or-else (lambda (s) (catch-stm (lambda (s) (read-tv tv) (retry)) caught))
              (lambda (s) (when (= runs 1) (commit-elsewhere! tv 1)) 0))))
  (check-equal! "read set: catchSTM passed by a retry" 2 runs)
  (check! "read set: passed, join" (join!))
  (check-clean! "read set: passed"))

;;; Condemned levels (white-box)
;;;
;;; A merge finds two entries for one TVar with different expected
;;; values. With one capability and only primops this can't happen:
;;; a level's entry is copied down, never read fresh below it. So the
;;; tests make it: the child level reads tv, then the test puts the
;;; trec back to the parent for a while, another thread commits, the
;;; parent reads the new value, and the child level comes back.

;; The child returns: its merge condemns the parent, and the parent's
;; merge condemns the top. Without that the commit would be valid
;; (tv holds the parent's expected value) and write the child's stale
;; read back.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0])
  (atomically
   (lambda (s)
     (set! runs (+ runs 1))
     (or-else
      (lambda (s)
        (let ([p (thread-trec me)])
          (or-else
           (lambda (s)
             (read-tv tv)
             (when (= runs 1)
               (let ([c (thread-trec me)])
                 (thread-trec-set! me p)
                 (commit-elsewhere! tv 5)
                 (read-tv tv)
                 (thread-trec-set! me c)))
             0)
           (lambda (s) 'alt))))
      (lambda (s) 'alt))))
  (check-equal! "condemned: merge, re-run" 2 runs)
  (check-equal! "condemned: merge, no stale write" 5 (prim:readTVarIO^ tv))
  (check! "condemned: merge, join" (join!))
  (check-clean! "condemned: merge"))

;; The child retries: its read merge condemns the parent.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0])
  (atomically
   (lambda (s)
     (set! runs (+ runs 1))
     (let ([p (thread-trec me)])
       (or-else
        (lambda (s)
          (read-tv tv)
          (when (= runs 1)
            (let ([c (thread-trec me)])
              (thread-trec-set! me p)
              (commit-elsewhere! tv 5)
              (read-tv tv)
              (thread-trec-set! me c)))
          (retry))
        (lambda (s) 0)))))
  (check-equal! "condemned: abort, re-run" 2 runs)
  (check! "condemned: abort, join" (join!))
  (check-clean! "condemned: abort"))

;;; An exception reaching atomically# validates first

;; The raise comes from a stale read: the transaction runs again and
;; commits. No exception gets out.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [r (catch (lambda (s)
                   (atomically
                    (lambda (s)
                      (set! runs (+ runs 1))
                      (let ([x (read-tv tv)])
                        (when (= runs 1) (commit-blocking! tv 1))
                        (when (= x 0) (prim:raiseIO^ 'stale))
                        (write! tv 2)
                        'ok))))
                 caught)])
  (check-equal! "invalid raise: re-run, committed" '(ok 2 2)
                (list r runs (prim:readTVarIO^ tv)))
  (check! "invalid raise: join" (join!))
  (check-clean! "invalid raise"))

;; A shared thunk raising in the invalid run keeps the raise code: the
;; re-run forces it again and gets the same exception, without
;; running its code again (as GHC).
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [code-runs 0]
       [boom (make-thunk1 (lambda (self fv1)
                            (set! code-runs (+ code-runs 1))
                            (when (= runs 1) (commit-blocking! tv 1))
                            (prim:raise^ 'boom))
                          0)]
       [r (atomically
           (lambda (s)
             (set! runs (+ runs 1))
             (read-tv tv)
             (if (= runs 1)
                 (whnf boom)
                 (catch-stm (lambda (s) (whnf boom)) (lambda (e s) (list 'caught e))))))])
  (check-equal! "invalid raise, thunk: the re-run caught it" '(caught boom) r)
  (check-equal! "invalid raise, thunk: runs, code runs" '(2 1) (list runs code-runs))
  (check! "invalid raise, thunk: join" (join!))
  (check-clean! "invalid raise, thunk"))

;; A raise under mask_ in an invalid run: the re-run starts at the
;; mask of the push.
(let* ([tv (prim:newTVar^ 0)]
       [masks '()])
  (atomically
   (lambda (s)
     (set! masks (cons (thread-mask me) masks))
     (read-tv tv)
     (when (= (length masks) 1)
       (prim:maskAsyncExceptions^
        (lambda (s) (commit-blocking! tv 1) (prim:raiseIO^ 'x))))
     0))
  (check-equal! "invalid raise, mask_: the re-run at 0" '(0 0) masks)
  (check! "invalid raise, mask_: join" (join!))
  (check-clean! "invalid raise, mask_"))

(let* ([tv (prim:newTVar^ 0)]
       [masks '()])
  (prim:maskUninterruptible^
   (lambda (s)
     (atomically
      (lambda (s)
        (set! masks (cons (thread-mask me) masks))
        (read-tv tv)
        (when (= (length masks) 1)
          (commit-blocking! tv 1)
          (prim:raiseIO^ 'x))
        0))))
  (check-equal! "invalid raise, mask 1: the re-run at 1" '(1 1) masks)
  (check! "invalid raise, mask 1: join" (join!))
  (check-clean! "invalid raise, mask 1"))

;;; A retry reaching atomically# validates first

(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [r (catch (lambda (s)
                   (atomically
                    (lambda (s)
                      (set! runs (+ runs 1))
                      (when (= (read-tv tv) 0)
                        (when (= runs 1) (commit-blocking! tv 1))
                        (retry))
                      'ok)))
                 caught)])
  (check-equal! "invalid retry: re-run" '(ok 2) (list r runs))
  (check! "invalid retry: join" (join!))
  (check-clean! "invalid retry"))

;;; The wait (Note [The wait])

;; Producer and consumer over a one-slot TVar: 1000 items, in order,
;; none lost.
(let* ([slot (prim:newTVar^ 'none)]
       [got '()]
       [done? #f])
  (spawn (lambda ()
           (let loop ([i 1])
             (when (<= i 1000)
               (atomically (lambda (s)
                             (unless (eq? (read-tv slot) 'none) (retry))
                             (write! slot i)))
               (loop (+ i 1))))))
  (spawn (lambda ()
           (let loop ([n 0])
             (when (< n 1000)
               (let ([v (atomically (lambda (s)
                                      (let ([v (read-tv slot)])
                                        (when (eq? v 'none) (retry))
                                        (write! slot 'none)
                                        v)))])
                 (set! got (cons v got))
                 (loop (+ n 1)))))
           (set! done? #t)))
  (check! "producer/consumer: join" (join!))
  (check! "producer/consumer: done" done?)
  (check-equal! "producer/consumer: in order" (map add1 (iota 1000)) (reverse got))
  (check-equal! "producer/consumer: sum" 500500 (apply + got))
  (check-equal! "producer/consumer: no watcher left" '(0) (counts slot))
  (check-clean! "producer/consumer"))

;; orElse: both branches retry, so the thread waits on what both read
;; (the first branch's reads merge into the top level). A commit to
;; another TVar wakes nothing; one to a, read by the first branch
;; only, wakes it.
(let* ([a (prim:newTVar^ 0)]
       [b (prim:newTVar^ 0)]
       [other (prim:newTVar^ 0)]
       [l (new-log)]
       [c (spawn-tx l (lambda (s)
                        (or-else (lambda (s) (list 'first (await a)))
                                 (lambda (s) (list 'alt (await b))))))])
  (check! "orElse wait: waits" (waits? c))
  (check-equal! "orElse wait: on a and b" '(1 1 0) (counts a b other))
  (set-tv! other 1)
  (prim:yield^)
  (check! "orElse wait: another TVar wakes nothing" (waiting? c))
  (set-tv! a 5)
  (check! "orElse wait: join" (join!))
  (check-equal! "orElse wait: the first branch" '((first 5)) (logged l))
  (check-equal! "orElse wait: no watcher left" '(0 0) (counts a b))
  (check-clean! "orElse wait"))

;; Three waiters on one TVar, one commit: they run oldest first
;; (unpark_waiters_on).
(let* ([tv (prim:newTVar^ 0)]
       [order (new-log)])
  (define (waiter tag)
    (spawn (lambda () (atomically (lambda (s) (await tv))) (log! order tag))))
  (let ([c1 (waiter 1)])
    (check! "wake order: 1 waits" (waits? c1))
    (let ([c2 (waiter 2)])
      (check! "wake order: 2 waits" (waits? c2))
      (let ([c3 (waiter 3)])
        (check! "wake order: 3 waits" (waits? c3))
        (check-equal! "wake order: three nodes" '(3) (counts tv))
        (set-tv! tv 1)
        (check-equal! "wake order: all woken, queue empty" '(0 0 0 (0))
                      (list (thread-status c1) (thread-status c2) (thread-status c3)
                            (counts tv))))))
  (check! "wake order: join" (join!))
  (check-equal! "wake order: oldest first" '(1 2 3) (logged order))
  (check-clean! "wake order"))

;; Only updates wake: a commit that writes the same value (eq?) back
;; wakes nobody.
(let* ([tv (prim:newTVar^ 0)]
       [c (spawn (lambda () (atomically (lambda (s) (await tv)))))])
  (check! "same value: waits" (waits? c))
  (set-tv! tv 0)
  (prim:yield^)
  (check-equal! "same value: still waits, one node" '(#t (1))
                (list (waiting? c) (counts tv)))
  (set-tv! tv 2)
  (check! "same value: join" (join!))
  (check-clean! "same value"))

;; stmReWait: woken, then tv is put back before the thread runs. It
;; validates again and waits again, with no Haskell code run.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [c (spawn (lambda ()
                   (atomically (lambda (s) (set! runs (+ runs 1)) (await tv)))))])
  (check! "re-wait: waits" (waits? c))
  (set-tv! tv 1)
  (check-equal! "re-wait: woken" status-running (thread-status c))
  (set-tv! tv 0)
  (check! "re-wait: waits again" (waits? c))
  (check-equal! "re-wait: the body ran once, one node" '(1 (1)) (list runs (counts tv)))
  (set-tv! tv 2)
  (check! "re-wait: join" (join!))
  (check-equal! "re-wait: ran again once woken for real" 2 runs)
  (check-clean! "re-wait"))

;; Waiting on x and y, woken through x: off y's queue at the wake,
;; before it runs.
(let* ([x (prim:newTVar^ 0)]
       [y (prim:newTVar^ 0)]
       [l (new-log)]
       [c (spawn-tx l (lambda (s)
                        (if (zeros? x y) (retry) 'go)))])
  (check! "x and y: waits" (waits? c))
  (check-equal! "x and y: on both" '(1 1) (counts x y))
  (set-tv! x 1)
  (check-equal! "x and y: woken, off both queues" '(0 0 0)
                (cons (thread-status c) (counts x y)))
  (check! "x and y: join" (join!))
  (check-equal! "x and y: the value" '(go) (logged l))
  (check-clean! "x and y"))

;; The sweep keeps other threads' live nodes. A waits on x and y, B
;; on y only: a commit to x wakes A, and B stays on y.
(let* ([x (prim:newTVar^ 0)]
       [y (prim:newTVar^ 0)]
       [la (new-log)]
       [lb (new-log)]
       [a (spawn-tx la (lambda (s)
                         (if (zeros? x y) (retry) 'a)))])
  (check! "sweep, one trec: A waits" (waits? a))
  (let ([b (spawn-tx lb (lambda (s) (await y)))])
    (check! "sweep, one trec: B waits" (waits? b))
    (check-equal! "sweep, one trec: the nodes" '(1 2) (counts x y))
    (set-tv! x 1)
    (check-equal! "sweep, one trec: B still on y, waiting" '(0 1 #t)
                  (append (counts x y) (list (waiting? b))))
    (set-tv! y 1)
    (check! "sweep, one trec: join" (join!))
    (check-equal! "sweep, one trec: the values" '((a) (1))
                  (list (logged la) (logged lb))))
  (check-clean! "sweep, one trec"))

;; The same through the hash set: A on x and y, B on x, y and z, C on
;; z. A commit to x wakes A and B; C stays on z.
(let* ([x (prim:newTVar^ 0)]
       [y (prim:newTVar^ 0)]
       [z (prim:newTVar^ 0)]
       [la (new-log)]
       [lb (new-log)]
       [lc (new-log)]
       [a (spawn-tx la (lambda (s)
                         (if (zeros? x y) (retry) 'a)))])
  (check! "sweep, two trecs: A waits" (waits? a))
  (let ([b (spawn-tx lb (lambda (s)
                          (if (zeros? x y z) (retry) 'b)))])
    (check! "sweep, two trecs: B waits" (waits? b))
    (let ([c (spawn-tx lc (lambda (s) (await z)))])
      (check! "sweep, two trecs: C waits" (waits? c))
      (check-equal! "sweep, two trecs: the nodes" '(2 2 2) (counts x y z))
      (set-tv! x 1)
      (check-equal! "sweep, two trecs: C still on z, waiting" '(0 0 1 #t)
                    (append (counts x y z) (list (waiting? c))))
      (set-tv! z 1)
      (check! "sweep, two trecs: join" (join!))
      (check-equal! "sweep, two trecs: the values" '((a) (b) (1))
                    (list (logged la) (logged lb) (logged lc)))))
  (check-clean! "sweep, two trecs"))

;;; killThread# of a thread that waits in retry

;; Mask 0: off its queues at once, caught, nothing committed.
(let* ([tv (prim:newTVar^ 0)]
       [w (prim:newTVar^ 0)]
       [l (new-log)]
       [c (spawn-tx l (lambda (s) (write! w 1) (await tv)))])
  (check! "kill, mask 0: waits" (waits? c))
  (check-equal! "kill, mask 0: on tv and w" '(1 1) (counts tv w))
  (check-equal! "kill, mask 0: 0" 0 (kill c 'kill))
  (check-equal! "kill, mask 0: off both queues" '(0 0) (counts tv w))
  (check! "kill, mask 0: join" (join!))
  (check-equal! "kill, mask 0: caught" '((caught kill)) (logged l))
  (check-equal! "kill, mask 0: nothing committed" 0 (prim:readTVarIO^ w))
  (check-clean! "kill, mask 0"))

;; Mask 2: interruptible, so delivered.
(let* ([tv (prim:newTVar^ 0)]
       [l (new-log)]
       [c (spawn (lambda ()
                   (log! l (catch (lambda (s)
                                    (prim:maskAsyncExceptions^
                                     (lambda (s) (atomically (lambda (s) (await tv))))))
                                  caught))))])
  (check! "kill, mask 2: waits" (waits? c))
  (check-equal! "kill, mask 2: masked" 2 (thread-mask c))
  (check-equal! "kill, mask 2: 0" 0 (kill c 'kill))
  (check! "kill, mask 2: join" (join!))
  (check-equal! "kill, mask 2: caught, off the queue" '(((caught kill)) (0))
                (list (logged l) (counts tv)))
  (check-clean! "kill, mask 2"))

;; Mask 1: the thrower blocks (12). A commit wakes the target, which
;; runs again and commits; the exception comes at the mask's end, and
;; then the thrower wakes.
(let* ([tv (prim:newTVar^ 0)]
       [w (prim:newTVar^ 0)]
       [l (new-log)]
       [b-got #f]
       [a (spawn (lambda ()
                   (log! l (catch (lambda (s)
                                    (prim:maskUninterruptible^
                                     (lambda (s)
                                       (atomically (lambda (s) (await tv) (write! w 1)))
                                       (log! l 'committed)
                                       0)))
                                  caught))))])
  (check! "kill, mask 1: waits" (waits? a))
  (let ([b (spawn (lambda () (set! b-got (kill a 'kill)) (log! l 'thrower)))])
    (check! "kill, mask 1: the thrower blocks"
            (wait-until (lambda () (= (thread-status b) status-blocked-on-msg-throw-to))))
    (check! "kill, mask 1: the target still waits" (waiting? a))
    (set-tv! tv 1)
    (check! "kill, mask 1: join" (join!))
    (check-equal! "kill, mask 1: commit, then the exception, then the thrower"
                  '(committed (caught kill) thrower) (logged l))
    (check-equal! "kill, mask 1: committed, the thrower got 0" '(1 0)
                  (list (prim:readTVarIO^ w) b-got)))
  (check-clean! "kill, mask 1"))

;; No frame: it dies at once.
(let* ([tv (prim:newTVar^ 0)]
       [c (spawn (lambda () (atomically (lambda (s) (await tv)))))])
  (check! "kill, no frame: waits" (waits? c))
  (check-equal! "kill, no frame: 0" 0 (kill c 'kill))
  (check-equal! "kill, no frame: died at once, off the queue" (list status-died '(0))
                (list (thread-status c) (counts tv)))
  (check! "kill, no frame: join" (join!))
  (check-clean! "kill, no frame"))

;; GHC's T9379: mask_ (forkIO (atomically retry-ish)), killed before
;; it runs. The thrower blocks; the target delivers at block!'s entry,
;; dies (no frame), and the thrower gets 0.
(let* ([tv (prim:newTVar^ 0)]
       [a #f]
       [a-ran? #f]
       [b-saw #f]
       [b-status #f]
       [b-got #f]
       [b (spawn (lambda ()
                   (wait-until (lambda () a))
                   (set! b-saw a-ran?)
                   (set! b-got (kill a 'kill))))])
  (set! a (prim:maskAsyncExceptions^
           (lambda (s)
             (spawn (lambda ()
                      (set! a-ran? #t)
                      (set! b-status (thread-status b))
                      (atomically (lambda (s) (await tv))))))))
  (check! "T9379: join" (join!))
  (check-equal! "T9379: A not run at the throw, the thrower blocked, got 0"
                (list #f status-blocked-on-msg-throw-to 0) (list b-saw b-status b-got))
  (check-equal! "T9379: A died in its wait, off the queue" (list status-died '() '(0))
                (list (thread-status a) (thread-pending a) (counts tv)))
  (check-clean! "T9379"))

;; GHC's T5866 without the deadlock: a thunk runs atomically#, its
;; forcer is killed while waiting, so the thunk is frozen. Forced
;; again in main, the transaction runs again there.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [th (make-thunk1 (lambda (self fv1)
                          (atomically (lambda (s) (set! runs (+ runs 1)) (await tv))))
                        0)]
       [l (new-log)]
       [c (spawn (lambda () (log! l (catch (lambda (s) (whnf th)) caught))))])
  (check! "T5866: waits" (waits? c))
  (check-equal! "T5866: 0" 0 (kill c 'kill))
  (check! "T5866: join" (join!))
  (check-equal! "T5866: caught, frozen, off the queue"
                (list '((caught kill)) 'frozen '(0))
                (list (logged l) (thunk-state th) (counts tv)))
  (set-tv! tv 1)
  (check-equal! "T5866: forced in main" 1 (whnf th))
  (check-equal! "T5866: ran again, once" 2 runs)
  (check-clean! "T5866"))

;; The same, woken by a commit and killed before it runs: block!
;; gives the wake marker in the resumer, which runs fresh.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [th (make-thunk1 (lambda (self fv1)
                          (atomically (lambda (s) (set! runs (+ runs 1)) (await tv))))
                        0)]
       [l (new-log)]
       [c (spawn (lambda () (log! l (catch (lambda (s) (whnf th)) caught))))])
  (check! "T5866, woken: waits" (waits? c))
  (set-tv! tv 1)
  (check-equal! "T5866, woken: runnable" status-running (thread-status c))
  (check-equal! "T5866, woken: 0" 0 (kill c 'kill))
  (check! "T5866, woken: join" (join!))
  (check-equal! "T5866, woken: caught, frozen" (list '((caught kill)) 'frozen)
                (list (logged l) (thunk-state th)))
  (check-equal! "T5866, woken: forced in main" 1 (whnf th))
  (check-equal! "T5866, woken: ran again, once" 2 runs)
  (check-clean! "T5866, woken"))

;; Today's behaviour, not GHC's: woken, the TVar put back, then
;; killed before it runs. The thread catches and forces the frozen
;; thunk itself, so it is its own resumer: it waits again with the
;; old trec, which is still valid, and the body does not run again
;; (GHC's AP runs it again: runs would be 2). Note [The wait].
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [res #f]
       [th (make-thunk1 (lambda (self fv1)
                          (atomically (lambda (s) (set! runs (+ runs 1)) (await tv))))
                        0)]
       [c (spawn (lambda ()
                   (catch (lambda (s) (whnf th)) caught)
                   (set! res (whnf th))))])
  (check! "own resumer: waits" (waits? c))
  (set-tv! tv 1)
  (set-tv! tv 0)
  (check-equal! "own resumer: 0" 0 (kill c 'kill))
  (check! "own resumer: waits again" (waits? c))
  (check-equal! "own resumer: the body ran once, one node" '(1 (1))
                (list runs (counts tv)))
  (set-tv! tv 5)
  (check! "own resumer: join" (join!))
  (check-equal! "own resumer: ran again when woken, the value" '(2 5) (list runs res))
  (check-clean! "own resumer"))

;; An empty read set waits too: for good, unless the thread is found
;; unreachable (D295). The hook gives #t with no node, so a kill
;; works.
(let* ([l (new-log)]
       [c (spawn-tx l (lambda (s) (retry)))])
  (check! "empty read set: waits" (waits? c))
  (check-equal! "empty read set: 0" 0 (kill c 'kill))
  (check! "empty read set: join" (join!))
  (check-equal! "empty read set: caught" '((caught kill)) (logged l))
  (check-clean! "empty read set"))

;;; The hook

;; On a waiter: #t, off both queues. On a running thread or an MVar
;; waiter: #f.
(let* ([x (prim:newTVar^ 0)]
       [y (prim:newTVar^ 0)]
       [l (new-log)]
       [c (spawn-tx l (lambda (s) (read-tv x) (read-tv y) (retry)))])
  (check! "hook: waits" (waits? c))
  (disable-interrupts)
  (let* ([r (remove-from-tvar-queues! c)]
         [after (counts x y)]
         [r-me (remove-from-tvar-queues! me)])
    (enable-interrupts)
    (check-equal! "hook: a waiter, #t, off both queues; main #f" '(#t (0 0) #f)
                  (list r after r-me)))
  (check-equal! "hook: a kill still works" 0 (kill c 'kill))
  (check! "hook: join" (join!))
  (check-equal! "hook: caught" '((caught kill)) (logged l))
  (check-clean! "hook"))

(let* ([m (prim:newMVar^)]
       [t (spawn (lambda () (prim:takeMVar^ m)))])
  (check! "hook: an MVar waiter blocks"
          (wait-until (lambda () (= (thread-status t) status-blocked-on-mvar))))
  (disable-interrupts)
  (let ([r (remove-from-tvar-queues! t)])
    (enable-interrupts)
    (check-equal! "hook: an MVar waiter, #f" #f r))
  (prim:putMVar^ m 0)
  (check! "hook: MVar join" (join!)))

;;; Cost

;; 10000 waiters on x and y: one commit to x wakes them all, and
;; leaves both queues empty. The sweep walks y's queue once (a removal
;; per thread would walk it 10000 times).
(let* ([x (prim:newTVar^ 0)]
       [y (prim:newTVar^ 0)]
       [n 10000]
       [done 0])
  (do ([i 0 (+ i 1)]) ((= i n))
    (spawn (lambda ()
             (atomically (lambda (s)
                           (when (zeros? x y) (retry))
                           0))
             (set! done (+ done 1)))))
  (check! "10000 waiters: all wait"
          (wait-until (lambda () (equal? (counts x y) (list n n)))))
  (let ([t0 (real-time)])
    (set-tv! x 1)
    (check! "10000 waiters: the commit within 2 s" (< (- (real-time) t0) 2000)))
  (check-equal! "10000 waiters: queues empty" '(0 0) (counts x y))
  (check! "10000 waiters: join" (join!))
  (check-equal! "10000 waiters: all ran" n done)
  (check-clean! "10000 waiters"))

;; GHC's UnliftedTVar2 shape: main commits 100000 increments and
;; yields after each; the child waits for the last one. It is woken
;; and runs again each time, in constant stack.
(let* ([tv (prim:newTVar^ 0)]
       [n 100000]
       [runs 0]
       [words '()]
       [r #f]
       [c (spawn (lambda ()
                   (set! r (atomically
                            (lambda (s)
                              (set! runs (+ runs 1))
                              (when (and internal? (memv runs (list 2 (+ n 1))))
                                (set! words (cons (stack-words) words)))
                              (let ([v (read-tv tv)])
                                (if (< v n) (retry) v)))))))])
  (check! "100000 wakes: waits" (waits? c))
  (let loop ([i 0])
    (when (< i n)
      (atomically (lambda (s) (write! tv (+ 1 (read-tv tv)))))
      (prim:yield^)
      (loop (+ i 1))))
  (check! "100000 wakes: join" (join!))
  (check-equal! "100000 wakes: the value, a run per wake" (list n (+ n 1)) (list r runs))
  (when internal?
    (check! "100000 wakes: constant stack"
            (and (= (length words) 2) (<= (car words) (+ (cadr words) 100)))))
  (check-clean! "100000 wakes"))

;;; D103: a thread that waits on a TVar only it holds can be collected

(define (waiting-alone)
  (weak-cons (spawn (lambda () (atomically (lambda (s) (await (prim:newTVar^ 0)))))) '()))

(let ([w (waiting-alone)])
  (prim:yield^)
  (check-equal! "D103: waits" status-blocked-on-stm (thread-status (car w)))
  (check! "D103: the thread is collected" (thread-gone? w))
  ;; The live count still has it.
  (reset!)
  (check-equal! "D103: live 1 after the reset" 1 (live-thread-count)))

;;; A deadlock with no collection, and the stale node
;;; rt-util holds main (me), so no step would find it anyway.

;; Main waits with nothing to run: sched's Chez error, in main's
;; stack. Its node stays: stale, dropped by the next wake, which does
;; not wake main.
(let* ([tv (prim:newTVar^ 0)]
       [msg (guard (c [(error? c) (condition-message c)])
              (atomically (lambda (s) (await tv)))
              #f)])
  (check-equal! "deadlock: the error"
                "no threads to run: infinite loop or deadlock?" msg)
  (check! "deadlock: interrupts on" (interrupts-on?))
  (reset!)
  (check! "deadlock: main is current" (eq? (current-thread) me))
  (check-equal! "deadlock: main's status" status-running (thread-status me))
  (check-equal! "stale: main's node left" '(1) (counts tv))
  (set-tv! tv 1)
  (check-equal! "stale: main not woken" '(#f 0)
                (list (thread-blocked-on me) (run-queue-length)))
  (check-equal! "stale: dropped by the walk" '(0) (counts tv))
  (check-clean! "deadlock"))

;;; The end

(base-exception-handler old-handler)
(set-scheduler-quantum! old-quantum)
(check-equal! "no Chez error in a forked thread" '() child-errors)
