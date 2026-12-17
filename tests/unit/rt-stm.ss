;;; Tests for (vhc runtime stm): TVars, atomically#, retry#,
;;; catchRetry#, catchSTM# and the undo log. An rt- test: make test
;;; runs it against both variants.
;;;
;;; Every test ends with no frame, the head as it found it, mask 0
;;; and no transaction (check-clean!). A test that breaks that on
;;; purpose resets.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime stm)
        (vhc runtime control)
        (vhc runtime exception)
        (vhc runtime thunk)
        (vhc runtime thread))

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

;;; TVars outside a transaction

(let ([tv (prim:newTVar^ 1)])
  (check-equal! "tvar: read" 1 (read-tv tv))
  (check-equal! "tvar: readIO" 1 (prim:readTVarIO^ tv))
  (check-equal! "tvar: write gives one value" 1 (length (vals (lambda () (write! tv 2)))))
  (check-equal! "tvar: read after write" 2 (prim:readTVarIO^ tv))
  (check! "tvar: two are not eq?" (not (eq? tv (prim:newTVar^ 1))))
  (check-clean! "tvar"))

;; A thunk payload is stored as it is.
(let* ([forced? #f]
       [t (make-thunk1 (lambda (self fv1) (set! forced? #t) 1) 0)]
       [tv (prim:newTVar^ t)])
  (check! "tvar: thunk back" (eq? t (read-tv tv)))
  (check! "tvar: not forced" (not forced?)))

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
  (check-clean! "orElse: rollback"))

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

;; 10000 nested orElse with a raise at the bottom: each landing rolls
;; back and raises again, catchSTM# gets it.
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
;;; reset-haskell-state! clears it (the tool rule).

(let ([r (guard (c [(error? c) 'chez])
           (atomically (lambda (s) (error 'x "boom"))))])
  (check-equal! "Chez error: passes" 'chez r)
  (check! "Chez error: trec left set" (not (not (thread-trec me))))
  (reset!)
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
