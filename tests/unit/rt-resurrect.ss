;;; Tests for unreachable threads (D295): the thread guardian, the
;;; throw by status, GHC's threads-before-weaks order (the
;;; re-decision), the reset rule. An rt- test: make test runs it
;;; against both variants.
;;;
;;; rt-weak.ss's rules hold here too. All files share one process and
;;; one guardian each for threads and weaks, so:
;;; - every thread or key that must die is made in a helper, and the
;;;   test holds it only through a weak pair;
;;; - the checks look at our own events, never at counts of cells;
;;; - the file forks and joins one thread first (the warm-up below).
;;;   In the portable variant the first thread start keeps main's
;;;   frames of that moment for good (run-in-empty-continuation in
;;;   (vhc runtime prims)): a thread a helper held then would never
;;;   be found unreachable.
;;; Leftover threads of other files are dead after run.ss's reset
;;; (the reset rule), so the step drops them.
;;;
;;; base is not loaded: the payloads are the placeholder symbols. The
;;; collect-request-handler is void while the file runs, so no
;;; collection comes in between, except in the handler-route test.
;;; A blocked thread runs its action under catch#, and logs what it
;;; caught. step! is gc-collect! in a window, as the perform*GC
;;; entries. Main is held by rt-util, so main's own resurrection is
;;; tested in a child process.
(import (chezscheme) (tests harness) (tests rt-util)
        (only (tests unit-util) run-capture scheme-command)
        (vhc runtime gc)
        (vhc runtime weak)
        (vhc runtime sched)
        (vhc runtime control)
        (vhc runtime thread)
        (vhc runtime mvar)
        (only (vhc runtime stm) prim:atomically^ prim:retry^ prim:newTVar^
              prim:readTVar^)
        (only (vhc runtime async) prim:killThread^)
        (only (vhc runtime stable) prim:makeStablePtr^ rts:hs_free_stable_ptr)
        (only (vhc runtime thunk) make-thunk1 whnf))

;;; Setup

