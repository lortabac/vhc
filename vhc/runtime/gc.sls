;;; The collection step (spec §8.6, D292): what runs after each
;;; collection. gc-collect! runs the C finalizers left by the last
;;; collection, collects, kills the weaks whose keys died, keeps their
;;; C finalizers for the next collection, and starts one thread for
;;; their Haskell finalizers. It also throws to the blocked threads
;;; nothing reaches (D295). See Note [The collection step] and Note
;;; [Unreachable threads].
;;;
;;; Three callers: gc-request-handler, the collect-request-handler
;;; that hs-main installs, the three perform*GC entries (base's
;;; performGC and friends, by ccall), and deadlock-step!, sched's
;;; deadlock loop (D297, Note [Deadlock] in (vhc runtime sched)).
;;;
;;; The handler also brings the allocation-limit check forward
;;; (D294). Later work hooks in here (docs/runtime.md): selector
;;; thunks (M5).
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - a top-level variable that is set!: pending, the C work left for
;;;   the next collection. It changes only inside gc-collect!, at
;;;   count 1 or more, so it needs no window of its own. M12 needs a
;;;   lock;
;;; - guard, around each C finalizer call: a raise there must not
;;;   leave the step (Note [C finalizers at the next collection]);
;;; - the rts: names are not kebab-case: they are the RTS labels.
;;; The source is the same in both variants.
(library (vhc runtime gc)
  (export gc-collect! gc-request-handler run-exit-c-finalizers! deadlock-step!
          rts:performGC rts:performMajorGC rts:performBlockingMajorGC
          ;; For the tests
          pending-c-finalizer-count run-finalizers-fallback reset-gc-for-tests!)
  (import (chezscheme)
          (only (vhc runtime thunk) whnf)
          (only (vhc runtime apply) apply1 apply3)
          (only (vhc runtime thread) current-thread thread-handlers thread-handlers-set!
                thread-status drain-unreachable-threads! register-thread!
                status-blocked-on-mvar status-blocked-on-mvar-read
                status-blocked-on-black-hole status-blocked-on-stm
                status-finished status-died)
          (only (vhc runtime exception) run-finalizer-batch-name
                blocked-on-mvar-value blocked-on-mvar-message
                blocked-on-stm-value blocked-on-stm-message
                non-termination-value non-termination-message)
          (only (vhc runtime control) prim:catch^)
          (only (vhc runtime sched) spawn-thread! bring-check-forward! raise-in!
                set-deadlock-hooks!)
          (only (vhc runtime weak) drain-dead-cells! kill-dead-cells! run-c-work!
                detach-live-c-work! cells-undecided? reregister-cells!)
          (only (vhc runtime ffi) call-c-finalizer)
          (only (vhc runtime stats) stats-collect!)
          (only (vhc runtime rts) error-belch! install-signal-handlers?
                any-user-handlers?))

  #| Note [The collection step]

  gc-collect! g is GHC's scheduleDoGC and GarbageCollect, the parts
  about weaks (rts/Schedule.c, rts/sm/GC.c, rts/Weak.c), in order:

  1. Run the C finalizers that the last collection found (GHC's
     doIdleGCWork, called before GarbageCollect).
  2. Collect: (collect g) through stats-collect!, so -s times it.
     With g = #f (the handler) it calls plain (collect): -s already
     wraps the whole handler, so stats-collect! there would count it
     twice.
  3. Drain the thread guardian (drain-unreachable-threads!), and drop
     the finished threads. Drain the weak guardian
     (drain-dead-cells!). If threads came back and some dead cell
     still has its key, decide the cells again, in rounds (Note
     [Unreachable threads]).
  4. Kill each dead cell and the weaks on its key (kill-dead-cells!,
     GHC's SET_HDR DEAD_WEAK). Their C work goes at the end of pending, so
     the order is GHC's finalizer_list.
  5. If there are Haskell finalizers, start one thread that runs
     runFinalizerBatch n arr (GHC's scheduleFinalizers): n a fixnum
     (Int, §8.1), arr a vector (Array#) in the guardian's order.
  6. Throw to each thread of step 3 by its status, and register it
     again (GHC's resurrectThreads, after scheduleFinalizers).

  M5's selector sweep goes here too (§8.2).

  After the step, gc-request-handler calls sched's
  bring-check-forward! (D294; Note [The allocation limit] in (vhc
  runtime sched)).

  The batch thread comes from sched's spawn-thread!: mask 0, at the
  back of the run queue, no quick-switch!. It looks up
  runFinalizerBatch itself, when it runs, not in the step. With no
  binding (tools, tests) run-finalizers-fallback does what base's
  does: from n-1 down to 0, each under catch#, its exception dropped
  (base calls getFinalizerExceptionHandler; we skip it).
  |#

  #| Note [Unreachable threads]

  A port of GHC 9.14.1's traverseWeakPtrList (rts/sm/MarkWeak.c,
  #7970) and resurrectThreads (rts/Schedule.c), D295.

  GHC decides the threads first: it resurrects the unreachable ones
  with all they reach, and only then decides the weak pointers. So a
  dead weak's finalizer keeps no thread alive (conc031), and a key a
  resurrected thread reaches keeps its weak (T7970).

  Here the thread guardian ((vhc runtime thread)) and the weak
  guardian report both after the same collection. When a thread came
  back and some dead cell still has its key, that key may be one the
  thread reaches. So the step decides again. It registers every cell
  again and holds only the threads (reregister-cells!). Then it
  collects fully. A cell reported again is dead; the others are
  alive. Note [Weak liveness] in (vhc runtime weak) says why it works.
  If that collection gave new threads (old ones the first collection
  did not look at), the round repeats with them. Each round needs a
  new thread, so it ends. In any other case every drained cell is
  dead.

  This is not rare. In base, Handle and ForeignPtr finalizers reach
  their keys, so their dead cells still have their keys. Most
  resurrections with such dead weaks cost one more full collection.
  It is bounded by the resurrections, which are not a steady state.

  settle must not use the cell list after reregister-cells!. If it
  did, the list would hold the cells across the collection, and a
  held cell's finalizer would keep other cells' keys alive. Chez does
  not keep a local that the code no longer uses, so not using it is
  enough.

  Then, after the batch thread is queued (GHC's order), each thread is
  thrown to with raise-in! (sched), by its status at that moment. It
  is taken off its queue, and its mask is ignored, as GHC's
  throwToSingleThreaded does.

  - status-blocked-on-mvar (1) and status-blocked-on-mvar-read (14):
    blockedIndefinitelyOnMVar;
  - status-blocked-on-black-hole (2): nonTermination;
  - status-blocked-on-stm (6): blockedIndefinitelyOnSTM;
  - status-blocked-on-msg-throw-to (12) and status-running (0):
    nothing, as GHC's continue. A 0 is a thrower that was woken when
    its target, earlier in the batch, died. Or it is a main reused by
    a tool reset;
  - status-blocked-on-foreign-call (10) and its interruptible form
    (11): nothing. Such a thread is in a safe C call: it is the
    current thread, so it is never in a batch. While a callback runs,
    its incall record holds it strongly (GHC's suspended_ccalls, Note
    [Incall levels] in (vhc runtime callback));
  - anything else: nothing. GHC calls barf there. Here it can't
    happen: the sleepers and the IO waiters are held, and the reset
    rule kills a tool's leftovers. And the handler must never raise.

  Each thread that is not finished is registered again. A waiter on a
  blackhole whose owner is in the same batch still gets
  nonTermination: the owner freezes at its own next step.

  Finished threads (status-finished 16, status-died 17) come back
  once and are dropped. Nothing here needs a current thread, so
  sched's deadlock loop runs it (deadlock-step!).
  |#

  #| Note [The handler context]

  Chez calls the handler at an interrupt check, when the count is 0.
  The handler itself runs at count 1. So gc-collect!:

  - runs at count 1 or more. The perform*GC entries open a window
    first. No thread switch can happen during the step, so the guard
    around each C call is safe;
  - may run with no current thread: the idle loop's window before
    poll (the most common: a request deferred on the way into the
    idle loop, D298), poll-waiters!'s EINTR window, and the deadlock
    step. Nothing here needs one;
  - must always collect, and must never raise: the handler can't be
    returned to after an escape (s/7.ss, $collect-rendezvous). So each
    C call is guarded, and the report of a raise is guarded too;
  - never runs Haskell code. The Haskell finalizers run in their own
    thread, later. A C finalizer may call back into Haskell (S06):
    then that code runs here, with interrupts off. GHC stops the
    program there ("a C finalizer called back into Haskell"), and so
    does a callback of (vhc runtime callback). A plain Chez callable
    does not (§11). With no current thread (above, and the exit with no
    flush), a thunk the callback leaves under evaluation is
    blackholed with no owner: a later forcer gets <<loop>>. A block
    there is a Chez error: the guard reports it. finalizeWeak# and
    take-dead-weaks! run their C finalizers with no such guard
    (Note [C finalizers run atomically] in (vhc runtime weak)).
  |#

  #| Note [C finalizers at the next collection]

  GHC runs the C finalizers of the weaks found dead in a collection at
  the start of the next one (doIdleGCWork), or at exit. So do we:
  step 4 keeps them in pending and step 1 runs them. Each entry is
  taken off pending before it runs, so a performGC from a callback
  doesn't run it twice.

  Each C call goes through call-c-finalizer, which runs it with
  interrupts off (Note [C finalizers run atomically] in (vhc runtime
  weak)). It can raise (a callback that raises, a bad fptr). If the
  raise comes after call-c-finalizer's window opened, the count stays
  one up. If it comes before, it doesn't. So the guard puts the count
  back to the step's n, whatever it is, and
  prints "PROG: a C finalizer raised an exception: TEXT". The other C
  finalizers still run. GHC's can't raise.

  During step 1 the current thread's handler list is empty. Else a
  Haskell raise in a callback would escape to a catch# frame of the
  interrupted thread, out of the step. With no frame it is a plain
  Scheme raise, and the guard catches it.
  |#

  ;;; State

  ;; The C work for the next collection, oldest first: (cell . C
  ;; finalizers) entries from kill-dead-cells!.
  (define pending '())

  ;; How many entries are in pending. For the tests.
  (define (pending-c-finalizer-count) (length pending))

  ;; For the tests (tests/run.ss, after each file): drops the pending
  ;; C work and takes sched's deadlock hooks off. Only hs-main sets
  ;; the hooks: a file that set them and crashed would leave them on
  ;; for the next files. The tool reset (reset-haskell-state!) keeps
  ;; both: hs-main runs Haskell code after it (the exit's flush).
  (define (reset-gc-for-tests!)
    (set! pending '())
    (set-deadlock-hooks! #f #f))

  ;;; The step

  ;; The disable count now. It must be 1 or more: the enable then
  ;; never reaches 0, so no event runs.
  (define (disable-count)
    (let ([m (disable-interrupts)])
      (enable-interrupts)
      (- m 1)))

  ;; Brings the disable count to n (1 or more), from any count.
  (define (set-count! n)
    (let up ([m (disable-interrupts)])
      (if (< m n)
          (up (disable-interrupts))
          (let down ([m m])
            (when (> m n)
              (down (enable-interrupts)))))))

  ;; What Chez prints for e, or a fixed text if that raises.
  (define (condition-text e)
    (guard (x [else "an error that can't be displayed"])
      (if (condition? e)
          (call-with-string-output-port (lambda (p) (display-condition e p)))
          (format "~s" e))))

  ;; Says on stderr that a C finalizer raised e. Never raises.
  (define (report! e)
    (guard (x [else (void)])
      (error-belch! (string-append "a C finalizer raised an exception: "
                                   (condition-text e)))))

  ;; Runs the pending C work, each call guarded, with the current
  ;; thread's handlers hidden. n: the disable count to go back to.
  (define (run-pending! n)
    (define (call fptr ptr flag eptr)
      (guard (e [else (set-count! n) (report! e)])
        (call-c-finalizer fptr ptr flag eptr)))
    (let* ([t (current-thread)]
           [saved (and t (thread-handlers t))])
      (when t (thread-handlers-set! t '()))
      (let loop ()
        (when (pair? pending)
          (let ([entry (car pending)])
            (set! pending (cdr pending))
            (run-c-work! entry call)
            (loop))))
      (when t (thread-handlers-set! t saved))))

  ;; The collection step: Note [The collection step]. g: a generation,
  ;; or #f for the handler's (collect). Count 1 or more, with or
  ;; without a current thread (Note [The handler context]).
  (define (gc-collect! g)
    (let ([n (disable-count)])
      (run-pending! n)
      (if g (stats-collect! g) (collect))
      (let-values ([(threads cells)
                    (settle (unfinished (drain-unreachable-threads!))
                            (drain-dead-cells!)
                            g)])
        (let-values ([(fs work) (kill-dead-cells! cells)])
          (set! pending (append pending work))
          (when (pair? fs)
            (spawn-batch! (length fs) (list->vector fs))))
        (for-each resurrect! threads))))

  ;;; Unreachable threads
  ;;; Note [Unreachable threads].

  ;; Is t finished or dead?
  (define (finished? t)
    (let ([s (thread-status t)])
      (or (= s status-finished) (= s status-died))))

  ;; The threads of ts that are not finished.
  (define (unfinished ts)
    (filter (lambda (t) (not (finished? t))) ts))

  ;; Two values: the threads to throw to and the dead cells. The
  ;; threads and cells came back from the same collection. g is
  ;; gc-collect!'s: a generation, or #f on the handler route.
  (define (settle threads cells g)
    (cond
      [(and (pair? threads) (cells-undecided? cells))
       (reregister-cells! cells)
       (decide-again threads g)]
      [else (values threads cells)]))

  ;; One more round: a full collection with only threads held.
  (define (decide-again threads g)
    (let ([full (collect-maximum-generation)])
      (if g (stats-collect! full) (collect full)))
    (let* ([new (unfinished (drain-unreachable-threads!))]
           [cells (drain-dead-cells!)]
           [threads (append threads new)])
      (if (pair? new)
          (settle threads cells g)
          (values threads cells))))

  ;; Throws to t by its status now, then registers it again unless it
  ;; is done.
  (define (resurrect! t)
    (let ([s (thread-status t)])
      (cond
        [(or (= s status-blocked-on-mvar) (= s status-blocked-on-mvar-read))
         (raise-in! t #f (blocked-on-mvar-value) blocked-on-mvar-message)]
        [(= s status-blocked-on-black-hole)
         (raise-in! t #f (non-termination-value) non-termination-message)]
        [(= s status-blocked-on-stm)
         (raise-in! t #f (blocked-on-stm-value) blocked-on-stm-message)]
        [else (void)]))
    (unless (finished? t)
      (register-thread! t)))

  ;; The C finalizers at exit, GHC's hs_exit_ (runAllCFinalizers):
  ;; first the pending ones, then those of every live weak, each
  ;; cell detached so it runs once. Haskell finalizers don't run.
  ;; rts's exit calls it, unless fast (Note [Program exit] in
  ;; (vhc runtime entry)). Runs in a window, like the perform*GC
  ;; entries, with the same guard per call.
  (define (run-exit-c-finalizers!)
    (disable-interrupts)
    (let ([n (disable-count)])
      (run-pending! n)
      (set! pending (detach-live-c-work!))
      (run-pending! n))
    (enable-interrupts)
    (void))

  ;; sched's deadlock step (Note [Deadlock] in (vhc runtime sched)),
  ;; GHC's scheduleDetectDeadlock: the step with a full collection.
  ;; Returns #t when the loop should wait for a signal: the flag is on
  ;; and some signal has a Haskell handler. Count 1, no current
  ;; thread.
  (define (deadlock-step!)
    (gc-collect! (collect-maximum-generation))
    (and (install-signal-handlers?) (any-user-handlers?)))

  ;; The collect-request-handler: hs-main installs it. See Note [The
  ;; allocation limit] in (vhc runtime sched) for the second call.
  (define (gc-request-handler)
    (gc-collect! #f)
    (bring-check-forward!))

  ;;; The batch thread

  ;; Starts the thread that runs the n finalizers in arr.
  (define (spawn-batch! n arr)
    (spawn-thread! (lambda (s) (run-batch n arr) 0)))

  ;; runFinalizerBatch n arr, or the fallback when it is not bound.
  (define (run-batch n arr)
    (if (top-level-bound? run-finalizer-batch-name)
        (apply3 (whnf (top-level-value run-finalizer-batch-name)) n arr 0)
        (run-finalizers-fallback n arr)))

  ;; base's runFinalizerBatch: the finalizers in arr from n-1 down to
  ;; 0, each under catch#, its exception dropped.
  (define (run-finalizers-fallback n arr)
    (let loop ([i (- n 1)])
      (when (>= i 0)
        (prim:catch^ (lambda (s) (apply1 (whnf (vector-ref arr i)) s))
                     (lambda (e s) 0))
        (loop (- i 1)))))

  ;;; The GC entries
  ;;; performGC is a minor collection; performMajorGC and
  ;;; performBlockingMajorGC a full one. Each runs the step in a
  ;;; window, so finalizers get scheduled as after GHC's performGC.

  (define (collect-in-window! g)
    (disable-interrupts)
    (gc-collect! g)
    (enable-interrupts)
    (void))

  ;; performGC: the step with a minor collection.
  (define (rts:performGC)
    (collect-in-window! 0))

  ;; performMajorGC: the step with a full collection.
  (define (rts:performMajorGC)
    (collect-in-window! (collect-maximum-generation)))

  ;; performBlockingMajorGC: the same as performMajorGC (one
  ;; capability: nothing to block).
  (define (rts:performBlockingMajorGC)
    (collect-in-window! (collect-maximum-generation))))
