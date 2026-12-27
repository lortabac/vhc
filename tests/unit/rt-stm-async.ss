;;; Tests for switches inside transactions: the timer switches there,
;;; a thread switched in after yield# or a slice's end validates its
;;; transaction, and an invalid one runs again (Note [In-flight
;;; validation] in (vhc runtime sched), D288). An rt- test: make test
;;; runs it against both variants.
;;;
;;; Every test ends with no frame, the head as it found it, mask 0
;;; and no transaction (check-clean!).
;;;
;;; This file's thread is the main thread. It sets
;;; base-exception-handler like rt-sched.ss, and restores it and the
;;; quantum at the end. Every loop and wait has a bound: a broken hook
;;; makes a check fail, not the run hang.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime stm)
        (vhc runtime control)
        (vhc runtime thunk)
        (vhc runtime thread)
        (vhc runtime sched)
        (only (vhc runtime mvar) prim:newMVar^ prim:takeMVar^ prim:putMVar^))

;;; Helpers

(define (atomically stm) (prim:atomically^ stm))
(define (read-tv tv) (prim:readTVar^ tv))
(define (write! tv v) (prim:writeTVar^ tv v))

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

;; Forks f with the timer off after: f runs at main's next switch,
;; not after fork#'s quick switch. The next switch-in! arms again.
(define (spawn-quiet f)
  (disable-interrupts)
  (let ([t (prim:fork^ (act f))])
    (set-timer 0)
    (enable-interrupts)
    t))

;; Spins n turns. A turn is a tick (a loop head).
(define (spin! n)
  (let loop ([i 0])
    (when (< i n) (loop (+ i 1)))))

;;; A commit during yield# restarts the transaction

