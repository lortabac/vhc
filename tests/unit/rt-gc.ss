;;; Tests for (vhc runtime gc): the collection step, the batch thread,
;;; the C finalizers at the next collection, the handler and the
;;; perform*GC entries. An rt- test: make test runs it against both
;;; variants.
;;;
;;; rt-weak.ss's rules hold here too. All files share one process and
;;; one guardian, so:
;;; - every key that must die is made in a helper;
;;; - the checks look at our own finalizers (a counter, a log), never
;;;   at counts of cells;
;;; - the only C finalizers are locked callables.
;;; Other files' dead cells may get their finalizers run here: that is
;;; fine, they are plain lambdas.
;;;
;;; The batch threads run when main yields (join!). The file sets
;;; base-exception-handler like rt-sched.ss, and puts back the
;;; handler, the quantum and the collect-request-handler at the end.
;;;
;;; A raising C finalizer prints a line on stderr: "a C finalizer
;;; raised an exception". Five of them are expected here. The text is
;;; checked in the child.
;;;
;;; runFinalizerBatch is not bound in this process, so the batch runs
;;; the fallback. The binding is tested in a child process (run-child),
;;; so it doesn't stay for the rest of the run. -s is tested in a child
;;; too.
(import (chezscheme) (tests harness) (tests rt-util)
        (only (tests unit-util) run-capture scheme-command slurp)
        (vhc runtime gc)
        (vhc runtime weak)
        (vhc runtime sched)
        (vhc runtime control)
        (vhc runtime thread)
        (only (vhc runtime thunk) make-thunk1)
        (only (vhc runtime ffi) call-c-finalizer c-finalizer-cache-count)
        (only (vhc runtime exception) run-finalizer-batch-name))

;;; Exports

