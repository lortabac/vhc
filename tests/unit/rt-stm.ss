;;; Tests for (vhc runtime stm): TVars, atomically#, retry#,
;;; catchRetry#, catchSTM# and the log (validation, re-runs, the
;;; nested levels). An rt- test: make test runs it against both
;;; variants.
;;;
;;; Every test ends with no frame, the head as it found it, mask 0
;;; and no transaction (check-clean!). A test that breaks that on
;;; purpose resets.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime stm)
        (vhc runtime control)
        (vhc runtime exception)
        (vhc runtime thunk)
        (vhc runtime thread)
        (only (vhc runtime sched) prim:fork^ prim:yield^))

;;; Exports

(define exports (environment-symbols (environment '(vhc runtime stm))))

(check-equal! "exports"
              (sort-symbols '(prim:atomically^ prim:retry^ prim:catchRetry^ prim:catchSTM^
                              prim:newTVar^ prim:readTVar^ prim:readTVarIO^
                              prim:writeTVar^))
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

;;; retry# reaching atomically#

(let* ([tv (prim:newTVar^ 0)]
       [h-ran? #f]
       [r (catch (lambda (s)
                   (atomically
                    (lambda (s)
                      (write! tv 1)
                      (catch-stm (lambda (s) (write! tv 2) (retry))
                                 (lambda (e s) (set! h-ran? #t) 'h)))))
                 caught)])
  (check-equal! "retry: caught" '(caught BlockedIndefinitelyOnSTM) r)
  (check-equal! "retry: writes undone" 0 (prim:readTVarIO^ tv))
  (check! "retry: catchSTM# handler never ran" (not h-ran?))
  (check-clean! "retry"))

(let ([c (raised (lambda () (atomically (lambda (s) (retry)))))])
  (check! "retry: no frame, haskell-exception?" (haskell-exception? c))
  (check-equal! "retry: payload" 'BlockedIndefinitelyOnSTM (haskell-exception-payload c))
  (check-equal! "retry: message" stm-message (condition-message c))
  (check-clean! "retry: no frame"))

;; A retry under a mask primop: atomically#'s landing puts the mask
;; back before it raises. No frame, so no catch# landing sets it.
(let ([c (raised (lambda ()
                   (atomically
                    (lambda (s) (prim:maskAsyncExceptions^ (lambda (s) (retry)))))))])
  (check-equal! "retry: mask restored" 'BlockedIndefinitelyOnSTM
                (haskell-exception-payload c))
  (check-clean! "retry: mask"))

;;; retry# outside a transaction

(let ([c (raised (lambda () (retry)))])
  (check! "retry outside: haskell-exception?" (haskell-exception? c))
  (check-equal! "retry outside: payload" 'BlockedIndefinitelyOnSTM
                (haskell-exception-payload c))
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

(let ([tv (prim:newTVar^ 0)])
  (check-equal! "orElse: alt retries to atomically#" '(caught BlockedIndefinitelyOnSTM)
                (catch (lambda (s)
                         (atomically
                          (lambda (s)
                            (or-else (lambda (s) (write! tv 1) (retry))
                                     (lambda (s) (write! tv 2) (retry))))))
                       caught))
  (check-equal! "orElse: all undone" 0 (prim:readTVarIO^ tv))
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

(let* ([b-ran 0]
       [after 0]
       [r (catch (lambda (s)
                   (atomically
                    (lambda (s)
                      (catch-stm (lambda (s)
                                   (or-else (lambda (s) (prim:raiseIO^ 'e))
                                            (lambda (s) (set! b-ran (+ b-ran 1)) 'b)))
                                 (lambda (e s) (retry))))))
                 caught)])
  (set! after (+ after 1))
  (check-equal! "after catchSTM: reaches atomically#"
                '(caught BlockedIndefinitelyOnSTM) r)
  (check-equal! "after catchSTM: b never ran" 0 b-ran)
  (check-equal! "after catchSTM: ran once" 1 after)
  (check-clean! "after catchSTM"))

;; After orElse's first returns, its escape is dead: a later retry
;; reaches atomically#, and alt never runs.
(let* ([alt-ran 0]
       [r (catch (lambda (s)
                   (atomically
                    (lambda (s)
                      (or-else (lambda (s) 'first)
                               (lambda (s) (set! alt-ran (+ alt-ran 1)) 'alt))
                      (retry))))
                 caught)])
  (check-equal! "retry after orElse: reaches atomically#"
                '(caught BlockedIndefinitelyOnSTM) r)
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
       [inner-alt 0]
       [r (catch (lambda (s)
                   (atomically
                    (lambda (s)
                      (catch (lambda (s)
                               (or-else (lambda (s) (write! tv 1) (prim:raiseIO^ 'e))
                                        (lambda (s) (set! inner-alt (+ inner-alt 1)) 0)))
                             caught)
                      (retry))))
                 caught)])
  (check-equal! "catch# in orElse: retry reaches atomically#"
                '(caught BlockedIndefinitelyOnSTM) r)
  (check-equal! "catch# in orElse: inner alt never ran, again" 0 inner-alt)
  (check-equal! "catch# in orElse: undone" 0 (prim:readTVarIO^ tv))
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

;; The child's commit lands while main yields inside the transaction:
;; the commit fails and the transaction runs again, with the new
;; value.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [ran? #f]
       [r (atomically
           (lambda (s)
             (set! runs (+ runs 1))
             (let ([x (read-tv tv)])
               (when (= runs 1) (set! ran? (commit-elsewhere! tv 10)))
               (write! tv (+ x 1))
               x)))])
  (check! "re-run: the child ran" ran?)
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
     (when (= runs 1) (commit-elsewhere! tv 10))
     0))
  (check-equal! "blind write: two runs, ours wins" '(2 1)
                (list runs (prim:readTVarIO^ tv)))
  (check! "blind write: join" (join!))
  (check-clean! "blind write"))

;; 1000 forced re-runs: one frame each time, so the re-run is a tail
;; call.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [most 0])
  (atomically
   (lambda (s)
     (set! runs (+ runs 1))
     (set! most (max most (length (thread-handlers me))))
     (read-tv tv)
     (when (<= runs 1000) (commit-elsewhere! tv runs))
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
                        (when (= runs 1) (commit-elsewhere! tv 1))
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
                            (when (= runs 1) (commit-elsewhere! tv 1))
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
        (lambda (s) (commit-elsewhere! tv 1) (prim:raiseIO^ 'x))))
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
          (commit-elsewhere! tv 1)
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
                        (when (= runs 1) (commit-elsewhere! tv 1))
                        (retry))
                      'ok)))
                 caught)])
  (check-equal! "invalid retry: re-run" '(ok 2) (list r runs))
  (check! "invalid retry: join" (join!))
  (check-clean! "invalid retry"))
