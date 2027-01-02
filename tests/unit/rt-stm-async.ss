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
        (only (vhc runtime mvar) prim:newMVar^ prim:takeMVar^ prim:putMVar^)
        (only (vhc runtime async) prim:killThread^)
        (only (vhc runtime cont) prim:newPromptTag^ prim:prompt^ prim:control0^)
        (only (vhc runtime apply) apply2))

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

;; The hook in a resumer (D313). A forces y under catch#, and y's
;; code yields. Main kills A while it is queued, so A's switch-in
;; delivers and freezes y there: y's K holds the delivery branch of
;; switch-away!, before the hook. Then main reads tv in a
;; transaction and blocks on an MVar (no check after a block) while a
;; child commits tv := 1. Main forces y: the resume comes back into
;; that branch, and the hook checks main's transaction. It is
;; invalid: a restart at the force, not at the commit.
(let* ([tv (prim:newTVar^ 0)]
       [m (prim:newMVar^)]
       [y-runs 0]
       [y (make-thunk1 (lambda (self fv1)
                         (set! y-runs (+ y-runs 1))
                         (prim:yield^)
                         42)
                       0)]
       [a-result #f]
       [a (spawn-quiet (lambda ()
                         (set! a-result
                               (catch (lambda (s) (whnf y))
                                      (lambda (e s) (list 'caught e))))))])
  (prim:yield^)
  (check-equal! "resumer: y under evaluation by A" 'evaluating (thunk-state y))
  (prim:killThread^ a 'boom)
  (prim:yield^)
  (check-equal! "resumer: A caught, y frozen" '((caught boom) frozen)
                (list a-result (thunk-state y)))
  (let* ([runs 0]
         [before (restart-count)]
         [at-force #f]
         [r (atomically
             (lambda (s)
               (set! runs (+ runs 1))
               (let ([x (read-tv tv)])
                 (when (= runs 1)
                   (spawn-quiet (lambda () (set-tv! tv 1) (prim:putMVar^ m 0)))
                   (prim:takeMVar^ m)
                   (set! at-force (restart-count)))
                 (list x (whnf y)))))])
    (check-equal! "resumer: two runs, run 2 saw 1 and 42" '(2 (1 42)) (list runs r))
    (check-equal! "resumer: one restart, at the force" 1 (- (restart-count) before))
    (check-equal! "resumer: none before the force" before at-force)
    (check-equal! "resumer: y's code ran once, y evaluated" '(1 evaluated)
                  (list y-runs (thunk-state y))))
  (check! "resumer: join" (join!)))
(check-clean! "resumer")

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
;; probe of S03.T04a, rt-probe-walk.ss.)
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

;;; Helpers for frames inside forced thunks

;; "count" is the length of the handler list, "mc" the length of the
;; metacont. Both read the current thread: a row runs some code in a
;; child.
(define (mc) (length (thread-metacont (current-thread))))
(define (count) (length (thread-handlers (current-thread))))
(define (tag) (prim:newPromptTag^))
(define (prompt tg io) (prim:prompt^ tg (lambda (s) (io))))
(define (control0 tg f) (prim:control0^ tg (lambda (k s) (f k))))
(define (mk body) (make-thunk1 (lambda (self fv) (body)) 0))
(define (hcatch io h) (catch (lambda (s) (io)) (lambda (e s) (h e))))
(define (commit-later! tv v) (spawn-quiet (lambda () (set-tv! tv v))))
(define (txn f) (atomically (lambda (s) (f))))

;; Runs f under a catch# ((outer-caught e)) and a guard. A guard on
;; any condition: a broken restart can raise an assertion (car of
;; '()), not an error, and that would end the file. After a Chez
;; error, or with a transaction left (a check fails), it drops the
;; trec and the frames before the join and resets after, so the
;; next rows don't fail too.
(define (guarded label f)
  (let ([r (guard (c [(condition? c) (list 'chez-error (condition-message c))])
             (hcatch f (lambda (e) (list 'outer-caught e))))])
    (let* ([err? (and (pair? r) (eq? (car r) 'chez-error))]
           [left? (and (thread-trec me) #t)]
           [dirty? (or err? left?)])
      (check! (string-append label ": no transaction left") (not left?))
      (when dirty?
        (thread-trec-set! me #f)
        (thread-handlers-set! me '()))
      (check! (string-append label ": join") (join!))
      (when dirty? (reset!)))
    r))

;;; A catch# inside a forced thunk: kept by the restart

;; p's code runs a catch# whose body yields while the child commits
;; to tv. The catch# frame was pushed inside p (its head is p, not the
;; atomically frame's head). The restart keeps it in the frozen
;; record and the resume in run 2 puts a copy back (D303). The copy's
;; landing pops to the resumer's list, so the raise in run 2 lands at
;; the new atomically frame. (Review probe of S03.T04a, round 2,
;; rt-probe-frame.ss.)
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [n (restart-count)]
       [seen #f] ; what run 2 saw after the force
       [p (mk (lambda ()
                (hcatch (lambda () (commit-later! tv 1) (prim:yield^) 'body)
                        (lambda (e) 'handled))))]
       [r (guarded "catch# in a thunk"
            (lambda ()
              (txn (lambda ()
                     (set! runs (+ runs 1))
                     (let* ([x (read-tv tv)] [v (whnf p)])
                       (set! seen (list x v (count)))
                       (when (= runs 2) (prim:raiseIO^ 'after))
                       (list x v))))))])
  (check-equal! "catch# in a thunk: one restart, resumed, caught after"
                (list '(outer-caught after) 2 1 '(1 body 2))
                (list r runs (- (restart-count) n) seen)))
(check-clean! "catch# in a thunk")

;; The same with a mask_ inside the thunk (unsafePerformIO (mask_ ...)):
;; its mask frame has head p, so the restart keeps it too (D302, D303).
(let* ([tv (prim:newTVar^ 0)]
       [runs 0]
       [n (restart-count)]
       [seen #f] ; what run 2 saw after the force
       [p (mk (lambda ()
                (prim:maskAsyncExceptions^
                 (lambda (s) (commit-later! tv 1) (prim:yield^) 'body))))]
       [r (guarded "mask_ in a thunk"
            (lambda ()
              (txn (lambda ()
                     (set! runs (+ runs 1))
                     (let* ([x (read-tv tv)] [v (whnf p)])
                       (set! seen (list x v (count)))
                       (when (= runs 2) (prim:raiseIO^ 'after))
                       (list x v))))))])
  (check-equal! "mask_ in a thunk: one restart, resumed, caught after"
                (list '(outer-caught after) 2 1 '(1 body 2))
                (list r runs (- (restart-count) n) seen)))
(check-clean! "mask_ in a thunk")

;;; Frames inside a forced thunk: kept by the restart (D303)

;; Spike S10 case 7 and more. In each row run 1 forces a thunk p whose
;; code pushes a frame (catch#, mask, prompt#), then yields while the
;; child commits to tv: the restart freezes p with its frames, and run
;; 2 resumes it. Counts include guarded's catch#.

;; The zombie of Note [STM Validation], looping inside a catch# inside
;; a thunk the transaction forced: the restart at a yield# ends it.
;; Before D303 the restart skipped here, and the loop ran to its bound.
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
  (let ([r (guarded "restart, zombie in a thunk"
             (lambda ()
               (txn (lambda ()
                      (set! runs (+ runs 1))
                      (let ([x (read-tv a)])
                        (when (= runs 1) (prim:takeMVar^ m))
                        (let* ([y (read-tv b)]
                               [p (mk (lambda ()
                                        (hcatch
                                         (lambda ()
                                           (let loop ([i 0])
                                             (cond
                                               [(eqv? x y) (list x y)]
                                               [(= i 10000) (set! stuck? #t) (list x y)]
                                               [else
                                                (set! zombie? #t)
                                                (prim:yield^)
                                                (loop (+ i 1))])))
                                         (lambda (e) (list 'h e)))))])
                          (list (whnf p) (count))))))))])
    (check-equal! "restart, zombie in a thunk" '(#t #f 2 ((1 1) 2) 1)
                  (list zombie? stuck? runs r (- (restart-count) n)))))
(check-clean! "restart, zombie in a thunk")

;; A value: the catch# copy pops to the resumer's list.
(let* ([tv (prim:newTVar^ 0)] [runs 0] [n (restart-count)] [hs #f]
       [p (mk (lambda ()
                (hcatch (lambda () (commit-later! tv 1) (prim:yield^) 'body)
                        (lambda (e) (list 'handled e)))))]
       [r (guarded "restart, catch# in a thunk: value"
            (lambda ()
              (txn (lambda ()
                     (set! runs (+ runs 1))
                     (let* ([x (read-tv tv)] [v (whnf p)])
                       (set! hs (count))
                       (list x v))))))])
  (check-equal! "restart, catch# in a thunk: value" '((1 body) 2 1 2)
                (list r runs (- (restart-count) n) hs)))
(check-clean! "restart, catch# in a thunk: value")

;; A raise after the resume is caught by p's catch# copy.
(let* ([tv (prim:newTVar^ 0)] [runs 0] [n (restart-count)]
       [p (mk (lambda ()
                (hcatch (lambda ()
                          (commit-later! tv 1)
                          (prim:yield^)
                          (when (= runs 2) (prim:raiseIO^ 'inner))
                          'body)
                        (lambda (e)
                          (list 'handled e (prim:getMaskingState^) (count))))))]
       [r (guarded "restart, catch# in a thunk: raise inside"
            (lambda ()
              (hcatch (lambda ()
                        (txn (lambda ()
                               (set! runs (+ runs 1))
                               (let* ([x (read-tv tv)] [v (whnf p)])
                                 (list x v (count))))))
                      (lambda (e) (list 'caught e)))))])
  (check-equal! "restart, catch# in a thunk: raise inside"
                '((1 (handled inner 2 4) 3) 2 1)
                (list r runs (- (restart-count) n))))
(check-clean! "restart, catch# in a thunk: raise inside")

;; unsafePerformIO (mask_ ...): inside, after the resume, the mask is
;; the forcer's (0, D278 (5)) and the copy is on the list.
(let* ([tv (prim:newTVar^ 0)] [runs 0] [n (restart-count)]
       [p (mk (lambda ()
                (prim:maskAsyncExceptions^
                 (lambda (s)
                   (commit-later! tv 1)
                   (prim:yield^)
                   (list (prim:getMaskingState^) (count))))))]
       [r (guarded "restart, mask_ in a thunk"
            (lambda ()
              (txn (lambda ()
                     (set! runs (+ runs 1))
                     (let* ([x (read-tv tv)] [v (whnf p)])
                       (list x v (prim:getMaskingState^) (count)))))))])
  (check-equal! "restart, mask_ in a thunk" '((1 (0 3) 0 2) 2 1)
                (list r runs (- (restart-count) n))))
(check-clean! "restart, mask_ in a thunk")

;; unmask inside p, the transaction under maskUninterruptible.
(let* ([tv (prim:newTVar^ 0)] [runs 0] [n (restart-count)]
       [p (mk (lambda ()
                (prim:unmaskAsyncExceptions^
                 (lambda (s)
                   (commit-later! tv 1)
                   (prim:yield^)
                   (list (prim:getMaskingState^) (count))))))]
       [r (guarded "restart, unmask in a thunk, mask1 outside"
            (lambda ()
              (prim:maskUninterruptible^
               (lambda (s)
                 (txn (lambda ()
                        (set! runs (+ runs 1))
                        (let* ([x (read-tv tv)] [v (whnf p)])
                          (list x v (prim:getMaskingState^) (count)))))))))])
  (check-equal! "restart, unmask in a thunk, mask1 outside" '((1 (1 4) 1 3) 2 1)
                (list r runs (- (restart-count) n))))
(check-clean! "restart, unmask in a thunk, mask1 outside")

;; Nested thunks, both with a catch#: p forces q, q yields. Run 2
;; forces p: q raises, q's copy catches; then p raises, p's copy
;; catches. The two frames come back in order.
(let* ([tv (prim:newTVar^ 0)] [runs 0] [n (restart-count)]
       [q (mk (lambda ()
                (hcatch (lambda ()
                          (commit-later! tv 1)
                          (prim:yield^)
                          (when (= runs 2) (prim:raiseIO^ 'in-q))
                          'q)
                        (lambda (e) (list 'hq e (count))))))]
       [p (mk (lambda ()
                (hcatch (lambda ()
                          (let ([v (whnf q)])
                            (when (= runs 2) (prim:raiseIO^ (list 'in-p v)))
                            'p))
                        (lambda (e) (list 'hp e (count))))))]
       [r (guarded "restart, nested thunks"
            (lambda ()
              (txn (lambda ()
                     (set! runs (+ runs 1))
                     (let* ([x (read-tv tv)] [v (whnf p)])
                       (list x v (count)))))))])
  (check-equal! "restart, nested thunks" '((1 (hp (in-p (hq in-q 4)) 3) 2) 2 1)
                (list r runs (- (restart-count) n))))
(check-clean! "restart, nested thunks")

;; Nested, run 2 forces q first, then p: q's update re-freezes p
;; (refreeze!), which must keep p's catch#.
(let* ([tv (prim:newTVar^ 0)] [runs 0] [n (restart-count)]
       [q (mk (lambda ()
                (hcatch (lambda () (commit-later! tv 1) (prim:yield^) 'q)
                        (lambda (e) (list 'hq e)))))]
       [p (mk (lambda ()
                (hcatch (lambda ()
                          (let ([v (whnf q)])
                            (when (= runs 2) (prim:raiseIO^ (list 'in-p v)))
                            'p))
                        (lambda (e) (list 'hp e (count))))))]
       [r (guarded "restart, nested thunks, q first"
            (lambda ()
              (txn (lambda ()
                     (set! runs (+ runs 1))
                     (let* ([x (read-tv tv)]
                            [vq (if (= runs 2) (whnf q) 'none)]
                            [v (whnf p)])
                       (list x vq v (count)))))))])
  (check-equal! "restart, nested thunks, q first" '((1 q (hp (in-p q) 3) 2) 2 1)
                (list r runs (- (restart-count) n))))
(check-clean! "restart, nested thunks, q first")

;; Two restarts inside one thunk: the second one is inside the
;; resumed region (the run rule, no outer thunk).
(let* ([tv (prim:newTVar^ 0)] [runs 0] [n (restart-count)]
       [p (mk (lambda ()
                (hcatch (lambda ()
                          (let loop ([i 0])
                            (when (< i 2)
                              (commit-later! tv (+ i 1))
                              (prim:yield^)
                              (loop (+ i 1))))
                          (when (= runs 3) (prim:raiseIO^ 'inner))
                          'body)
                        (lambda (e) (list 'handled e (count))))))]
       [r (guarded "restart, two restarts in a thunk"
            (lambda ()
              (txn (lambda ()
                     (set! runs (+ runs 1))
                     (let* ([x (read-tv tv)] [v (whnf p)])
                       (list x v (count)))))))])
  (check-equal! "restart, two restarts in a thunk" '((2 (handled inner 3) 2) 3 2)
                (list r runs (- (restart-count) n))))
(check-clean! "restart, two restarts in a thunk")

;; The run rule with an outer thunk: q (inside p) yields twice. Runs
;; 2 and 3 force q first, then p.
(let* ([tv (prim:newTVar^ 0)] [runs 0] [n (restart-count)]
       [q (mk (lambda ()
                (hcatch (lambda ()
                          (let loop ([i 0])
                            (when (< i 2)
                              (commit-later! tv (+ i 1))
                              (prim:yield^)
                              (loop (+ i 1))))
                          'q)
                        (lambda (e) (list 'hq e)))))]
       [p (mk (lambda ()
                (hcatch (lambda ()
                          (let ([v (whnf q)])
                            (when (= runs 3) (prim:raiseIO^ (list 'in-p v)))
                            'p))
                        (lambda (e) (list 'hp e (count))))))]
       [r (guarded "restart, run rule, outer thunk"
            (lambda ()
              (txn (lambda ()
                     (set! runs (+ runs 1))
                     (let* ([x (read-tv tv)]
                            [vq (if (>= runs 2) (whnf q) 'none)]
                            [v (whnf p)])
                       (list x vq v (count)))))))])
  (check-equal! "restart, run rule, outer thunk" '((2 q (hp (in-p q) 3) 2) 3 2)
                (list r runs (- (restart-count) n))))
(check-clean! "restart, run rule, outer thunk")

;; Resumed in another thread: run 2 does not force p, then B does,
;; under its own catch#. The copy's outer is B's list.
(let* ([tv (prim:newTVar^ 0)] [runs 0] [n (restart-count)] [b-out #f]
       [p (mk (lambda ()
                (hcatch (lambda ()
                          (commit-later! tv 1)
                          (prim:yield^)
                          (when (> runs 1) (prim:raiseIO^ 'inner))
                          'body)
                        (lambda (e) (list 'handled e (count))))))]
       [r (guarded "restart, resumed in another thread"
            (lambda ()
              (txn (lambda ()
                     (set! runs (+ runs 1))
                     (let ([x (read-tv tv)])
                       (when (= runs 1) (whnf p))
                       x)))))])
  (spawn-quiet
   (lambda ()
     (let ([v (hcatch (lambda () (whnf p)) (lambda (e) (list 'b-caught e)))])
       (set! b-out (list v (count))))))
  (prim:yield^)
  (check! "restart, resumed in another thread: join B" (join!))
  (check-equal! "restart, resumed in another thread" '(1 2 1 ((handled inner 2) 0))
                (list r runs (- (restart-count) n) b-out)))
(check-clean! "restart, resumed in another thread")

;;; A prompt# frame inside the thunk too

;; A prompt# and a catch# both inside the thunk: the restart keeps
;; both.

;; catch# inside the prompt; control0# after the resume.
(let* ([tv (prim:newTVar^ 0)] [runs 0] [n (restart-count)] [tg (tag)]
       [p (mk (lambda ()
                (prompt tg
                  (lambda ()
                    (hcatch (lambda ()
                              (commit-later! tv 1)
                              (prim:yield^)
                              (control0 tg
                                (lambda (k)
                                  (list 'c (count) (mc) (prim:getMaskingState^)))))
                            (lambda (e) (list 'handled e)))))))]
       [r (guarded "restart, prompt#, catch# inside it"
            (lambda ()
              (txn (lambda ()
                     (set! runs (+ runs 1))
                     (let* ([x (read-tv tv)] [v (whnf p)])
                       (list x v (count) (mc)))))))])
  (check-equal! "restart, prompt#, catch# inside it" '((1 (c 2 0 0) 2 0) 2 1)
                (list r runs (- (restart-count) n))))
(check-clean! "restart, prompt#, catch# inside it")

;; catch# outside the prompt, inside p.
(let* ([tv (prim:newTVar^ 0)] [runs 0] [n (restart-count)] [tg (tag)]
       [p (mk (lambda ()
                (hcatch (lambda ()
                          (prompt tg
                            (lambda ()
                              (commit-later! tv 1)
                              (prim:yield^)
                              (control0 tg (lambda (k) (list 'c (count) (mc)))))))
                        (lambda (e) (list 'handled e)))))]
       [r (guarded "restart, prompt#, catch# outside it"
            (lambda ()
              (txn (lambda ()
                     (set! runs (+ runs 1))
                     (let* ([x (read-tv tv)] [v (whnf p)])
                       (list x v (count) (mc)))))))])
  (check-equal! "restart, prompt#, catch# outside it" '((1 (c 3 0) 2 0) 2 1)
                (list r runs (- (restart-count) n))))
(check-clean! "restart, prompt#, catch# outside it")

;; k taken after the resume and called inside the region.
(let* ([tv (prim:newTVar^ 0)] [runs 0] [n (restart-count)] [tg (tag)]
       [p (mk (lambda ()
                (prompt tg
                  (lambda ()
                    (hcatch (lambda ()
                              (commit-later! tv 1)
                              (prim:yield^)
                              (+ 1 (control0 tg
                                     (lambda (k) (apply2 k (lambda (s) 10) 0)))))
                            (lambda (e) (list 'handled e)))))))]
       [r (guarded "restart, prompt#, k resumed"
            (lambda ()
              (txn (lambda ()
                     (set! runs (+ runs 1))
                     (let* ([x (read-tv tv)] [v (whnf p)])
                       (list x v (count) (mc)))))))])
  (check-equal! "restart, prompt#, k resumed" '((1 11 2 0) 2 1)
                (list r runs (- (restart-count) n))))
(check-clean! "restart, prompt#, k resumed")

;; A raise in the resumed prompt body, caught by the catch# copy
;; outside the prompt: the landing cuts the metacont to the copy's
;; depth.
(let* ([tv (prim:newTVar^ 0)] [runs 0] [n (restart-count)] [tg (tag)]
       [p (mk (lambda ()
                (hcatch (lambda ()
                          (prompt tg
                            (lambda ()
                              (commit-later! tv 1)
                              (prim:yield^)
                              (prim:raiseIO^ 'in-prompt))))
                        (lambda (e) (list 'h e (mc) (count))))))]
       [r (guarded "restart, prompt#, raise inside it"
            (lambda ()
              (hcatch (lambda ()
                        (txn (lambda ()
                               (set! runs (+ runs 1))
                               (let* ([x (read-tv tv)] [v (whnf p)])
                                 (list x v (count) (mc))))))
                      (lambda (e) (list 'caught e)))))])
  (check-equal! "restart, prompt#, raise inside it" '((1 (h in-prompt 0 4) 3 0) 2 1)
                (list r runs (- (restart-count) n))))
(check-clean! "restart, prompt#, raise inside it")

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
