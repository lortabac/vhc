;;; Tests for async exceptions inside transactions: a delivery aborts
;;; the transaction, and a thunk whose code called atomically# is
;;; frozen so that a later force runs the transaction again (Note
;;; [Delivery] in (vhc runtime sched), D290). An rt- test: make test
;;; runs it against both variants.
;;;
;;; Every test ends with no frame, the head as it found it, mask 0
;;; and no transaction (check-clean!).
;;;
;;; This file's thread is the main thread. It sets
;;; base-exception-handler like rt-sched.ss, and restores it and the
;;; quantum at the end. Every loop and wait has a bound: a broken
;;; delivery makes a check fail, not the run hang. Main throws only
;;; where the thrower does not block (rt-throwto.ss's header).
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime stm)
        (vhc runtime control)
        (vhc runtime exception)
        (vhc runtime thunk)
        (vhc runtime thread)
        (vhc runtime sched)
        (vhc runtime async)
        (only (vhc runtime mvar) prim:newMVar^ prim:takeMVar^ prim:putMVar^
              prim:tryTakeMVar^))

;;; Helpers

(define (atomically stm) (prim:atomically^ stm))
(define (read-tv tv) (prim:readTVar^ tv))
(define (write! tv v) (prim:writeTVar^ tv v))
(define (kill t e) (prim:killThread^ t e))

;; Commits tv := v in the current thread.
(define (set-tv! tv v) (atomically (lambda (s) (write! tv v))))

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

(set-scheduler-quantum! long-quantum)