(define exports (environment-symbols (environment '(vhc runtime gc))))

(check-equal! "exports"
              (sort-symbols '(gc-collect! gc-request-handler run-exit-c-finalizers!
                              deadlock-step!
                              rts:performGC
                              rts:performMajorGC rts:performBlockingMajorGC
                              pending-c-finalizer-count run-finalizers-fallback))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

(check! "runFinalizerBatch is not bound here"
        (not (top-level-bound? run-finalizer-batch-name)))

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

(define full (collect-maximum-generation))

;; One step in a window, as the perform*GC entries.
(define (step! g)
  (disable-interrupts)
  (gc-collect! g)
  (enable-interrupts))

;; The disable count now.
(define (count-now)
  (let ([m (disable-interrupts)])
    (enable-interrupts)
    (- m 1)))

;; A C entry point that logs its arg. Locked for good: a later step
;; in this process may call it.
(define c-log '())
(define c-one
  (let ([c (foreign-callable (lambda (p) (set! c-log (cons p c-log))) (uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))

;; One that raises a Chez error.
(define c-raise
  (let ([c (foreign-callable (lambda (p) (error 'cb "boom")) (uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))

;; How many times p is in the log.
(define (runs p) (length (filter (lambda (x) (= x p)) c-log)))

;; A weak on a fresh key, dropped at once, with C finalizer fptr(p).
(define (dead-c! fptr p)
  (let ([w (prim:mkWeakNoFinalizer^ (make-bytevector 8) 0)])
    (prim:addCFinalizerToWeak^ fptr p 0 0 w)
    (void)))

;; A weak on a fresh key, dropped at once, with Haskell finalizer f.
(define (dead-hs! f)
  (prim:mkWeak^ (make-bytevector 8) 0 f)
  (void))

(define (deref w) (vals (lambda () (prim:deRefWeak^ w))))

;;; A Haskell finalizer through performMajorGC

(define ran1 0)
(dead-hs! (lambda (s) (set! ran1 (+ ran1 1)) 0))
(let ([q (run-queue-length)])
  (rts:performMajorGC)
  (check-equal! "performMajorGC: the finalizer has not run yet" 0 ran1)
  (check! "performMajorGC: the batch thread is queued" (> (run-queue-length) q))
  (check! "performMajorGC: interrupts on" (interrupts-on?))
  (check! "performMajorGC: joined" (join!))
  (check-equal! "performMajorGC: the finalizer ran once" 1 ran1))

;; performGC (minor) too: the key is fresh.
(define ran1b 0)
(dead-hs! (lambda (s) (set! ran1b (+ ran1b 1)) 0))
(rts:performGC)
(check! "performGC: joined" (join!))
(check-equal! "performGC: the finalizer ran" 1 ran1b)

(define ran1c 0)
(dead-hs! (lambda (s) (set! ran1c (+ ran1c 1)) 0))
(rts:performBlockingMajorGC)
(check! "performBlockingMajorGC: joined" (join!))
(check-equal! "performBlockingMajorGC: the finalizer ran" 1 ran1c)

;;; The handler route

;; Allocates until (done?) or about 400 MB, then gives up.
(define (allocate-until done?)
  (let loop ([i 0])
    (unless (or (done?) (= i 400000))
      (make-bytevector 1000)
      (loop (+ i 1)))))

(collect-request-handler gc-request-handler)
(define ran2 0)
(dead-hs! (lambda (s) (set! ran2 (+ ran2 1)) 0))
(let ([q (run-queue-length)])
  (allocate-until (lambda () (> (run-queue-length) q)))
  (check! "handler: the batch thread is queued" (> (run-queue-length) q))
  (check-equal! "handler: the finalizer has not run yet" 0 ran2))
(check! "handler: joined" (join!))
(check-equal! "handler: the finalizer ran once" 1 ran2)
(check! "handler: interrupts on" (interrupts-on?))
(collect-request-handler old-collect-handler)

;;; A C finalizer runs at the next collection, not the same one

(dead-c! c-one 31)
(step! full)
(check-equal! "C finalizer: not run by the step that finds it" 0 (runs 31))
(check! "C finalizer: pending" (> (pending-c-finalizer-count) 0))
(step! full)
(check-equal! "C finalizer: run by the next step" 1 (runs 31))
(step! full)
(check-equal! "C finalizer: not run again" 1 (runs 31))
(check! "C finalizer: interrupts on" (interrupts-on?))

;;; The C finalizers at exit: the pending ones first, then every live
;;; weak's, once each. The Haskell finalizers are dropped.

(define ran-exit 0)
(define exit-key (make-bytevector 8))
(define exit-weak
  (prim:mkWeak^ exit-key 0 (lambda (s) (set! ran-exit (+ ran-exit 1)) 0)))
(prim:addCFinalizerToWeak^ c-one 41 0 0 exit-weak)
(dead-c! c-one 40)
(step! full)
(check-equal! "exit: the dead one is pending" 0 (runs 40))
(check-equal! "exit: the live one has not run" 0 (runs 41))
(run-exit-c-finalizers!)
(check-equal! "exit: the dead one ran once" 1 (runs 40))
(check-equal! "exit: the live one ran once" 1 (runs 41))
(check-equal! "exit: pending first, then the live weaks" '(40 41)
              (filter (lambda (x) (memv x '(40 41))) (reverse c-log)))
(check-equal! "exit: nothing pending after" 0 (pending-c-finalizer-count))
(check-equal! "exit: the Haskell finalizer did not run" 0 ran-exit)
(run-exit-c-finalizers!)
(check-equal! "exit: run once (dead)" 1 (runs 40))
(check-equal! "exit: run once (live)" 1 (runs 41))
(check! "exit: interrupts on" (interrupts-on?))
(check-equal! "exit: the key is still alive" 8 (bytevector-length exit-key))

;;; finalizeWeak# and the exit: a timer tick that lands anywhere in the
;;; primop, then an exit that never goes back (as the 250 path, which
;;; drops the run queue). The C finalizer must have run once, not zero:
;;; the detach and the C call are one window. The handler runs the exit
;;; work, then escapes out of the primop.

(define (finalize-tick! k)
  (let* ([key (make-bytevector 8)]
         [w (prim:mkWeakNoFinalizer^ key 0)]
         [old (timer-interrupt-handler)])
    (prim:addCFinalizerToWeak^ c-one (+ 5000 k) 0 0 w)
    (call/cc
     (lambda (esc)
       (timer-interrupt-handler (lambda () (run-exit-c-finalizers!) (esc #f)))
       (set-timer k)
       (prim:finalizeWeak^ w)
       (set-timer 0)))
    (set-timer 0)
    (timer-interrupt-handler old)
    (keep-live key)))

(define tick-bad 0)
(do ([k 1 (+ k 1)]) ((> k 400))
  (finalize-tick! k)
  (let ([n (runs (+ 5000 k))])
    (unless (= n 1) (set! tick-bad (+ tick-bad 1)))))
(check-equal! "finalizeWeak# with a tick at each offset: the C finalizer ran once"
              0 tick-bad)
(check! "finalizeWeak# ticks: interrupts on" (interrupts-on?))

;;; The fptr cache: one procedure per fptr and flag kind

(define c-log2 '())
(define c-two
  (let ([c (foreign-callable (lambda (p) (set! c-log2 (cons p c-log2))) (uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))
(define c-two-e
  (let ([c (foreign-callable (lambda (e p) (set! c-log2 (cons p c-log2)))
                             (uptr uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))

(let ([n0 (c-finalizer-cache-count)])
  (call-c-finalizer c-two 51 0 0)
  (check-equal! "cache: a miss adds one" (+ n0 1) (c-finalizer-cache-count))
  (call-c-finalizer c-two 52 0 0)
  (check-equal! "cache: a hit adds none" (+ n0 1) (c-finalizer-cache-count))
  (call-c-finalizer c-two-e 53 1 7)
  (check-equal! "cache: the flag-1 kind has its own table" (+ n0 2)
                (c-finalizer-cache-count))
  (call-c-finalizer c-two-e 54 1 7)
  (check-equal! "cache: a flag-1 hit adds none" (+ n0 2) (c-finalizer-cache-count))
  (check-equal! "cache: the calls ran" '(51 52 53 54) (reverse c-log2))
  (check! "cache: interrupts on" (interrupts-on?)))

;; One fptr with both flags: each call gets a procedure of its arity.
;; (A one-arg callable: f(eptr, ptr) gives it eptr.)
(let ([c (foreign-callable (lambda (p) (set! c-log2 (cons p c-log2))) (uptr) void)])
  (lock-object c)
  (let ([f (foreign-callable-entry-point c)])
    (set! c-log2 '())
    (call-c-finalizer f 61 0 0)
    (call-c-finalizer f 62 1 7)
    (check-equal! "cache: one fptr, both flags" '(61 7) (reverse c-log2))))

;;; mkWeakIORef's shape: the key is r, the value a box holding it

(define ran4 0)
(define (ioref-weak)
  (let* ([r (box 0)]
         [v (box r)])
    (prim:mkWeak^ r v (lambda (s) (set! ran4 (+ ran4 1)) 0))))

(define w4 (ioref-weak))
;; A plain collection first: the value must not bring the key back.
(gc!)
(check-equal! "mkWeakIORef shape: deRefWeak# gives 0 before the step" '(0 0) (deref w4))
(step! full)
(check-equal! "mkWeakIORef shape: deRefWeak# gives 0" '(0 0) (deref w4))
(check! "mkWeakIORef shape: joined" (join!))
(check-equal! "mkWeakIORef shape: the finalizer ran" 1 ran4)

;;; A finalizer that refers to its key: dead right after the step

(define ran5 0)
(define (key-ref-weak)
  (let ([k (make-bytevector 8)])
    (prim:mkWeak^ k 0 (lambda (s) (keep-live k) (set! ran5 (+ ran5 1)) 0))))

(define w5 (key-ref-weak))
(step! full)
(check-equal! "finalizer refers to key: deRefWeak# gives 0 before any yield"
              '(0 0) (deref w5))
(check! "finalizer refers to key: joined" (join!))
(check-equal! "finalizer refers to key: the finalizer ran" 1 ran5)

;;; Two weaks on one dead key: the cell's finalizer refers to the key,
;;; so the key is still there after the collection. Both die.

(define (two-weaks-one-key)
  (let ([k (make-bytevector 8)])
    (values (prim:mkWeak^ k 0 (lambda (s) (keep-live k) 0))
            (prim:mkWeakNoFinalizer^ k 'v))))

(define-values (w5a w5b) (two-weaks-one-key))
(step! full)
(check-equal! "two weaks on one key: the one with the cell gives 0" '(0 0) (deref w5a))
(check-equal! "two weaks on one key: the plain one gives 0 too" '(0 0) (deref w5b))
(check! "two weaks on one key: joined" (join!))

;;; A weak with both kinds of finalizer: the Haskell one in the batch,
;;; the C one at the next step.

(define ran-cc 0)
(define (both-kinds!)
  (let ([w (prim:mkWeak^ (make-bytevector 8) 0
                         (lambda (s) (set! ran-cc (+ ran-cc 1)) 0))])
    (prim:addCFinalizerToWeak^ c-one 121 0 0 w)
    (void)))

(both-kinds!)
(step! full)
(check-equal! "both kinds: C not run by the first step" 0 (runs 121))
(check! "both kinds: joined" (join!))
(check-equal! "both kinds: the Haskell one ran" 1 ran-cc)
(step! full)
(check-equal! "both kinds: C run by the next step" 1 (runs 121))

;;; Raising C finalizers

;; Through the perform route at count 2: a callback that raises (the
;; count is 3 there), and a bad fptr (it raises before the C window,
;; so the count is still 2). The good one still runs, and the count
;; is back to 2.
(dead-c! c-raise 61)
(dead-c! "vhc_no_such_c_finalizer" 62)
(dead-c! c-one 63)
(disable-interrupts)
(disable-interrupts)
(gc-collect! full)
(gc-collect! full)
(let ([n (count-now)])
  (enable-interrupts)
  (enable-interrupts)
  (check-equal! "raising C finalizers: the count is back" 2 n))
(check-equal! "raising C finalizers: the good one ran" 1 (runs 63))
(check! "raising C finalizers: interrupts on" (interrupts-on?))
(check-clean! "raising C finalizers")

;; Through the handler, at count 1.
(collect-request-handler gc-request-handler)
(dead-c! c-raise 64)
(dead-c! "vhc_no_such_c_finalizer" 65)
(dead-c! c-one 66)
(allocate-until (lambda () (> (runs 66) 0)))
(collect-request-handler old-collect-handler)
(check-equal! "raising C finalizers, handler: the good one ran" 1 (runs 66))
(check! "raising C finalizers, handler: interrupts on" (interrupts-on?))
(check-clean! "raising C finalizers, handler")

;; A callback that raises a Haskell exception, while main is inside
;; catch#: the step hides main's frames, so the raise stays in the
;; step. The next C finalizer still runs.
(define c-hs-raise
  (let ([c (foreign-callable (lambda (p) (prim:raiseIO^ 'hs-boom)) (uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))

(dead-c! c-hs-raise 67)
(dead-c! c-one 68)
(let ([r (prim:catch^ (lambda (s) (rts:performMajorGC) (rts:performMajorGC) 'normal)
                      (lambda (e s) e))])
  (check-equal! "Haskell raise in a callback: catch# doesn't see it" 'normal r)
  (check-equal! "Haskell raise in a callback: the next one ran" 1 (runs 68))
  (check! "Haskell raise in a callback: interrupts on" (interrupts-on?))
  (check-clean! "Haskell raise in a callback")
  (unless (eq? r 'normal)
    (reset!)
    (all-interrupts-on!)))

;;; The batch thread is unmasked

(define mask7 #f)
(dead-hs! (lambda (s) (set! mask7 (thread-mask (current-thread))) 0))
(prim:maskAsyncExceptions^ (lambda (s) (rts:performMajorGC) 0))
(check-equal! "masked caller: main unmasked again" 0 (thread-mask me))
(check! "masked caller: joined" (join!))
(check-equal! "masked caller: the batch thread is unmasked" 0 mask7)

;;; The fallback loop

;; Three finalizers that log their index; the middle one raises.
(define order8 '())
(let ([arr (vector (lambda (s) (set! order8 (cons 0 order8)) 0)
                   (lambda (s) (set! order8 (cons 1 order8)) (prim:raiseIO^ 'boom))
                   (lambda (s) (set! order8 (cons 2 order8)) 0))])
  (run-finalizers-fallback 3 arr))
(check-equal! "fallback: n-1 down to 0, all run" '(2 1 0) (reverse order8))
(check-clean! "fallback")

;; A finalizer that is a thunk is forced first.
(define ran8b 0)
(run-finalizers-fallback
 1 (vector (make-thunk1 (lambda (self fv1) (lambda (s) (set! ran8b (+ ran8b 1)) 0)) 0)))
(check-equal! "fallback: a thunk finalizer is forced and run" 1 ran8b)
(check-clean! "fallback, thunk")

;;; The step puts main's handlers back: a raise after a performMajorGC
;;; that ran C work still reaches main's catch#.

(dead-c! c-one 131)
(step! full)
(let ([r (guard (e [else (reset!) 'escaped])
           (prim:catch^ (lambda (s) (rts:performMajorGC) (prim:raiseIO^ 'after))
                        (lambda (e s) e)))])
  (check-equal! "handlers back after the step: catch# gets the raise" 'after r)
  (check-equal! "handlers back after the step: the C finalizer ran" 1 (runs 131)))
(check-clean! "handlers back after the step")

;;; spawn-thread! doesn't switch: the new thread waits at the back
;;; while main goes on, even for more than quick-switch-ticks.

(define ran-g #f)
(let* ([q (run-queue-length)]
       [t (spawn-thread! (lambda (s) (set! ran-g #t) 0))])
  (check! "spawn-thread!: main is still current" (eq? me (current-thread)))
  (check-equal! "spawn-thread!: queued" (+ q 1) (run-queue-length))
  (let loop ([i 0]) (when (< i 1000000) (loop (+ i 1))))
  (check! "spawn-thread!: not run while main goes on" (not ran-g))
  (check! "spawn-thread!: joined" (join!))
  (check! "spawn-thread!: ran after the yield" ran-g))

;;; No current thread (the idle loop's EINTR window)

;; One step with no current thread, in a window. 'ok, or 'raised.
(define (step-without-thread! g)
  (disable-interrupts)
  (set-current-thread! #f)
  (let ([r (guard (e [else 'raised]) (gc-collect! g) 'ok)])
    (set-current-thread! me)
    (if (eq? r 'ok) (enable-interrupts) (all-interrupts-on!))
    r))

(define ran10 0)
(dead-hs! (lambda (s) (set! ran10 (+ ran10 1)) 0))
(dead-c! c-one 101)
(let ([q (run-queue-length)])
  (check-equal! "no current thread: no error" 'ok (step-without-thread! full))
  (check! "no current thread: the batch thread is queued" (> (run-queue-length) q)))
(check-equal! "no current thread: C finalizers run" 'ok (step-without-thread! full))
(check-equal! "no current thread: the C finalizer ran" 1 (runs 101))
(check! "no current thread: joined" (join!))
(check-equal! "no current thread: the finalizer ran" 1 ran10)
(check! "no current thread: interrupts on" (interrupts-on?))

;;; finalizeWeak# before the step

;; The finalizer refers to the key, so the key lives in the handed-back
;; cell and finalizeWeak# still works after a plain collection.
(define ran11 0)
(define (key-ref-weak11)
  (let ([k (make-bytevector 8)])
    (prim:mkWeak^ k 0 (lambda (s) (keep-live k) (set! ran11 (+ ran11 1)) 0))))

(define w11 (key-ref-weak11))
(gc!)
(check-equal! "finalizeWeak# first: it hands out the finalizer" 1
              (car (vals (lambda () (prim:finalizeWeak^ w11)))))
(step! full)
(check! "finalizeWeak# first: joined" (join!))
(check-equal! "finalizeWeak# first: the batch doesn't run it" 0 ran11)

;;; In a child process: runFinalizerBatch bound, the message, -s

(define child-dir "build/test-gc-child/dir")
(define child-script (string-append child-dir "/t.ss"))
(define child-status "build/test-gc-child/status")

(system (string-append "rm -rf build/test-gc-child && mkdir -p " child-dir))
(with-output-to-file child-script
  (lambda ()
    (for-each
     write
     '((import (chezscheme) (vhc runtime))
       (define mode (cadr (command-line)))
       ;; Yields until main is the only live thread, bounded.
       (define (join!)
         (let loop ([n 0])
           (when (and (> (live-thread-count) 1) (< n 100000))
             (prim:yield^)
             (loop (+ n 1)))))
       (define (dead-hs! f)
         (prim:mkWeak^ (make-bytevector 8) 0 f)
         (void))
       (cond
         [(string=? mode "batch")
          ;; A stub that records its args, then does what base does.
          (let ([got #f] [ran '()])
            (define-top-level-value run-finalizer-batch-name
              (lambda (n arr s)
                (set! got (list (fixnum? n) n (vector? arr) (vector-length arr)))
                (run-finalizers-fallback n arr)
                0))
            (dead-hs! (lambda (s) (set! ran (cons 'a ran)) 0))
            (dead-hs! (lambda (s) (set! ran (cons 'b ran)) 0))
            (rts:performMajorGC)
            (join!)
            (write (list got (length ran))))]
         [(string=? mode "main")
          ;; hs-main installs gc's handler before main runs.
          (define-top-level-value 'gc-test-main
            (lambda (s)
              (display (eq? (collect-request-handler) gc-request-handler))
              (flush-output-port)
              0))
          (hs-main '() '("t.ss") 'gc-test-main "t.ss")]
         [(string=? mode "main-stats")
          ;; -s through hs-main: the handler must be in before -s
          ;; wraps it, so the collections are sampled.
          (define-top-level-value 'gc-test-main
            (lambda (s)
              (let loop ([i 0])
                (when (< i 100000)
                  (make-bytevector 1000)
                  (loop (+ i 1))))
              0))
          (hs-main '() '("t.ss" "+RTS" "-sbuild/test-gc-child/main-stats" "-RTS")
                   'gc-test-main "t.ss")]
         [(string=? mode "raise")
          (let ([c (foreign-callable (lambda (p) (error 'cb "boom")) (uptr) void)])
            (lock-object c)
            (let ([w (prim:mkWeakNoFinalizer^ (make-bytevector 8) 0)])
              (prim:addCFinalizerToWeak^ (foreign-callable-entry-point c) 0 0 0 w))
            (rts:performMajorGC)
            (rts:performMajorGC)
            (display "done"))]
         [(string=? mode "exit-raise")
          ;; A live weak with two C finalizers. The newest raises and
          ;; runs first: the other must still run at exit, and the
          ;; message goes to stderr.
          (let ([ok (foreign-callable
                     (lambda (p) (display "second ran") (flush-output-port))
                     (uptr) void)]
                [bad (foreign-callable (lambda (p) (error 'cb "boom")) (uptr) void)]
                [key (make-bytevector 8)])
            (lock-object ok)
            (lock-object bad)
            (define-top-level-value 'gc-test-key key)
            (let ([w (prim:mkWeakNoFinalizer^ key 0)])
              (prim:addCFinalizerToWeak^ (foreign-callable-entry-point ok) 0 0 0 w)
              (prim:addCFinalizerToWeak^ (foreign-callable-entry-point bad) 0 0 0 w))
            (define-top-level-value 'gc-test-main (lambda (s) 0))
            (hs-main '() '("t.ss") 'gc-test-main "t.ss"))]
         [(string=? mode "exit-stats")
          ;; -s on stderr, and a C finalizer that writes "C-FINAL" there:
          ;; it must come before the report.
          (let ([c (foreign-callable
                    (lambda (p)
                      (display "C-FINAL\n" (current-error-port))
                      (flush-output-port (current-error-port)))
                    (uptr) void)]
                [key (make-bytevector 8)])
            (lock-object c)
            (define-top-level-value 'gc-test-key key)
            (let ([w (prim:mkWeakNoFinalizer^ key 0)])
              (prim:addCFinalizerToWeak^ (foreign-callable-entry-point c) 0 0 0 w))
            (define-top-level-value 'gc-test-main (lambda (s) 0))
            (hs-main '() '("t.ss" "+RTS" "-s" "-RTS") 'gc-test-main "t.ss"))]
         [(string=? mode "stats")
          ;; Each collection is one sample: the handler is timed by
          ;; the -s wrapper only.
          (collect-request-handler gc-request-handler)
          (stats-start! (string->utf8 "build/test-gc-child/stats")
                        (string->utf8 "'t.ss' +RTS '-s'\n"))
          (stats-init-done!)
          (let loop ([i 0])
            (when (< i 100000)
              (make-bytevector 1000)
              (loop (+ i 1))))
          (stats-exit-start!)
          (stats-report!)]
         [else (display "bad mode")]))))
  'replace)

;; Runs the child with args, killed after 60 s. The list of its exit
;; status, stdout and stderr.
(define (run-child args)
  (let-values ([(status out err)
                (run-capture (string-append "timeout -s KILL 60 " (scheme-command)
                                            " --script " child-script " " args
                                            "; echo $? >" child-status))])
    (list (string->number (car (words (slurp child-status)))) out err)))

;; str split at newlines and spaces, empty parts dropped.
(define (words str)
  (let loop ([cs (string->list str)] [cur '()] [acc '()])
    (define (flush) (if (null? cur) acc (cons (list->string (reverse cur)) acc)))
    (cond
      [(null? cs) (reverse (flush))]
      [(memv (car cs) '(#\space #\newline)) (loop (cdr cs) '() (flush))]
      [else (loop (cdr cs) (cons (car cs) cur) acc)])))

(check-equal! "child runFinalizerBatch: n a fixnum, arr a vector of both"
              '(0 "((#t 2 #t 2) 2)" "")
              (run-child "batch"))

(check-equal! "child hs-main: gc's handler is installed" '(0 "#t" "")
              (run-child "main"))

(check-equal! "child raising C finalizer: the message"
              (list 0 "done"
                    "t.ss: a C finalizer raised an exception: Exception in cb: boom\n")
              (run-child "raise"))

;; The index of the first place str has sub, or #f.
(define (index-of str sub)
  (let ([n (string-length str)] [m (string-length sub)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring str i (+ i m)) sub) i]
        [else (loop (+ i 1))]))))

(let ([r (run-child "exit-raise")])
  (check-equal! "child exit: a raising live C finalizer: status" 0 (car r))
  (check-equal! "child exit: the next C finalizer still ran" "second ran" (cadr r))
  (check! "child exit: the message is printed"
          (and (index-of (caddr r)
                         "a C finalizer raised an exception: Exception in cb: boom")
               #t)))

(let* ([r (run-child "exit-stats")]
       [err (caddr r)]
       [fin (index-of err "C-FINAL")]
       [report (index-of err "Total")])
  (check-equal! "child exit -s: status" 0 (car r))
  (check! "child exit -s: the C finalizer ran" (and fin #t))
  (check! "child exit -s: the report is there" (and report #t))
  (check! "child exit -s: the C finalizer comes before the report"
          (and fin report (< fin report))))

;; The number right after key in text, or #f.
(define (number-after text key)
  (let ([n (string-length text)] [m (string-length key)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring text i (+ i m)) key)
         (let ([w (words (substring text (+ i m) n))])
           (and (pair? w) (string->number (car w))))]
        [else (loop (+ i 1))]))))

(let* ([r (run-child "stats")]
       [text (slurp "build/test-gc-child/stats")])
  (check-equal! "child -s: exit 0" '(0 "" "") r)
  (let ([samples (number-after text "maximum residency (")]
        [colls (number-after text "  All ")])
    (check! "child -s: some collections" (and colls (> colls 0)))
    (check-equal! "child -s: one sample per handler collection" colls samples)))

(let* ([r (run-child "main-stats")]
       [text (slurp "build/test-gc-child/main-stats")]
       [samples (number-after text "maximum residency (")])
  (check-equal! "child hs-main -s: exit 0" '(0 "" "") r)
  (check! "child hs-main -s: the handler's collections are sampled"
          (and samples (> samples 0))))

(system "rm -rf build/test-gc-child")

;;; Clean up

(collect-request-handler old-collect-handler)
(set-scheduler-quantum! old-quantum)
(base-exception-handler old-handler)
(check-equal! "no Chez error in a forked thread" '() child-errors)
(reset!)