;; The child commits to tv while main yields inside the transaction.
;; At the switch-in tv changed: the transaction runs again at once,
;; at count 0, and the rest of run 1 never runs.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [on '()]
       [after-yield? #f]
       [n (restart-count)]
       [r (atomically
           (lambda (s)
             (set! runs (+ runs 1))
             (set! on (cons (interrupts-on?) on))
             (let ([x (read-tv tv)])
               (when (= runs 1)
                 (spawn-quiet (lambda () (set-tv! tv 10)))
                 (prim:yield^)
                 (set! after-yield? #t))
               (write! tv (+ x 1))
               x)))])
  (check-equal! "yield: two runs, the second saw 10" '(2 10) (list runs r))
  (check-equal! "yield: one restart, at the yield" '(1 #f)
                (list (- (restart-count) n) after-yield?))
  (check-equal! "yield: interrupts on in both runs" '(#t #t) on)
  (check-equal! "yield: no write lost" 11 (prim:readTVarIO^ tv))
  (check! "yield: join" (join!)))
(check-clean! "yield")

;; The child commits to another TVar: still valid, no restart.
(let* ([tv (prim:newTVar^ 0)]
       [other (prim:newTVar^ 0)]
       [runs 0]
       [n (restart-count)])
  (atomically
   (lambda (s)
     (set! runs (+ runs 1))
     (read-tv tv)
     (when (= runs 1)
       (spawn-quiet (lambda () (set-tv! other 5)))
       (prim:yield^))
     (write! tv 1)))
  (check-equal! "valid: one run, no restart, both committed" '(1 0 1 5)
                (list runs (- (restart-count) n) (prim:readTVarIO^ tv)
                      (prim:readTVarIO^ other)))
  (check! "valid: join" (join!)))
(check-clean! "valid")

;; The whole nest is validated: the read is in the top level, the
;; yield inside a catchSTM# level, which has no entry. Checking the
;; innermost level alone would miss it.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [n (restart-count)]
       [r (atomically
           (lambda (s)
             (set! runs (+ runs 1))
             (let ([x (read-tv tv)])
               (prim:catchSTM^
                (lambda (s)
                  (when (= runs 1)
                    (spawn-quiet (lambda () (set-tv! tv 7)))
                    (prim:yield^))
                  x)
                (lambda (e s) 'caught)))))])
  (check-equal! "nested: restarted, the second run saw 7" '(2 1 7)
                (list runs (- (restart-count) n) r))
  (check! "nested: join" (join!)))
(check-clean! "nested")

;;; No validation after a block

;; Main blocks on an MVar inside the transaction (unsafeIOToSTM's
;; shape) while the child commits. No switch-in validation after a
;; block (GHC's NotBlocked): run 1 goes on, and the commit finds it
;; invalid and runs it again.
(let* ([tv (prim:newTVar^ 0)]
       [m (prim:newMVar^)]
       [runs 0]
       [after? #f]
       [n (restart-count)]
       [r (atomically
           (lambda (s)
             (set! runs (+ runs 1))
             (let ([x (read-tv tv)])
               (when (= runs 1)
                 (spawn-quiet (lambda () (set-tv! tv 10) (prim:putMVar^ m 0)))
                 (prim:takeMVar^ m)
                 (set! after? #t))
               (write! tv (+ x 1))
               x)))])
  (check-equal! "block: run 1 went on, no restart" '(#t 0)
                (list after? (- (restart-count) n)))
  (check-equal! "block: the commit failed, two runs, the second saw 10" '(2 10)
                (list runs r))
  (check-equal! "block: no write lost" 11 (prim:readTVarIO^ tv))
  (check! "block: join" (join!)))
(check-clean! "block")

;;; Note [STM Validation]'s zombie

;; a and b start at 0, and the child commits a := 1, b := 1. Main's
;; transaction reads a, then blocks on an MVar: the child commits and
;; puts. No validation after a block, so main reads b: a /= b, values
;; that never were consistent. It loops while a /= b, (step) each
;; round, at most bound rounds. The switch-in validation must end the
;; loop: then run 2 sees 1 and 1.
(define (zombie! label step bound)
  (let* ([a (prim:newTVar^ 0)]
         [b (prim:newTVar^ 0)]
         [m (prim:newMVar^)]
         [runs 0]
         [zombie? #f]
         [stuck? #f]
         [n (restart-count)])
    (spawn-quiet (lambda ()
                   (atomically (lambda (s) (write! a 1) (write! b 1)))
                   (prim:putMVar^ m 0)))
    (let ([r (atomically
              (lambda (s)
                (set! runs (+ runs 1))
                (let ([x (read-tv a)])
                  (when (= runs 1) (prim:takeMVar^ m))
                  (let ([y (read-tv b)])
                    (let loop ([i 0])
                      (cond
                        [(eqv? x y) (list x y)]
                        [(= i bound) (set! stuck? #t) (list x y)]
                        [else (set! zombie? #t) (step) (loop (+ i 1))]))))))])
      (check-equal! (string-append label ": a zombie, the loop ended")
                    '(#t #f) (list zombie? stuck?))
      (check-equal! (string-append label ": two runs, the second saw 1 1")
                    '(2 (1 1)) (list runs r))
      (check-equal! (string-append label ": one restart") 1 (- (restart-count) n)))))

;; yield# in the loop.
(zombie! "zombie, yield#" prim:yield^ 10000)
(check! "zombie, yield#: join" (join!))
(check-clean! "zombie, yield#")

;; The timer only, at -C0: a spinner keeps a switch due at each slice
;; end. The loop calls nothing.
(let ([done? #f])
  (set-scheduler-quantum! 0)
  (spawn-quiet (lambda ()
                 (let loop ([i 0])
                   (unless (or done? (= i 10000000))
                     (prim:yield^)
                     (loop (+ i 1))))))
  (zombie! "zombie, timer" void 100000000)
  (set! done? #t)
  (set-scheduler-quantum! long-quantum)
  (check! "zombie, timer: join" (join!)))
(check-clean! "zombie, timer")

;;; What the restart drops

;; A mask_ inside the transaction (unsafeIOToSTM's shape) around the
;; yield: the restart writes the mask of the push, so run 2 starts
;; at 0 and the mask does not leak.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [masks '()])
  (atomically
   (lambda (s)
     (set! runs (+ runs 1))
     (set! masks (cons (thread-mask me) masks))
     (read-tv tv)
     (when (= runs 1)
       (spawn-quiet (lambda () (set-tv! tv 1)))
       (prim:maskAsyncExceptions^ (lambda (s) (prim:yield^))))
     0))
  (check-equal! "mask: two runs, both at mask 0" '(2 (0 0)) (list runs masks))
  (check! "mask: join" (join!)))
(check-clean! "mask")

;; A catch# inside the transaction around the yield: the restart
;; passes it (GHC's raiseAsync with no exception breaks out of a
;; CATCH_FRAME). Its handler never runs, and its frame is gone.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [frames '()]
       [handled? #f])
  (atomically
   (lambda (s)
     (set! runs (+ runs 1))
     (set! frames (cons (length (thread-handlers me)) frames))
     (read-tv tv)
     (when (= runs 1)
       (spawn-quiet (lambda () (set-tv! tv 1)))
       (catch (lambda (s) (prim:yield^)) (lambda (e s) (set! handled? #t) 0)))
     0))
  (check-equal! "catch#: two runs, one frame each, no handler" '(2 (1 1) #f)
                (list runs frames handled?))
  (check! "catch#: join" (join!)))
(check-clean! "catch#")

;;; A thunk forced inside a restarted transaction

;; y's code yields, and the child commits meanwhile. The restart
;; freezes y (run 1 of the freeze, resume K). Run 2 forces y again: it
;; resumes in main, y's code goes on from its yield, and y's value
;; comes back into run 2. y's code ran once.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [y-runs 0]
       [y (make-thunk1 (lambda (self fv1)
                         (set! y-runs (+ y-runs 1))
                         (prim:yield^)
                         42)
                       0)]
       [state #f]
       [r (atomically
           (lambda (s)
             (set! runs (+ runs 1))
             (when (= runs 1) (spawn-quiet (lambda () (set-tv! tv 1))))
             (when (= runs 2) (set! state (thunk-state y)))
             (let ([x (read-tv tv)])
               (list x (whnf y)))))])
  (check-equal! "thunk: frozen at the restart, two runs" '(frozen 2) (list state runs))
  (check-equal! "thunk: run 2 saw 1 and y's value" '(1 42) r)
  (check-equal! "thunk: y's code ran once, y evaluated" '(1 evaluated)
                (list y-runs (thunk-state y)))
  (check! "thunk: join" (join!)))
(check-clean! "thunk")

;; The same, but another thread forces y first, while run 2 yields: y
;; resumes there.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [y-runs 0]
       [y (make-thunk1 (lambda (self fv1)
                         (set! y-runs (+ y-runs 1))
                         (prim:yield^)
                         42)
                       0)]
       [got #f]
       [state #f]
       [r (atomically
           (lambda (s)
             (set! runs (+ runs 1))
             (when (= runs 1) (spawn-quiet (lambda () (set-tv! tv 1))))
             (let ([x (read-tv tv)])
               (when (= runs 2)
                 (set! state (thunk-state y))
                 (spawn-quiet (lambda () (set! got (whnf y))))
                 (prim:yield^))
               (list x (whnf y)))))])
  (check-equal! "thunk elsewhere: frozen at the restart, two runs" '(frozen 2)
                (list state runs))
  (check-equal! "thunk elsewhere: both got y's value" '((1 42) 42) (list r got))
  (check-equal! "thunk elsewhere: y's code ran once" 1 y-runs)
  (check! "thunk elsewhere: join" (join!)))
(check-clean! "thunk elsewhere")

;;; A switch inside a re-raise walk

;; A chain of n thunks, each forcing the next. The innermost puts m1
;; (the child commits to tv then), takes m2 (a block: no validation),
;; then raises. Inside a transaction that read tv, under catchSTM# or
;; a catch# (unsafeIOToSTM's shape), at -C0 with a spinner. The
;; landing's walk gives the n thunks the raise code. A slice end in
;; the middle of the walk would let the switch-in hook restart the
;; transaction (the nest is invalid) and freeze thunks that have the
;; raise code already: a Chez error in freeze-update-list!. The walk
;; and the head cut are one window, so that can't happen. (Review
;; probe of T04a, rt-probe-walk.ss.)
(define (make-chain n m1 m2)
  (let loop ([i 0]
             [inner (make-thunk1 (lambda (self fv)
                                   (prim:putMVar^ m1 0)
                                   (prim:takeMVar^ m2)
                                   (prim:raiseIO^ 'boom))
                                 0)])
    (if (= i n)
        inner
        (loop (+ i 1) (make-thunk1 (lambda (self next) (whnf next)) inner)))))

(define (walk-switch! label catcher)
  (let* ([tv (prim:newTVar^ 0)]
         [m1 (prim:newMVar^)]
         [m2 (prim:newMVar^)]
         [done? #f]
         [chain (make-chain 20000 m1 m2)])
    (set-scheduler-quantum! 0)
    (prim:fork^ (act (lambda ()
                       (let loop ([i 0])
                         (unless (or done? (= i 100000000))
                           (loop (+ i 1)))))))
    (prim:fork^ (act (lambda ()
                       (prim:takeMVar^ m1)
                       (set-tv! tv 1)
                       (prim:putMVar^ m2 0))))
    (let ([r (guard (e [(error? e) (list 'chez-error (condition-message e))])
               (atomically
                (lambda (s)
                  (read-tv tv)
                  (catcher (lambda (s) (whnf chain)) (lambda (e s) 'caught)))))])
      (set! done? #t)
      (set-scheduler-quantum! long-quantum)
      (check-equal! (string-append label ": caught, no Chez error") 'caught r)
      ;; After a Chez error: drop the stale trec and frames before the
      ;; join (its yields run the hook), and reset after it.
      (when (pair? r)
        (thread-trec-set! me #f)
        (thread-handlers-set! me '()))
      (check! (string-append label ": join") (join!))
      (when (pair? r) (reset!)))))

(walk-switch! "walk, catchSTM#" prim:catchSTM^)
(check-clean! "walk, catchSTM#")
(walk-switch! "walk, catch#" catch)
(check-clean! "walk, catch#")

;;; A catch# inside a forced thunk: no restart

;; p's code runs a catch# whose body yields while the child commits
;; to tv. The catch# frame was pushed inside p (its head is p, not the
;; atomically frame's head). A restart would freeze it, and on resume
;; its landing would write the old atomically frame back into the
;; handlers: the raise in run 2 would land there ("the trec level is
;; not on the thread's chain"). So the restart is skipped (D288), and
;; the commit catches the transaction. (Review probe of T04a, round 2,
;; rt-probe-frame.ss.)
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [n (restart-count)]
       [p (make-thunk1
           (lambda (self fv)
             (catch (lambda (s)
                      (spawn-quiet (lambda () (set-tv! tv 1)))
                      (prim:yield^)
                      'body)
                    (lambda (e s) 'handled)))
           0)]
       [r (guard (e [(error? e) (list 'chez-error (condition-message e))])
            (catch (lambda (s)
                     (atomically
                      (lambda (s)
                        (set! runs (+ runs 1))
                        (let* ([x (read-tv tv)]
                               [v (whnf p)])
                          (when (= runs 2) (prim:raiseIO^ 'after))
                          (list x v)))))
                   (lambda (e s) (list 'caught e))))])
  (check-equal! "catch# in a thunk: no restart, the commit re-ran, caught"
                (list '(caught after) 2 0) (list r runs (- (restart-count) n)))
  ;; After a Chez error: as walk-switch!.
  (let ([err? (eq? (car r) 'chez-error)])
    (when err?
      (thread-trec-set! me #f)
      (thread-handlers-set! me '()))
    (check! "catch# in a thunk: join" (join!))
    (when err? (reset!))))
(check-clean! "catch# in a thunk")

;; The same with a mask_ inside the thunk (unsafePerformIO (mask_ ...)):
;; its mask frame has head p, so the restart is skipped too (D288 (10),
;; D302). D303 (T03b) flips this row with the catch# one.
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [n (restart-count)]
       [p (make-thunk1
           (lambda (self fv)
             (prim:maskAsyncExceptions^
              (lambda (s)
                (spawn-quiet (lambda () (set-tv! tv 1)))
                (prim:yield^)
                'body)))
           0)]
       [r (guard (e [(error? e) (list 'chez-error (condition-message e))])
            (catch (lambda (s)
                     (atomically
                      (lambda (s)
                        (set! runs (+ runs 1))
                        (let* ([x (read-tv tv)]
                               [v (whnf p)])
                          (when (= runs 2) (prim:raiseIO^ 'after))
                          (list x v)))))
                   (lambda (e s) (list 'caught e))))])
  (check-equal! "mask_ in a thunk: no restart, the commit re-ran, caught"
                (list '(caught after) 2 0) (list r runs (- (restart-count) n)))
  (let ([err? (eq? (car r) 'chez-error)])
    (when err?
      (thread-trec-set! me #f)
      (thread-handlers-set! me '()))
    (check! "mask_ in a thunk: join" (join!))
    (when err? (reset!))))
(check-clean! "mask_ in a thunk")

;;; restart-transaction!'s errors

(check! "restart: count 0: a Chez error" (chez-error? restart-transaction!))
(check! "restart: count 0: interrupts on" (interrupts-on?))
(let ([n (restart-count)])
  (check! "restart: no atomically# frame: a Chez error"
          (chez-error? (lambda () (disable-interrupts) (restart-transaction!))))
  (check! "restart: no frame: interrupts on" (interrupts-on?))
  (check-equal! "restart: no frame: not counted" n (restart-count)))
(check-clean! "restart errors")

;;; conc045's shape at -C0

;; Two threads, 1000 transactions each, on two TVars: t2 := t1 + 1,
;; t1 := t2 + 1. A spin between the reads and the writes, so the timer
;; often switches inside one. No update is lost, and some transactions
;; were restarted in flight.
(define (twiddle t1 t2)
  (let loop ([i 0])
    (when (< i 1000)
      (atomically
       (lambda (s)
         (let ([v1 (read-tv t1)]
               [v2 (read-tv t2)])
           (spin! 300)
           (write! t2 (+ v1 1))
           (write! t1 (+ v2 1)))))
      (loop (+ i 1)))))

(let ([t1 (prim:newTVar^ 0)]
      [t2 (prim:newTVar^ 1)]
      [n (restart-count)])
  (set-scheduler-quantum! 0)
  (prim:fork^ (act (lambda () (twiddle t1 t2))))
  (prim:fork^ (act (lambda () (twiddle t1 t2))))
  (check! "conc045: join" (join!))
  (set-scheduler-quantum! long-quantum)
  (check-equal! "conc045: 2000, 2001" '(2000 2001)
                (list (prim:readTVarIO^ t1) (prim:readTVarIO^ t2)))
  (check! "conc045: restarted in flight" (> (restart-count) n)))
(check-clean! "conc045")

;;; The end

(base-exception-handler old-handler)
(set-scheduler-quantum! old-quantum)
(check-equal! "no Chez error in a forked thread" '() child-errors)