;; Yields until (ready?) or n rounds. #t if ready.
(define (wait-for ready? n)
  (let loop ([i 0])
    (cond
      [(ready?) #t]
      [(= i n) #f]
      [else (prim:yield^) (loop (+ i 1))])))

;; Yields at most n times while (go-on?). The body of a transaction
;; that waits to be killed.
(define (spin-yield go-on? n)
  (let loop ([i 0])
    (when (and (go-on?) (< i n))
      (prim:yield^)
      (loop (+ i 1)))))

;;; unsafePerformIO (atomically ...), GHC #5866

;; x's code runs a transaction. Run 1 (in A, under a catch#) waits
;; inside until killed. The kill aborts it and freezes x with a
;; resume that runs the transaction again (run 2 of the freeze). A's
;; handler runs, A moves on and ends. Then main forces x: the
;; atomically# escape, taken in A, is called from main's stack after
;; A's stack moved past it. The transaction runs again in main, and
;; its value goes into the rest of x's code.
(let* ([tv (prim:newTVar^ 5)]
       [runs 0]
       [inside? #f]
       [x (make-thunk1
           (lambda (self fv)
             (let ([v (atomically
                       (lambda (s)
                         (set! runs (+ runs 1))
                         (let ([n (read-tv tv)])
                           (when (= runs 1)
                             (set! inside? #t)
                             (spin-yield (lambda () #t) 100000))
                           (write! tv (+ n 1))
                           n)))])
               (list 'x v)))
           0)]
       [a-got #f]
       [a (prim:fork^ (act (lambda ()
                             (set! a-got
                                   (catch (lambda (s) (whnf x))
                                          (lambda (e s) (list 'caught e)))))))])
  (check! "5866: A is inside" (wait-for (lambda () inside?) 100000))
  (check-equal! "5866: the kill gives 0" 0 (kill a 'boom))
  (check! "5866: join" (join!))
  (check-equal! "5866: A caught it" '(caught boom) a-got)
  (check-equal! "5866: x frozen, nothing committed" '(frozen 5 1)
                (list (thunk-state x) (prim:readTVarIO^ tv) runs))
  (let ([r (guard (e [(error? e) (list 'chez-error (condition-message e))])
             (whnf x))])
    (check-equal! "5866: main forced x: run 2 in main" '((x 5) 2) (list r runs))
    (check! "5866: interrupts on after" (interrupts-on?))
    (check-equal! "5866: committed once, x evaluated" '(6 evaluated)
                  (list (prim:readTVarIO^ tv) (thunk-state x)))
    (when (eq? (car r) 'chez-error)
      (thread-trec-set! me #f)
      (thread-handlers-set! me '())
      (reset!))))
(check-clean! "5866")

;; Variant: B (main here) forces x inside its own transaction. The
;; re-run is a nested atomically#: NestedAtomically in B, as GHC's
;; stg_atomically closure raises it. x then holds the raise.
(let* ([runs 0]
       [x (make-thunk1
           (lambda (self fv)
             (atomically
              (lambda (s)
                (set! runs (+ runs 1))
                (when (= runs 1) (spin-yield (lambda () #t) 100000))
                'v)))
           0)]
       [a (prim:fork^ (act (lambda ()
                             (catch (lambda (s) (whnf x)) (lambda (e s) e)))))])
  (check! "5866 nested: A is inside" (wait-for (lambda () (= runs 1)) 100000))
  (kill a 'boom)
  (check! "5866 nested: join" (join!))
  (let ([r (catch (lambda (s) (atomically (lambda (s) (whnf x))))
                  (lambda (e s) (list 'caught e)))])
    (check-equal! "5866 nested: NestedAtomically in B" '(caught NestedAtomically) r)
    (check-equal! "5866 nested: x raises it again, no run" '((caught NestedAtomically) 1)
                  (list (catch (lambda (s) (whnf x)) (lambda (e s) (list 'caught e)))
                        runs))))
(check-clean! "5866 nested")

;; Variant: a pure thunk y is under evaluation inside the transaction
;; at the kill (run 1 of the freeze, resume K). Forcing y elsewhere
;; gives its value with one run of its code. Forcing x runs the
;; transaction again, which finds y evaluated.
(let* ([killed? #f]
       [y-runs 0]
       [runs 0]
       [y (make-thunk1
           (lambda (self fv)
             (set! y-runs (+ y-runs 1))
             (spin-yield (lambda () (not killed?)) 100000)
             7)
           0)]
       [x (make-thunk1
           (lambda (self fv)
             (list 'x (atomically
                       (lambda (s)
                         (set! runs (+ runs 1))
                         (+ (whnf y) 1)))))
           0)]
       [a (prim:fork^ (act (lambda ()
                             (catch (lambda (s) (whnf x)) (lambda (e s) e)))))])
  (check! "5866 run 1: A is in y" (wait-for (lambda () (= y-runs 1)) 100000))
  (kill a 'boom)
  (set! killed? #t)
  (check! "5866 run 1: join" (join!))
  (check-equal! "5866 run 1: both frozen" '(frozen frozen)
                (list (thunk-state y) (thunk-state x)))
  (check-equal! "5866 run 1: y's value, its code ran once" '(7 1)
                (list (whnf y) y-runs))
  (check-equal! "5866 run 1: x's value, run 2 saw y" '((x 8) 2 1)
                (list (whnf x) runs y-runs)))
(check-clean! "5866 run 1")

;;; A kill aborts the transaction

;; A, at mask 0, in a transaction that wrote tv, under a catch#
;; outside. kills: the way A waits inside (yield# or the timer at
;; -C0). Main kills it: aborted, nothing committed, A's catch# gets
;; it, A's trec and frames are clean after.
(define (kill-inside! label spin)
  (let* ([tv (prim:newTVar^ 0)]
         [inside? #f]
         [after? #f]
         [state #f]
         [a (prim:fork^
             (act (lambda ()
                    (let ([r (catch (lambda (s)
                                      (atomically
                                       (lambda (s)
                                         (write! tv 1)
                                         (set! inside? #t)
                                         (spin)
                                         (set! after? #t))))
                                    (lambda (e s) (list 'caught e)))])
                      (let ([t (current-thread)])
                        (set! state (list r (thread-trec t)
                                          (length (thread-handlers t)))))))))])
    (check! (string-append label ": A is inside") (wait-for (lambda () inside?) 100000))
    (check-equal! (string-append label ": the kill gives 0") 0 (kill a 'boom))
    (check! (string-append label ": join") (join!))
    (check-equal! (string-append label ": caught, no trec, no frame, nothing committed")
                  '(((caught boom) #f 0) #f 0)
                  (list state after? (prim:readTVarIO^ tv)))))

(kill-inside! "kill, yield#" (lambda () (spin-yield (lambda () #t) 100000)))
(check-clean! "kill, yield#")

(set-scheduler-quantum! 0)
(kill-inside! "kill, timer"
              (lambda ()
                (let loop ([i 0])
                  (when (< i 100000000) (loop (+ i 1))))))
(set-scheduler-quantum! long-quantum)
(check-clean! "kill, timer")

;;; The STM frames on the way

;; A self-kill inside a catchSTM# body: catchSTM# does not catch an
;; async exception (GHC's raiseAsync passes CATCH_STM_FRAME). The
;; catch# outside gets it.
(let* ([tv (prim:newTVar^ 0)]
       [handled? #f]
       [r (catch (lambda (s)
                   (atomically
                    (lambda (s)
                      (prim:catchSTM^ (lambda (s)
                                        (write! tv 1)
                                        (kill (current-thread) 'boom))
                                      (lambda (e s) (set! handled? #t) 'h)))))
                 (lambda (e s) (list 'caught e)))])
  (check-equal! "catchSTM#: passed, caught outside, aborted" '((caught boom) #f 0)
                (list r handled? (prim:readTVarIO^ tv))))
(check-clean! "catchSTM#")

;; The same inside catchRetry#'s first branch: the alt never runs.
(let* ([alt? #f]
       [r (catch (lambda (s)
                   (atomically
                    (lambda (s)
                      (prim:catchRetry^ (lambda (s) (kill (current-thread) 'boom))
                                        (lambda (s) (set! alt? #t) 'alt)))))
                 (lambda (e s) (list 'caught e)))])
  (check-equal! "catchRetry#: passed, caught outside" '((caught boom) #f) (list r alt?)))
(check-clean! "catchRetry#")

;; An entry pending when catchSTM# catches a raise: its landing puts
;; the mask back with restore-mask! always, and at 0 that delivers.
;; So the transaction aborts before the handler runs (GHC's
;; raiseAsync would not stop at the CATCH_STM_FRAME either).
(let* ([handled? #f]
       [r (catch (lambda (s)
                   (atomically
                    (lambda (s)
                      (prim:catchSTM^ (lambda (s)
                                        (queue-throwto! me #f 'async "async")
                                        (prim:raiseIO^ 'sync))
                                      (lambda (e s) (set! handled? #t) e)))))
                 (lambda (e s) (list 'caught e)))])
  (check-equal! "catchSTM#, pending: delivered at the landing, aborted"
                '((caught async) #f ()) (list r handled? (thread-pending me))))
(check-clean! "catchSTM#, pending")

;; A catch# inside the transaction (unsafeIOToSTM's shape), around a
;; catchSTM# whose body reads tv2 and then kills itself. The catch#
;; is the first frame that is not an STM frame: the exception lands
;; in its handler, inside the transaction (GHC's CATCH_FRAME). Only
;; the catchSTM# level is aborted, and its read of tv2 goes to the
;; top level. So the child's commit to tv2 (while main blocks, so the
;; commit is what validates) makes the transaction run again.
(let* ([tv (prim:newTVar^ 0)]
       [tv2 (prim:newTVar^ 0)]
       [m (prim:newMVar^)]
       [runs 0]
       [seen '()]
       [stm-handled? #f]
       [r (atomically
           (lambda (s)
             (set! runs (+ runs 1))
             (write! tv runs)
             (let ([h (catch (lambda (s)
                               (prim:catchSTM^
                                (lambda (s)
                                  (read-tv tv2)
                                  (when (= runs 1) (kill (current-thread) 'boom))
                                  'body)
                                (lambda (e s) (set! stm-handled? #t) 'stm)))
                             (lambda (e s)
                               (set! seen (cons (list e (and (thread-trec me) #t)
                                                      (thread-mask me))
                                                seen))
                               'handled))])
               (when (= runs 1)
                 (prim:fork^ (act (lambda () (set-tv! tv2 1) (prim:putMVar^ m 0))))
                 (prim:takeMVar^ m))
               (list h (read-tv tv)))))])
  (check-equal! "catch# inside: the handler ran inside, masked, then the commit re-ran"
                '((boom #t 2)) seen)
  (check-equal! "catch# inside: run 2 committed, catchSTM# never caught it"
                '(2 (body 2) 2 #f) (list runs r (prim:readTVarIO^ tv) stm-handled?))
  (check! "catch# inside: join" (join!)))
(check-clean! "catch# inside")

;; A self-kill is delivered whatever the mask (GHC #3279): masked
;; inside the transaction, at 1 and at 2, it still aborts it.
(define (self-kill-masked label masker)
  (let* ([tv (prim:newTVar^ 0)]
         [r (catch (lambda (s)
                     (atomically
                      (lambda (s)
                        (write! tv 1)
                        (masker (lambda (s) (kill (current-thread) 'boom))))))
                   (lambda (e s) (list 'caught e (thread-mask me))))])
    (check-equal! (string-append label ": aborted, caught outside, masked there")
                  '((caught boom 2) 0) (list r (prim:readTVarIO^ tv)))))
(self-kill-masked "self-kill, mask 2" prim:maskAsyncExceptions^)
(check-clean! "self-kill, mask 2")
(self-kill-masked "self-kill, mask 1" prim:maskUninterruptible^)
(check-clean! "self-kill, mask 1")

;;; A block inside the transaction

;; A takes an empty MVar inside the transaction (unsafeIOToSTM's
;; shape), under masker. A kill at mask 0 or 2 takes it off the queue
;; (both interruptible) and aborts the transaction.
(define (kill-blocked! label masker)
  (let* ([tv (prim:newTVar^ 0)]
         [m (prim:newMVar^)]
         [got #f]
         [a (prim:fork^
             (act (lambda ()
                    (set! got
                          (catch (lambda (s)
                                   (atomically
                                    (lambda (s)
                                      (write! tv 1)
                                      (masker (lambda (s) (prim:takeMVar^ m))))))
                                 (lambda (e s) (list 'caught e)))))))])
    (check! (string-append label ": A blocks")
            (wait-for (lambda () (= (thread-status a) status-blocked-on-mvar)) 100000))
    (check-equal! (string-append label ": the kill gives 0") 0 (kill a 'boom))
    (check! (string-append label ": join") (join!))
    (check-equal! (string-append label ": caught, aborted, the MVar still empty")
                  '((caught boom) 0 (0 0))
                  (list got (prim:readTVarIO^ tv)
                        (call-with-values (lambda () (prim:tryTakeMVar^ m)) list)))))

(kill-blocked! "blocked, mask 0" (lambda (io) (io 0)))
(check-clean! "blocked, mask 0")
(kill-blocked! "blocked, mask 2" prim:maskAsyncExceptions^)
(check-clean! "blocked, mask 2")

;; At mask 1 the thrower waits (status 12) until A's mask ends: the
;; put lets A take the MVar, the mask ends inside the transaction, and
;; the delivery there aborts it.
(let* ([tv (prim:newTVar^ 0)]
       [m (prim:newMVar^)]
       [got #f]
       [b-got #f]
       [a (prim:fork^
           (act (lambda ()
                  (set! got
                        (catch (lambda (s)
                                 (atomically
                                  (lambda (s)
                                    (write! tv 1)
                                    (prim:maskUninterruptible^
                                     (lambda (s) (prim:takeMVar^ m)))
                                    'committed)))
                               (lambda (e s) (list 'caught e)))))))])
  (check! "blocked, mask 1: A blocks"
          (wait-for (lambda () (= (thread-status a) status-blocked-on-mvar)) 100000))
  (let ([b (prim:fork^ (act (lambda () (set! b-got (kill a 'boom)))))])
    (check! "blocked, mask 1: the thrower waits"
            (wait-for (lambda () (= (thread-status b) status-blocked-on-msg-throw-to))
                      100000))
    (prim:putMVar^ m 0)
    (check! "blocked, mask 1: join" (join!))
    (check-equal! "blocked, mask 1: taken, then aborted at the mask's end"
                  '((caught boom) 0 0) (list got b-got (prim:readTVarIO^ tv)))))
(check-clean! "blocked, mask 1")

;; block!'s entry with an entry already pending, at mask 0: it is
;; delivered there, before the block, and the transaction aborts.
(let* ([tv (prim:newTVar^ 0)]
       [m (prim:newMVar^)]
       [r (catch (lambda (s)
                   (atomically
                    (lambda (s)
                      (write! tv 1)
                      (queue-throwto! me #f 'early "early")
                      (prim:takeMVar^ m))))
                 (lambda (e s) (list 'caught e)))])
  (check-equal! "block!'s entry: delivered, aborted" '((caught early) 0)
                (list r (prim:readTVarIO^ tv))))
(check-clean! "block!'s entry")

;; A wait whose resume just gives 0 (delay#): the kill must be
;; delivered at the wake, inside the transaction. If the wake let it
;; wait, the code after the delay would run and the transaction would
;; commit (review probe P5 of S03.T04b).
(let* ([tv (prim:newTVar^ 0)]
       [after? #f]
       [got #f]
       [a (prim:fork^
           (act (lambda ()
                  (set! got
                        (catch (lambda (s)
                                 (atomically
                                  (lambda (s)
                                    (write! tv 1)
                                    (prim:delay^ 2000000)
                                    (set! after? #t))))
                               (lambda (e s) (list 'caught e)))))))])
  (check! "delay#: A sleeps"
          (wait-for (lambda () (= (thread-status a) status-blocked-on-delay)) 100000))
  (check-equal! "delay#: the kill gives 0" 0 (kill a 'boom))
  (check! "delay#: join" (join!))
  (check-equal! "delay#: aborted at the wake, the code after it never ran"
                '((caught boom) #f 0) (list got after? (prim:readTVarIO^ tv))))
(check-clean! "delay#")

;;; From the transaction's end to the commit

;; An entry is pending and the timer fires after k checks, for k up
;; to 100, in a transaction that writes tv and returns. The yield
;; after it is a safe point. Each run either aborted (tv still 0, the
;; yield not reached) or committed and then delivered at the yield
;; (tv 1). Never committed with the entry lost or still pending.
(let loop ([k 1] [bad '()] [aborted 0] [committed 0])
  (if (> k 100)
      (begin
        (check-equal! "commit window: aborted or committed then delivered" '() bad)
        (check! (format "commit window: both seen (~a aborted, ~a committed)"
                        aborted committed)
                (and (> aborted 0) (> committed 0))))
      (let* ([tv (prim:newTVar^ 0)]
             [done? #f]
             [r (catch (lambda (s)
                         (prim:fork^ (act void))
                         (queue-throwto! me #f 'async "async")
                         (atomically (lambda (s) (set-timer k) (write! tv 1) 'ok))
                         (set! done? #t)
                         (prim:yield^)
                         'not-delivered)
                       (lambda (e s) e))]
             [v (prim:readTVarIO^ tv)]
             [ok? (and (eq? r 'async)
                       (null? (thread-pending me))
                       (eq? done? (= v 1)))])
        (unless ok? (thread-pending-set! me '()))
        (join!)
        (loop (+ k 1) (if ok? bad (cons (list k r v done?) bad))
              (if (= v 0) (+ aborted 1) aborted)
              (if (= v 1) (+ committed 1) committed)))))
(check-clean! "commit window")

;;; A target with only STM frames

;; A runs atomically# with no catch# around it (a tool thread) and
;; nothing under evaluation: a kill ends it at once, status died,
;; the trec cleared (raiseAsync's ATOMICALLY_FRAME, then STOP_FRAME).
(let* ([inside? #f]
       [a (prim:fork^ (act (lambda ()
                             (atomically
                              (lambda (s)
                                (set! inside? #t)
                                (spin-yield (lambda () #t) 100000))))))])
  (check! "STM frames only: A is inside" (wait-for (lambda () inside?) 100000))
  (check-equal! "STM frames only: the kill gives 0" 0 (kill a 'boom))
  (check-equal! "STM frames only: dead at once, no trec, no frame"
                (list status-died #f '())
                (list (thread-status a) (thread-trec a) (thread-handlers a)))
  (check! "STM frames only: join" (join!)))
(check-clean! "STM frames only")

;; The same, but A forces z, whose code runs the transaction: A does
;; not die at once, the first entry is raised. A second kill sees a
;; raised entry and only STM frames: A counts as dead, 0 at once. A
;; then dies at its step, and z is frozen: main forcing z runs the
;; transaction again.
(let* ([runs 0]
       [z (make-thunk1
           (lambda (self fv)
             (atomically
              (lambda (s)
                (set! runs (+ runs 1))
                (when (= runs 1) (spin-yield (lambda () #t) 100000))
                'z)))
           0)]
       [a (prim:fork^ (act (lambda () (whnf z))))])
  (check! "STM frames, a thunk: A is inside" (wait-for (lambda () (= runs 1)) 100000))
  (check-equal! "STM frames, a thunk: two kills give 0" '(0 0)
                (list (kill a 'one) (kill a 'two)))
  (check-equal! "STM frames, a thunk: not dead yet" status-running (thread-status a))
  (check! "STM frames, a thunk: join" (join!))
  (check-equal! "STM frames, a thunk: died, z frozen" (list status-died 'frozen)
                (list (thread-status a) (thunk-state z)))
  (check-equal! "STM frames, a thunk: main ran it again" '(z 2) (list (whnf z) runs)))
(check-clean! "STM frames, a thunk")

;;; The end

(base-exception-handler old-handler)
(set-scheduler-quantum! old-quantum)
(check-equal! "no Chez error in a forked thread" '() child-errors)