(define child-errors '())

(define old-handler (base-exception-handler))

(define (text-of c)
  (call-with-string-output-port
   (lambda (p) (if (condition? c) (display-condition c p) (write c p)))))

;; A Chez error in a forked thread is recorded and ends the thread.
(define (report c)
  (let ([t (current-thread)])
    (if (and t (not (main-thread? t)))
        (begin
          (set! child-errors (cons (text-of c) child-errors))
          (thread-exit! status-died))
        (old-handler c))))

(base-exception-handler (lambda (c) (handle-uncaught! c report)))

(define old-quantum (scheduler-quantum))
(set-scheduler-quantum! long-quantum)

(define old-collect-handler (collect-request-handler))
(collect-request-handler void)

(define full (collect-maximum-generation))

;; One step in a window, as the perform*GC entries.
(define (step! g)
  (disable-interrupts)
  (gc-collect! g)
  (enable-interrupts))

;; What happened, oldest first.
(define events '())
(define (note! x) (set! events (cons x events)))
(define (events-now) (reverse events))
(define (clear!) (set! events '()))

;; The events sorted by their printed form: for threads whose order
;; is not fixed.
(define (sorted-events)
  (list-sort (lambda (a b) (string<? (format "~s" a) (format "~s" b))) (events-now)))

;; Runs (f) under catch#: logs (tag caught payload) if it raises.
(define (caught-by tag f)
  (catch (lambda (s) (f) 0)
         (lambda (e s) (note! (list tag 'caught e)) 0)))

;; Forks a thread that runs (f) under catch#, tagged tag. A weak pair
;; to it.
(define (fork-caught tag f)
  (weak-cons (prim:fork^ (act (lambda () (caught-by tag f)))) '()))

;; A thread that blocks on an MVar only it holds.
(define (blocked-alone tag)
  (fork-caught tag (lambda () (prim:takeMVar^ (prim:newMVar^)))))

(define (deref w) (vals (lambda () (prim:deRefWeak^ w))))

(define mvar-payload 'BlockedIndefinitelyOnMVar)
(define stm-payload 'BlockedIndefinitelyOnSTM)
(define loop-payload 'NonTermination)

;; The warm-up: see the header.
(prim:fork^ (act void))
(join!)

;;; 1. A thread blocked on a dropped MVar

(clear!)
(let ([w (blocked-alone 'a)])
  (prim:yield^)
  (check-equal! "dropped MVar: blocked" status-blocked-on-mvar (thread-status (car w)))
  (step! full)
  (check! "dropped MVar: joined" (join!))
  (check-equal! "dropped MVar: caught" (list (list 'a 'caught mvar-payload))
                (events-now))
  (check-equal! "dropped MVar: finished" status-finished (thread-status (car w))))

;; Registered again: a thread that blocks alone a second time is
;; found again.
(clear!)
(fork-caught 'outer (lambda ()
                      (caught-by 'inner (lambda () (prim:takeMVar^ (prim:newMVar^))))
                      (prim:takeMVar^ (prim:newMVar^))))
(prim:yield^)
(step! full)
(prim:yield^)
(step! full)
(check! "twice: joined" (join!))
(check-equal! "twice: caught both times"
              (list (list 'inner 'caught mvar-payload) (list 'outer 'caught mvar-payload))
              (events-now))

;;; 2. Two threads blocked on each other's MVars

(define (two-blocked)
  (let ([m1 (prim:newMVar^)] [m2 (prim:newMVar^)])
    (fork-caught 'a (lambda () (prim:takeMVar^ m1) (prim:putMVar^ m2 0)))
    (fork-caught 'b (lambda () (prim:takeMVar^ m2) (prim:putMVar^ m1 0)))
    (void)))

(clear!)
(two-blocked)
(prim:yield^)
(step! full)
(check! "each other: joined" (join!))
(check-equal! "each other: both caught"
              (list (list 'a 'caught mvar-payload) (list 'b 'caught mvar-payload))
              (sorted-events))

;;; 3. readMVar# (status 14)

(clear!)
(let ([w (fork-caught 'r (lambda () (prim:readMVar^ (prim:newMVar^))))])
  (prim:yield^)
  (check-equal! "readMVar#: blocked" status-blocked-on-mvar-read (thread-status (car w)))
  (step! full)
  (check! "readMVar#: joined" (join!))
  (check-equal! "readMVar#: caught" (list (list 'r 'caught mvar-payload)) (events-now)))

;;; 4. conc031's shape: a dead weak's finalizer keeps no thread alive

;; Key k holds m. The weak's finalizer refers to k and puts m. The
;; thread blocks on m. Nothing else holds k or m.
(define (finalizer-would-wake)
  (let* ([m (prim:newMVar^)]
         [k (list m)])
    (prim:mkWeak^ k 0 (lambda (s) (keep-live k) (note! 'finalizer) (prim:putMVar^ m 0) 0))
    (fork-caught 't (lambda () (prim:takeMVar^ m) (note! 'woke)))))

(clear!)
(let ([w (finalizer-would-wake)])
  (prim:yield^)
  (let ([q (run-queue-length)])
    (step! full)
    (check-equal! "conc031: the batch and the thread queued" (+ q 2) (run-queue-length)))
  (check! "conc031: joined" (join!))
  (check-equal! "conc031: the finalizer ran first, the thread caught"
                (list 'finalizer (list 't 'caught mvar-payload))
                (events-now)))

;;; 5. T7970's shape: a key the resurrected thread reaches keeps its weak

;; The thread holds k across its block. Gives the weak on k: the test
;; holds only that.
(define (thread-reaches-key)
  (let ([k (make-bytevector 8)])
    (fork-caught 't (lambda ()
                      (prim:takeMVar^ (prim:newMVar^))
                      (keep-live k)))
    (prim:mkWeak^ k 1 (lambda (s) (note! 'finalizer) 0))))

(clear!)
(let ([w (thread-reaches-key)])
  (prim:yield^)
  (let ([q (run-queue-length)])
    (step! full)
    ;; The thread is queued, not run yet: its frames still hold k.
    (check-equal! "T7970: only the thread queued, no batch" (+ q 1) (run-queue-length)))
  (check-equal! "T7970: deRefWeak# gives 1" '(1 1) (deref w))
  (check! "T7970: joined" (join!))
  (check-equal! "T7970: the thread caught, the finalizer did not run"
                (list (list 't 'caught mvar-payload)) (events-now))
  ;; The thread is done: k dies at the next step.
  (step! full)
  (check! "T7970: joined after the next step" (join!))
  (check-equal! "T7970: then the finalizer ran"
                (list (list 't 'caught mvar-payload) 'finalizer) (events-now))
  (check-equal! "T7970: then deRefWeak# gives 0" '(0 0) (deref w)))

;;; 6. The same with a C finalizer

;; A C entry point that logs its arg. Locked for good: a later step
;; in this process may call it.
(define c-log '())
(define c-one
  (let ([c (foreign-callable (lambda (p) (set! c-log (cons p c-log))) (uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))

(define (runs p) (length (filter (lambda (x) (= x p)) c-log)))

;; As thread-reaches-key, with C finalizer c-one(p) and no Haskell
;; one.
(define (thread-reaches-c-key p)
  (let ([k (make-bytevector 8)])
    (fork-caught 'c (lambda ()
                      (prim:takeMVar^ (prim:newMVar^))
                      (keep-live k)))
    (let ([w (prim:mkWeakNoFinalizer^ k 0)])
      (prim:addCFinalizerToWeak^ c-one p 0 0 w)
      w)))

(clear!)
(let ([w (thread-reaches-c-key 6001)])
  (prim:yield^)
  ;; Two steps before the thread runs: a C finalizer of the first
  ;; would run at the start of the second.
  (step! full)
  (step! full)
  (check-equal! "C finalizer: not run while the thread holds the key" 0 (runs 6001))
  (check-equal! "C finalizer: the weak lives" 1 (car (deref w)))
  (check! "C finalizer: joined" (join!))
  (check-equal! "C finalizer: the thread caught" (list (list 'c 'caught mvar-payload))
                (events-now))
  (step! full)
  (step! full)
  (check-equal! "C finalizer: run once after the key died" 1 (runs 6001)))

;;; 7. No dead cell is held across the re-decision

;; X's finalizer refers to Y's key. Both keys die, and a thread is
;; blocked alone: both finalizers run.
(define (two-dead-cells)
  (let ([kx (make-bytevector 8)] [ky (make-bytevector 8)])
    (prim:mkWeak^ kx 0 (lambda (s) (keep-live ky) (note! 'x) 0))
    (prim:mkWeak^ ky 0 (lambda (s) (note! 'y) 0))
    (void)))

(clear!)
(two-dead-cells)
(blocked-alone 'a)
(prim:yield^)
(step! full)
(check! "two dead cells: joined" (join!))
(check-equal! "two dead cells: both finalizers ran, the thread caught"
              (list (list 'a 'caught mvar-payload) 'x 'y)
              (sorted-events))

;;; 8. Rounds: an old thread found only by the re-decision

(define old-hold (box #f))

;; T1 blocks alone and reaches key k; a weak on k logs 'old. Held in
;; old-hold while both are promoted.
(define (old-thread-and-cell)
  (let ([k (make-bytevector 8)])
    (let ([w (fork-caught 't1 (lambda ()
                                (prim:takeMVar^ (prim:newMVar^))
                                (keep-live k)))])
      (prim:mkWeak^ k 0 (lambda (s) (note! 'old) 0))
      (set-box! old-hold (list (car w) k)))))

;; A cell whose finalizer refers to its key, and a young thread
;; blocked alone.
(define (young-thread-and-cell)
  (let ([k (make-bytevector 8)])
    (prim:mkWeak^ k 0 (lambda (s) (keep-live k) (note! 'young) 0))
    (blocked-alone 't0)
    (void)))

(clear!)
(old-thread-and-cell)
(prim:yield^)
(collect 1)
(collect 1)
(set-box! old-hold #f)
(young-thread-and-cell)
(prim:yield^)
(step! 0)
(check! "rounds: joined" (join!))
(check-equal! "rounds: both threads caught, the young finalizer ran, not the old one"
              (list (list 't0 'caught mvar-payload)
                    (list 't1 'caught mvar-payload)
                    'young)
              (sorted-events))
;; t1 is done: its key dies at the next full step.
(step! full)
(check! "rounds: joined after the last step" (join!))
(check! "rounds: then the old finalizer ran" (and (memq 'old (events-now)) #t))

;;; 9. A live key whose finalizer alone reaches a blocked thread

(define live-key (box #f))

;; The weak's finalizer refers to the thread: the thread must not be
;; resurrected while the key lives (it is not reachable from a dead
;; weak). The key is in the box live-key: a variable that is only
;; set! may be dropped by the compiler.
(define (finalizer-holds-thread)
  (let ([k (make-bytevector 8)]
        [w (blocked-alone 'f)])
    (set-box! live-key k)
    (prim:mkWeak^ k 0 (let ([t (car w)])
                        (lambda (s) (keep-live t) (note! 'finalizer) 0)))
    w))

(clear!)
(let ([w (finalizer-holds-thread)])
  (prim:yield^)
  (step! full)
  (prim:yield^)
  (check-equal! "live key: nothing caught" '() (events-now))
  (check-equal! "live key: still blocked" status-blocked-on-mvar (thread-status (car w)))
  ;; Now the key dies: the dead weak's finalizer keeps the thread no
  ;; more (GHC's order).
  (set-box! live-key #f)
  (step! full)
  (check! "live key: joined after the key died" (join!))
  (check-equal! "live key: then both"
                (list 'finalizer (list 'f 'caught mvar-payload))
                (events-now)))

;;; 10. conc034's knot: two threads each wait on the other's thunk

;; ta's code yields, then forces tb; tb's does the same with ta. A
;; forces ta, B forces tb: each blocks on the other's blackhole.
(define (knot)
  (letrec ([ta (make-thunk1 (lambda (self fv1) (prim:yield^) (whnf tb)) 0)]
           [tb (make-thunk1 (lambda (self fv1) (prim:yield^) (whnf ta)) 0)])
    (list (fork-caught 'a (lambda () (whnf ta)))
          (fork-caught 'b (lambda () (whnf tb))))))

(clear!)
(let ([ws (knot)])
  (prim:yield^)
  (prim:yield^)
  (prim:yield^)
  (check-equal! "knot: both blocked on a blackhole"
                (list status-blocked-on-black-hole status-blocked-on-black-hole)
                (map (lambda (w) (thread-status (car w))) ws))
  (step! full)
  (check! "knot: joined" (join!))
  (check-equal! "knot: both caught NonTermination"
                (list (list 'a 'caught loop-payload) (list 'b 'caught loop-payload))
                (sorted-events)))

;;; 11. A StablePtr keeps a blocked thread

(clear!)
(let* ([w (blocked-alone 's)]
       [sp (prim:makeStablePtr^ (car w))])
  (prim:yield^)
  (step! full)
  (prim:yield^)
  (check-equal! "StablePtr: nothing caught" '() (events-now))
  (rts:hs_free_stable_ptr sp)
  (step! full)
  (check! "StablePtr: joined after the free" (join!))
  (check-equal! "StablePtr: caught after the free" (list (list 's 'caught mvar-payload))
                (events-now)))

;;; 12. mask002's shape: a thrower blocked in throwTo is not thrown to

;; T1 blocks at mask 1 on an MVar only it holds. T2 kills it: T1
;; can't take it, so T2 blocks (status 12). Nothing holds either.
(define (blocked-thrower)
  (let* ([t1 (fork-caught 't1 (lambda ()
                                (prim:maskUninterruptible^
                                 (lambda (s) (prim:takeMVar^ (prim:newMVar^))))))]
         [t2 (fork-caught 't2 (lambda ()
                                (prim:killThread^ (car t1) 'killed)
                                (note! 't2-returned)))])
    (list t1 t2)))

(clear!)
(let ([ws (blocked-thrower)])
  (prim:yield^)
  (prim:yield^)
  (check-equal! "throwTo: T1 blocked, T2 blocked in throwTo"
                (list status-blocked-on-mvar status-blocked-on-msg-throw-to)
                (map (lambda (w) (thread-status (car w))) ws))
  (step! full)
  (check! "throwTo: joined" (join!))
  (check-equal! "throwTo: T1 caught (mask ignored), T2's throwTo returned"
                (list (list 't1 'caught mvar-payload) 't2-returned)
                (events-now)))

;;; 13. STM: an empty read set (T7636's shape), and one TVar

(clear!)
(fork-caught 'e (lambda () (prim:atomically^ (lambda (s) (prim:retry^)))))
(fork-caught 'v (lambda ()
                  (let ([tv (prim:newTVar^ 0)])
                    (prim:atomically^
                     (lambda (s) (if (eqv? 0 (prim:readTVar^ tv)) (prim:retry^) 0))))))
(prim:yield^)
(step! full)
(check! "STM: joined" (join!))
(check-equal! "STM: both caught BlockedIndefinitelyOnSTM"
              (list (list 'e 'caught stm-payload) (list 'v 'caught stm-payload))
              (sorted-events))

;;; 14. The weak ThreadId of a resurrected thread stays alive (D295 (4))

;; A weak with no finalizer and one with a finalizer, both keyed on
;; the thread.
(define (weaks-on-blocked)
  (let ([w (blocked-alone 'q)])
    (prim:mkWeak^ (car w) 0 (lambda (s) (note! 'finalizer) 0))
    (prim:mkWeakNoFinalizer^ (car w) (car w))))

(clear!)
(let ([wt (weaks-on-blocked)])
  (prim:yield^)
  (step! full)
  (check-equal! "weak ThreadId: deRefWeak# gives 1 after the step" 1 (car (deref wt)))
  (check! "weak ThreadId: a blocked thread, thrown to"
          (haskell-thread? (cadr (deref wt))))
  (check! "weak ThreadId: listed"
          (let-values ([(ok t) (prim:deRefWeak^ wt)])
            (and (memq t (vector->list (prim:listThreads^))) #t)))
  (check! "weak ThreadId: joined" (join!))
  (check-equal! "weak ThreadId: the finalizer did not run while the thread lived"
                (list (list 'q 'caught mvar-payload)) (events-now))
  ;; Done and dropped: the weaks die at the next step.
  (step! full)
  (check! "weak ThreadId: joined after the thread died" (join!))
  (check-equal! "weak ThreadId: then the finalizer ran"
                (list (list 'q 'caught mvar-payload) 'finalizer) (events-now))
  (check-equal! "weak ThreadId: then deRefWeak# gives 0" 0 (car (deref wt))))

;;; 15. Finished threads are dropped, not registered again

(let ([w (weak-cons (prim:fork^ (act void)) '())])
  (check! "finished: joined" (join!))
  (gc!)
  (let ([q (run-queue-length)] [n (live-thread-count)])
    (step! full)
    (check-equal! "finished: nothing queued" q (run-queue-length))
    (check-equal! "finished: live count unchanged" n (live-thread-count)))
  (gc!)
  (check! "finished: collected after the step" (bwp-object? (car w))))

;; A blocked thread with no catch# frame dies in the step: it is not
;; registered again either.
(define (blocked-bare)
  (weak-cons (prim:fork^ (act (lambda () (prim:takeMVar^ (prim:newMVar^))))) '()))

(let* ([w (blocked-bare)] [n (live-thread-count)])
  (prim:yield^)
  (step! full)
  (check-equal! "no frame: died in the step" status-died (thread-status (car w)))
  (check-equal! "no frame: one live thread less" (- n 1) (live-thread-count))
  (gc!)
  (check! "no frame: collected after the step" (bwp-object? (car w))))

;;; 16. A finalizeWeak#'d cell in the re-decision

;; A weak on k1, finalized by hand, so its cell is dead; k1 then dies
;; while a thread that reaches k2 is resurrected. The dead cell is
;; skipped: its finalizer is handed out once. k2's doesn't run while
;; the thread holds k2.
(define (finalized-and-undecided)
  (let ([k1 (make-bytevector 8)] [k2 (make-bytevector 8)])
    (let ([w1 (prim:mkWeak^ k1 0 (lambda (s) (note! 'first) 0))])
      (let-values ([(ok f) (prim:finalizeWeak^ w1)])
        (note! (list 'handed ok))))
    (prim:mkWeak^ k2 0 (lambda (s) (note! 'second) 0))
    (fork-caught 'u (lambda () (prim:takeMVar^ (prim:newMVar^)) (keep-live k2)))
    (void)))

(clear!)
(finalized-and-undecided)
(prim:yield^)
(step! full)
(check! "finalizeWeak#: joined" (join!))
(check-equal! "finalizeWeak#: handed once, the other not run"
              (list '(handed 1) (list 'u 'caught mvar-payload)) (events-now))
(step! full)
(check! "finalizeWeak#: joined after the last step" (join!))
(check-equal! "finalizeWeak#: then the second ran, the first never"
              (list '(handed 1) (list 'u 'caught mvar-payload) 'second) (events-now))

;;; 17. No current thread (T05's idle step)

(clear!)
(let ([w (blocked-alone 'n)])
  (prim:yield^)
  (let ([q (run-queue-length)])
    (disable-interrupts)
    (set-current-thread! #f)
    (gc-collect! full)
    (set-current-thread! me)
    (enable-interrupts)
    (check-equal! "no current thread: the thread is queued" (+ q 1) (run-queue-length)))
  (check! "no current thread: joined" (join!))
  (check-equal! "no current thread: caught" (list (list 'n 'caught mvar-payload))
                (events-now)))

;;; 18. The reset rule: a thread a reset dropped is never woken

(clear!)
(let ([w (blocked-alone 'z)])
  (prim:yield^)
  (reset!)
  (check-equal! "reset rule: the dropped thread is dead" status-died
                (thread-status (car w)))
  (gc!)
  (step! full)
  (check-equal! "reset rule: nothing queued" 0 (run-queue-length))
  (check-equal! "reset rule: nothing caught" '() (events-now)))

;;; 19. The handler route

(clear!)
(blocked-alone 'h)
(prim:yield^)
(collect-request-handler gc-request-handler)
(check! "handler: caught within a bounded allocation"
        (let loop ([i 0])
          (cond
            [(pair? events) #t]
            [(= i 2000000) #f]
            [else
             (make-bytevector 1000)
             (when (= 0 (modulo i 1000)) (prim:yield^))
             (loop (+ i 1))])))
(collect-request-handler void)
(check! "handler: joined" (join!))
(check-equal! "handler: caught" (list (list 'h 'caught mvar-payload)) (events-now))

;;; 20. Main, held only by sched's weak main-cell, in a child process

(define child-dir "build/test-resurrect-child")
(define child-script (string-append child-dir "/t.ss"))
(define child-status (string-append child-dir "/status"))

(system (string-append "rm -rf " child-dir " && mkdir -p " child-dir))
(with-output-to-file child-script
  (lambda ()
    (for-each
     write
     '((import (chezscheme) (vhc runtime))
       ;; Main blocks on an MVar only it holds, under catch#. A child
       ;; then runs the step, and main prints what it caught.
       (define-top-level-value 'gc-test-main
         (lambda (s)
           (prim:fork^ (lambda (s) (prim:yield^) (rts:performMajorGC) 0))
           (prim:catch^ (lambda (s) (prim:takeMVar^ (prim:newMVar^)) (display "woke") 0)
                        (lambda (e s) (display e) 0))
           (flush-output-port)
           0))
       (hs-main '() '("t.ss") 'gc-test-main "t.ss"))))
  'replace)

(let-values ([(status out err)
              (run-capture (string-append "timeout -s KILL 60 " (scheme-command)
                                          " --script " child-script
                                          "; echo $? >" child-status))])
  (check-equal! "main: resurrected, caught BlockedIndefinitelyOnMVar"
                (list 0 "BlockedIndefinitelyOnMVar" "")
                (list (with-input-from-file child-status read) out err)))

;;; 21. A weak keyed on a finished thread, with a resurrection in the
;;; same step

;; t finished and nothing holds it; b is blocked alone. Finished
;; threads are dropped before the re-decision, so t's weak dies in
;; this step, as GHC.
(define (finished-weak)
  (let ([t (prim:fork^ (act void))])
    (join!)
    (prim:mkWeak^ t 0 (lambda (s) (note! 'fin) 0))
    (blocked-alone 'b)
    (void)))

(clear!)
(finished-weak)
(prim:yield^)
(step! full)
(check! "finished key: joined" (join!))
(check-equal! "finished key: the finalizer ran in the same step, b caught"
              (list (list 'b 'caught mvar-payload) 'fin) (sorted-events))

;;; 22. A thrower woken by its dying target is registered again

;; T1 blocks at mask 1 with no catch# frame; T2 kills it and blocks
;; in throwTo. The step kills T1, which wakes T2 (status 0 at its
;; turn, or 12 if it comes first). T2 then blocks alone: a later step
;; must find it. Six times: the guardian's order decides which case
;; each run is.
(define (dying-target-and-thrower i)
  (let* ([t1 (weak-cons (prim:fork^
                         (act (lambda ()
                                (prim:maskUninterruptible^
                                 (lambda (s) (prim:takeMVar^ (prim:newMVar^)))))))
                        '())]
         [t2 (fork-caught (list 't2 i)
                          (lambda ()
                            (prim:killThread^ (car t1) 'killed)
                            (note! (list 'returned i))
                            (prim:takeMVar^ (prim:newMVar^))))])
    (list t1 t2)))

(clear!)
(let loop ([i 0])
  (when (< i 6)
    (let ([ws (dying-target-and-thrower i)])
      (prim:yield^)
      (prim:yield^)
      (check-equal! "woken thrower: T1 blocked, T2 in throwTo"
                    (list status-blocked-on-mvar status-blocked-on-msg-throw-to)
                    (map (lambda (w) (thread-status (car w))) ws))
      (step! full)
      (check-equal! "woken thrower: T1 died in the step" status-died
                    (thread-status (car (car ws))))
      (prim:yield^)
      (prim:yield^)
      (prim:yield^)
      (check-equal! "woken thrower: T2 returned and blocks alone" status-blocked-on-mvar
                    (thread-status (car (cadr ws))))
      (step! full)
      (check! "woken thrower: joined" (join!))
      (check-equal! "woken thrower: T2 caught later"
                    (list (list 'returned i) (list (list 't2 i) 'caught mvar-payload))
                    (events-now))
      (clear!)
      (loop (+ i 1)))))

;;; 23. The handler route with a re-decision

;; conc031's shape (test 4) under gc-request-handler: the full
;; collection of the re-decision runs inside the handler.
(clear!)
(finalizer-would-wake)
(prim:yield^)
(collect-request-handler gc-request-handler)
(check! "handler re-decision: both within a bounded allocation"
        (let loop ([i 0])
          (cond
            [(>= (length events) 2) #t]
            [(= i 4000000) #f]
            [else
             (make-bytevector 1000)
             (when (= 0 (modulo i 1000)) (prim:yield^))
             (loop (+ i 1))])))
(collect-request-handler void)
(check! "handler re-decision: joined" (join!))
(check-equal! "handler re-decision: the finalizer first, then caught"
              (list 'finalizer (list 't 'caught mvar-payload)) (events-now))

;;; 24. A dead-keyed cell whose Weak# the program holds

;; In a re-decision the cell is registered with itself. The program
;; holds its Weak#, but the weak doesn't hold the cell once the key
;; is dead, so the cell still comes back and its finalizer runs.
(define held-weak (box #f))
(define (dead-key-held-weak)
  (let ([kx (make-bytevector 8)])
    (set-box! held-weak (prim:mkWeak^ kx 0 (lambda (s) (note! 'x) 0)))
    (finalizer-would-wake)
    (void)))

(clear!)
(dead-key-held-weak)
(prim:yield^)
(step! full)
(check! "held weak: joined" (join!))
(check-equal! "held weak: its finalizer ran too"
              (list (list 't 'caught mvar-payload) 'finalizer 'x) (sorted-events))
(check-equal! "held weak: dead" 0 (car (deref (unbox held-weak))))

;;; 25. Two weaks on one key the resurrected thread reaches

(define (two-on-key)
  (let ([k (make-bytevector 8)])
    (fork-caught 't (lambda () (prim:takeMVar^ (prim:newMVar^)) (keep-live k)))
    (list (prim:mkWeak^ k 1 (lambda (s) (note! 'f1) 0))
          (prim:mkWeak^ k 2 (lambda (s) (note! 'f2) 0)))))

(clear!)
(let ([ws (two-on-key)])
  (prim:yield^)
  (step! full)
  (check-equal! "one key: both weaks live" '(1 1) (map (lambda (w) (car (deref w))) ws))
  (check! "one key: joined" (join!))
  (check-equal! "one key: only caught" (list (list 't 'caught mvar-payload)) (events-now))
  (step! full)
  (check! "one key: joined after the next step" (join!))
  (check-equal! "one key: then both ran" (list (list 't 'caught mvar-payload) 'f1 'f2)
                (sorted-events))
  (check-equal! "one key: then both dead" '(0 0) (map (lambda (w) (car (deref w))) ws)))

;;; 26. putMVar# on a full MVar nobody takes

(clear!)
(fork-caught 'p (lambda ()
                  (let ([m (prim:newMVar^)])
                    (prim:putMVar^ m 1)
                    (prim:putMVar^ m 2))))
(prim:yield^)
(step! full)
(check! "full MVar: joined" (join!))
(check-equal! "full MVar: caught" (list (list 'p 'caught mvar-payload)) (events-now))

;;; 27. A blackhole waiter whose owner blocks on an MVar

;; Both are in the batch: the owner gets the MVar payload, the waiter
;; NonTermination, and no Chez error.
(define (owner-and-waiter)
  (let ([th (make-thunk1 (lambda (self fv1) (prim:takeMVar^ (prim:newMVar^)) 0) 0)])
    (list (fork-caught 'o (lambda () (whnf th)))
          (fork-caught 'w (lambda () (prim:yield^) (whnf th))))))

(clear!)
(let ([ws (owner-and-waiter)])
  (prim:yield^)
  (prim:yield^)
  (prim:yield^)
  (check-equal! "owner and waiter: owner on an MVar, waiter on the blackhole"
                (list status-blocked-on-mvar status-blocked-on-black-hole)
                (map (lambda (w) (thread-status (car w))) ws))
  (step! full)
  (check! "owner and waiter: joined" (join!))
  (check-equal! "owner and waiter: owner MVar, waiter NonTermination"
                (list (list 'o 'caught mvar-payload) (list 'w 'caught loop-payload))
                (sorted-events)))

;;; 28. A thread held only by a live weak's value

;; Not resurrected while the key lives: the key keeps the value. Pins
;; Chez's ephemerons (and GHC's tidyWeakList before resurrection).
(define value-key (box #f))
(define (value-holds-thread)
  (let ([k (make-bytevector 8)] [w (blocked-alone 'v)])
    (set-box! value-key k)
    (prim:mkWeak^ k (car w) (lambda (s) (note! 'fin) 0))
    w))

(clear!)
(let ([w (value-holds-thread)])
  (prim:yield^)
  (step! full)
  (prim:yield^)
  (check-equal! "weak value: nothing caught while the key lives" '() (events-now))
  (check-equal! "weak value: still blocked" status-blocked-on-mvar
                (thread-status (car w)))
  (set-box! value-key #f)
  (step! full)
  (check! "weak value: joined" (join!))
  (check-equal! "weak value: then both" (list (list 'v 'caught mvar-payload) 'fin)
                (sorted-events)))

;;; The end

(set-scheduler-quantum! old-quantum)
(collect-request-handler old-collect-handler)
(base-exception-handler old-handler)
(check-equal! "no Chez error in a forked thread" '() child-errors)
(check-equal! "the end: main is the only live thread" 1 (live-thread-count))
(reset!)
