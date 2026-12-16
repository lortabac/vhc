;;; The scheduler (spec §8.2, §8.6, D236): the run queue, the switch,
;;; fork#, forkOn#, yield#, thread exit, the block and wake API that
;;; MVar#, blackholes and throwTo build on, and delay#, waitRead# and
;;; waitWrite# (Note [Timers and IO]).
;;;
;;; Every thread runs in an empty continuation
;;; (run-in-empty-continuation, Note [The empty continuation] in (vhc
;;; runtime prims)). So a thread never returns: it ends in
;;; thread-exit!, which jumps to the next thread. See Note [The
;;; switch] and Note [Windows in sched].
;;;
;;; The main thread is the current thread when this library loads. In
;;; a program hs-main runs it in an empty continuation too
;;; (run-main-thread!). In a tool (vhc-run's NAMEs, the tests) it is
;;; the tool's own thread: it never starts in an empty continuation,
;;; so its continuation holds the tool's frames and winders. A Chez
;;; error or an uncaught Haskell exception in a forked thread goes to
;;; base-exception-handler, not to the tool's guard: a tool that forks
;;; sets base-exception-handler to one that calls (vhc runtime
;;; control)'s handle-uncaught!. Set it, don't parameterize it:
;;; a parameterize is undone in the empty continuation.
;;;
;;; The scheduler holds strongly the threads in the run queue, the
;;; sleepers and the IO waiters (D103), and nothing else. It holds
;;; the main thread weakly. thread's registry (listThreads#) holds
;;; every thread weakly too. (current-thread) is #f while the
;;; scheduler itself runs.
;;;
;;; The timer preempts the running thread at the end of each slice
;;; (Note [The timer]).
;;;
;;; Async exceptions are delivered here: the thread's pending list,
;;; deliver-pending! and the safe points (Note [Delivery]).
;;; (vhc runtime async) has killThread#.
;;;
;;; Later tasks (docs/spec.md §8.6, M4): deadlock detection (nothing
;;; to run and no waiter is a Chez error here).
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - top-level variables that are set! (the queue, the sleepers, the
;;;   IO waiters, the poll buffer and its flag, the counts, the
;;;   timer's state);
;;; - work at load: main-cell holds the current thread then, the
;;;   blackhole hooks are set in thunk (Note [Blackholes and waiters]
;;;   in (vhc runtime thunk)), and timer-interrupt-handler is set to
;;;   timer-expired!;
;;; - set-cdr! on the queue's pairs: the last one (enqueue!), and a
;;;   middle one and the moved one (promote!, unqueue!); and on the IO
;;;   waiters' last pair (append-io-waiter!);
;;; - the symbols 'delay, 'read and 'write in blocked-on, read with
;;;   case: thread's blocked-on field mixes tags and records (see the
;;;   header of (vhc runtime thread));
;;; - a wake value that is a Haskell value or the async marker, a
;;;   private record (Note [Delivery]);
;;; - call/cc in deliver-pending! (Note [Delivery]): every other
;;;   capture is call/1cc;
;;; - mvar-remove-hook, set! by mvar at load (mvar imports sched);
;;; - names with `:` and `^` (Note [Primop names] in (vhc backend
;;;   names)).
;;; The source is the same in both variants.
(library (vhc runtime sched)
  (export ;; Primops
          prim:fork^ prim:forkOn^ prim:yield^
          prim:delay^ prim:waitRead^ prim:waitWrite^
          ;; The run queue and the switch
          enqueue! switch-out! switch-in! run-next!
          ;; Blocking and waking
          suspend! block! wake! remove-from-waiters!
          ;; Async exceptions
          deliver-pending! throw-to-self! raise-async-self! queue-throwto!
          raise-in! async-marker interruptible-now? remove-blocked!
          set-mvar-remove-hook!
          ;; Threads
          fork! fork-on! thread-exit! run-main-thread! main-thread?
          ;; The tool rule
          reset-scheduler!
          ;; The timer
          timer-expired! set-scheduler-quantum! scheduler-quantum
          ;; For the tests
          run-queue-length live-thread-count timer-counts
          scheduler-tick-rate next-tick-rate
          sleeper-count io-waiter-count waiter-rounds)
  (import (chezscheme)
          (vhc runtime thread)
          (vhc runtime thunk)
          (vhc runtime apply)
          (only (vhc runtime ffi) foreign-call current-errno set-current-errno!)
          (only (vhc runtime platform) pollin pollout const-eintr)
          (only (vhc runtime rtsflags) default-quantum-ns)
          (only (vhc runtime stats) time->ns monotonic-ns)
          (only (vhc runtime prims) run-in-empty-continuation))

  #| Note [The switch]

  A thread that is not running keeps in its cont field what resumes
  it: the call/1cc continuation taken by suspend!, or, for a thread
  that never ran, its start procedure. Both take the wake value.

  suspend! is the one capture point. It stores k, switch-out!s the
  thread and runs run-next!. yield# queues the thread first, block!
  does not. run-next! pops the next thread and switch-in!s it: the
  live state comes back from its fields, cont is cleared (a second
  resume is then a named error, and the stack can go), and cont is
  called with the wake value. A blocked thread is resumed by wake!:
  it sets the wake value and queues the thread. Only switch-in!
  calls a continuation.

  The live state that moves: the update-list head and the-blackhole
  (thunk), errno (ffi's errno-cell) and the allocation counter.
  switch-out! sets the-blackhole to the no-thread one, so it never
  pins a thread that is not running (D103). The rest (mask,
  handlers, trec, pending, metacont) is read through
  (current-thread), so nothing to move.

  call/1cc for the switch. deliver-pending!'s call/cc promotes the
  thread's active one-shot continuations to multi-shot ones (csug,
  call/1cc): its suspend! one and its frame escapes still work, they
  just cost a copy (D278 (4), Note [Delivery]).

  A thread woken by its op keeps the value: wake! with a value that is
  not the async marker means the op is done. throwTo never writes the
  marker over such a value: it writes it only on a thread still
  blocked, after the hook took it off its queue (Note [Delivery]).

  The timer handler is a capture point too, through suspend!: it
  queues the thread first, as yield# (Note [The timer]).
  |#

  #| Note [Windows in sched]

  Every read-then-write of the queue, the counts and the moved state
  is between disable-interrupts and enable-interrupts (D236 (2)).
  Never with-interrupts-disabled: it is a dynamic-wind, which would
  also run at every switch. The one dynamic-wind on purpose is the
  portable run-in-empty-continuation's with-exception-handler: it
  runs two small winders at each switch there. Nothing in a window
  raises. The count nests, so enqueue! has its own window inside the
  others.

  suspend! and block! need the disable count to be exactly 1 at
  entry: one window, open. switch-in! jumps with interrupts still
  off, and every landing turns them on once: suspend!'s return and
  start-thread!'s first line. So the next thread runs with them on,
  and the count stays balanced across threads. A caller with two
  windows open would leave the next thread with interrupts off.

  deliver-pending! runs with the count at exactly 1 (it checks). It
  turns interrupts on before it escapes to the handler (count 0 at
  the landing) or exits the thread. It returns only in a resumer (a
  thread that forced a frozen thunk), with the count at 1 again: the
  caller then enables, as if deliver-pending! had not run.

  A round of the waiters and the idle loop (Note [Timers and IO]) run
  with the count at 1 and no current thread. A poll that failed with
  EINTR opens one window, in any round (poll-waiters!):
  enable-interrupts then disable-interrupts, so Chez runs the signal
  handlers it deferred. In practice only the idle wait gets EINTR: a
  poll with timeout 0 does not on Linux.

  The errors (nothing to run, a thread with no continuation, a poll
  that failed) turn interrupts on first. wake!'s error ("not
  blocked") turns them fully on: it may come from inside a caller's
  window (MVar#).

  With preemption, a window is the only thing that keeps another
  thread out. The timer handler runs at an interrupt check with the
  count at 0, so never inside a window. Code between two windows can
  be switched out at any call: don't keep a read of shared state
  from one window to the next.
  |#

  #| Note [The timer]

  A slice is one timer expiry: switch-in! arms (set-timer n), and the
  handler, timer-expired!, runs when the n ticks are used. A tick is
  one interrupt check: a non-leaf call or a loop head. So a loop that
  never allocates is preempted too (GHC needs -fno-omit-yields for
  that).

  n comes from the quantum (-C, 20 ms by default) and tick-rate, the
  ticks per ms of mutator time. At each expiry the handler takes a
  sample: the slice's ticks over its monotonic time minus the
  collector's time in it. A sample is held within x2 of the rate and
  counts half (next-tick-rate). Every slice gives one, however short,
  so a rate that went too low always comes back, by x1.5 a slice. C
  calls count as mutator time: a slice with a long C wait pulls the
  rate down by x0.75. Such samples are kept: a slow program looks
  the same, and its rate must go down. The rate starts at 200000
  ticks/ms (spike S4). Tick rates differ a lot
  between programs (a tight loop 1.2M/ms, an interpreter 200k/ms, a
  C call 0), so a fixed n would not do. Collections and C calls make
  a slice longer: they don't tick.

  Why not an OS interval timer: its signal makes poll, sleep and C
  code in general fail with EINTR every slice (GHC's #10840, why its
  ticker is a thread), setitimer timers survive execve, and macOS has
  no timer_create.

  The handler:
  - Chez calls it from its event check, with the disable count at 0
    and the timer off. So it never runs inside a window (D109: the
    thunk windows have no check either). Its own work is one window.
  - No current thread (the scheduler itself): nothing. The next
    switch-in! arms.
  - The marked spot. A pending async exception at mask 0, outside
    atomically#: arm the timer, deliver (Note [Delivery]), and in a
    resumer enable and return. The arm comes first: the delivery
    escapes, and the timer is off in the handler, so the thread would
    never be preempted again (spike S10, case 10b).
  - Another thread runnable, or a sleeper or IO waiter: queue the
    current one and suspend! it (count exactly 1), as yield#. So
    run-next! runs a round of the waiters (Note [Timers and IO]). The
    next thread's switch-in! arms.
  - Else, or inside atomically#: arm again and return, no capture.
    STM writes TVars in place, so a switch inside a transaction would
    break isolation. Until S03 a looping transaction keeps the CPU,
    and sleepers wake late.
  The -K walk and the allocation limit (S02.T05, T06: through
  raise-async-self!) and S04 (pending signals) add their checks at
  the marked spot, before the switch.

  -C0 (quantum 0): slices of quick-switch-ticks while another thread
  is runnable or a thread sleeps or waits on IO, else the default 20
  ms (GHC's rule, Schedule.c). Only fork# trims a running slice: a
  wake! does not.

  fork# is GHC's context_switch: the parent goes on for at most
  quick-switch-ticks (GHC: the rest of its nursery block), then the
  expiry puts it at the back of the queue. That slice gives no rate
  sample (context-switch?). forkOn# keeps the slice (GHC's
  stg_forkOnzh sets no context_switch), but arms the timer if it was
  off. A child never runs at once: main/fork-noyield (checked with
  GHC) prints main first.

  reset-scheduler!, the exit (rts) and the idle loop turn the timer
  off. The handler does nothing in the idle loop anyway (no current
  thread).
  |#

  #| Note [Timers and IO]

  delay#, waitRead# and waitWrite# port GHC's non-threaded select
  manager (rts/IOManager.c, rts/posix/Select.c,
  scheduleCheckBlockedThreads in rts/Schedule.c), with poll for
  select.

  - delay# puts the thread in sleepers, sorted by wake-at: monotonic
    ns, an exact integer, so it never overflows. It goes before the
    first thread with a wake-at not smaller (GHC). Status 5. A delay
    of 0 or less is no special case: the thread blocks and the next
    round wakes it, to the front. So it runs before the other
    runnable threads (GHC), it is not a yield.
  - waitRead# and waitWrite# append the thread to io-waiters (FIFO,
    GHC's blocked_queue), with fd set. Status 3 or 4. They always
    block, even on a ready fd (GHC): the next round wakes the thread.
    A negative fd is a Chez error before blocking: poll ignores it,
    so the thread would never wake. So is an fd above 2^31-1: it does
    not fit a pollfd.

  A round (check-waiters!) runs at every run-next! while there are
  waiters: a block, a yield, an exit, a timer switch. It reads the
  clock and wakes the sleepers whose time came. If one woke, it stops
  there (GHC). Else, with IO waiters, it polls them with timeout 0.
  An fd with any revents wakes its thread: the event asked, or
  POLLERR, POLLHUP, POLLNVAL. So a bad fd wakes its thread and the
  wait returns (D236 (10)); GHC raises.

  Woken sleepers and IO waiters go to the front of the run queue, one
  by one (GHC's pushOnRunQueue). Several in one round run newest
  first. MVar# and blackhole wakes go to the back (wake!, GHC's
  tryWakeupThread).

  Cost: with sleepers, one clock read per switch. With IO waiters, a
  poll syscall (about 150 ns) and the buffer fill per switch. GHC's
  select costs the same.

  The idle loop: the run queue is empty and there are waiters. The
  timer goes off, and idle-loop! runs in an empty continuation
  (D271): so the last blocked thread's frames are not held while
  idle. No thread is current; the disable count stays 1. Each of its
  rounds (wait-for-waiters!) waits in poll: until the first
  sleeper's wake-at, rounded up to a ms and at most 2^31-1 ms, or
  with no timeout when only IO waiters are left. It loops until a
  thread is runnable.

  EINTR: one window (Note [Windows in sched]), so the deferred Chez
  signal handlers run. They see (current-thread) #f. Then the
  sleepers are checked again. S04 starts the handler threads for
  pending signals at the marked spot. A signal that comes after the
  window and before the next poll is only seen at the timeout (GHC's
  select has the same race). Any other poll error turns interrupts
  on and is a Chez error.

  errno: the round's poll is a foreign-call, so it writes the errno
  cache. A round runs only with no current thread: switch-out! saved
  the cache in the thread, and switch-in! puts it back. So the cache
  is scratch there. foreign-call finds poll lazily (a lookup and an
  eval): ensure-poll! does that once, at the top of each primop and
  before its window. Rounds run only when there are waiters, so
  after that.

  D103: sleepers and io-waiters hold their threads strongly, as GHC's
  sleeping_queue and blocked_queue (roots). Such a thread is never
  BlockedIndefinitely. Deadlock detection (S04: a collection, then a
  wait for a signal) only runs when the run queue, the sleepers and
  the IO waiters are all empty. Threads blocked on an unreachable
  MVar are still found at every major collection, sleepers or not
  (GHC's resurrectThreads). Nothing collects while idle (GHC's
  non-threaded RTS neither).

  remove-from-waiters! is S02's hook (throwTo, killThread of a thread
  in threadDelay): GHC's syncDelayCancel and syncIOCancel. See Note
  [Removing a blocked thread].
  |#

  #| Note [Removing a blocked thread]

  throwTo (S02) must take a blocked thread out of what it waits on
  before it raises in it (GHC's removeFromQueues). The thread's
  blocked-on says where it is:

  - an MVar waiter (status 1 or 14): remove-from-mvar-queue!, in mvar;
  - a blackhole waiter (status 2): remove-from-blackhole-queue!, in
    thunk;
  - 'delay, 'read or 'write (status 5, 3, 4): remove-from-waiters!,
    here;
  - a throwto-msg (status 12, BlockedOnMsgThrowTo): the thread's own
    entry, in its target's pending: remove-from-pending-queue!, here
    (GHC's doneWithMsgThrowTo);
  - a TVar list (status 6, BlockedOnSTM): S03 adds the case.

  Each hook lives with the queue it unlinks from. All take the
  thread, run with interrupts off and give #t when they unlinked it.
  blocked-on stays set then, so the thread is still blocked and
  wake! takes it. #f: the thread is not there (its op committed, or
  it waits on something else).

  The protocol, in one window: interrupts off; the hook for the
  thread's blocked-on; on #t, wake! the thread (or deliver some other
  way). Never wake! a thread without removing it first. A sleeper or
  IO waiter would then be woken again by the next round: a thread
  queued twice is switch-in!'s "no continuation" error. An MVar or
  blackhole waiter would stay in its queue as a stale waiter.

  remove-blocked! does the dispatch: the four hooks, in turn (mvar's
  through mvar-remove-hook).

  The landing: a woken thread goes on in suspend!'s return, so in
  block!'s too. The check for async exceptions is there, and raises
  there (Note [Delivery]). That covers every caller of block!: the
  MVar primops, delay#, waitRead# and waitWrite# (block! in tail
  position), and thunk's wait!, which calls the block hook not in
  tail position and then forces the thunk again whatever the wake
  value is. A check where each caller lands would miss wait!.
  |#

  #| Note [Delivery]

  A port of GHC 9.14.1's rts/RaiseAsync.c (raiseAsync,
  maybePerformBlockedException, throwToSelf) and rts/Exception.cmm
  (stg_killMyself, stg_unmaskAsyncExceptionszh).

  A thread's pending field holds the async exceptions thrown at it
  (throwto-msg records, first to deliver first: GHC's
  blocked_exceptions). Only the thread itself raises them, at a safe
  point, in its own stack: its escapes and its continuation are
  there. GHC raises from the thrower's side (raiseAsync). With one
  capability the target runs no Haskell code before its next safe
  point, so the two look the same, except for one case: a thread that
  forces a thunk the target was evaluating, before that step, blocks
  until the target delivers (GHC froze the thunk already; docs/spec.md
  §11).

  The order (GHC's blockedThrowTo): a new entry goes at the front,
  so the newest is delivered first (LIFO). The one exception is a
  raised entry (below): it stays first.

  Raised entries. When GHC would raise now (throwTo's target can take
  it: raise-in!, called by (vhc runtime async)), the entry goes at the
  front with raised? #t. A blocked target is first taken off its
  queue and woken with the async marker; a runnable one is just left
  in the run queue. GHC's raise leaves the target masked, or dead
  without a frame. So while the first entry is raised, throwTo treats
  the target as masked (the thrower blocks), or as dead if it has no
  frame (0). A thread has at most one raised entry. Every runnable
  thread that is not current goes on at safe point (i) or (iv), so it
  takes the raised entry before any Haskell code.

  A target with no frame and nothing under evaluation (no saved head)
  dies at once, in the thrower's window (GHC's STOP_FRAME case): off
  the run queue or its block queue, status died. Not main.

  thread-exit! wakes, with 0, every thrower still blocked on one of
  the thread's entries, and empties pending (GHC's
  awakenBlockedExceptionQueue, also for a thread that died).

  deliver-pending! (count exactly 1) takes the first entry and:
  - wakes its source with 0, if the source is blocked on this entry
    (a blocked thrower, GHC's tryWakeupThread);
  - takes the continuation K with call/cc, and freezes the update
    list down to the innermost frame's head with one record (thunk's
    freeze-update-list!, Note [Freezing] in (vhc runtime thunk)). Its
    resume calls K with 'resume;
  - cuts the head to the frame's head, writes the frame's mask (1
    stays 1, else 2, GHC's Note [Apply the handler directly in
    raiseAsync]) and escapes to the frame with a thrown record. The
    landing is catch#'s. With no frame the thread exits with status
    died (GHC: ThreadKilled); in the main thread that is a Chez error
    (a program's main always has runMainIO's frame).
  A resumer (a thread that forces a frozen thunk, Note [Resuming] in
  (vhc runtime thunk)) calls the record's resume at count 1: then
  deliver-pending! returns in the resumer, and its caller goes on
  (Note [Windows in sched]). A delivery to a resumer inside the
  resumed region may make several records (the run rule, Note
  [Freezing]): deliver-pending! does not look at them.

  The safe points, where a thread looks at its pending list:
  (i) suspend!'s return. The async marker as the wake value means
    throwTo took the thread off the queue it waited on: deliver,
    then, in a resumer, call the caller's resume (the op runs
    again). Any other value with mask 0 and no transaction: deliver,
    and in a resumer return the value: the op was done before the
    exception came (GHC's woken.hs, spike S10 case 14). So throwTo
    must never write the marker over a value.
  (ii) block!'s entry, when the thread can be interrupted in that
    block (interruptible-now?: mask 0, or mask 2 and an
    interruptible status, GHC's interruptible()): take the thread off
    the queue it was just put on (remove-blocked!), deliver, and in
    a resumer call resume. This also covers a thrower that has its
    own pending entries (GHC's stg_killThreadzh).
  (iii) control's restore-mask! to 0, which unmaskAsyncExceptions#
    and every return to mask 0 use: the mask is written first, then
    the list is looked at, in one window (stg_unmaskAsyncExceptionszh).
  (iv) start-thread!, before the action, at mask 0: a thread killed
    before it ran dies with nothing run (no frame yet).
  (v) the marked spot in timer-expired!, at mask 0 (Note [The timer]).

  A thread inside atomically# (trec set) is never delivered to: the
  entry stays queued until a safe point after the transaction (until
  S03, which aborts the transaction instead). A self-throw there is a
  Chez error naming S03.

  The self-throws:
  - throw-to-self! (killThread# on the current thread,
    stg_killMyself): the entry goes at the front, and is delivered at
    once, mask or not (GHC #3279).
  - raise-async-self! (the runtime's own: -K, the allocation limit,
    GHC's throwToSelf): at mask 0 the same, else the entry goes in
    as any other (LIFO), with source #f, and waits for a safe point
    (Note [Throw to self when masked] in GHC's RaiseAsync.c).

  Memory: a frozen record holds K, so the whole Chez stack below the
  handler stays alive while a frozen thunk does (GHC keeps AP_STACKs
  of the same size).
  |#

  ;;; State

  ;; The run queue: a list, first to run first. run-tail is its last
  ;; pair. Both '() when empty.
  (define run-head '())
  (define run-tail '())

  ;; Threads that have not exited, main included.
  (define live-threads 1)

  ;; Set by fork#: the slice was cut short, so its expiry takes no
  ;; rate sample (GHC's context_switch, Note [The timer]).
  (define context-switch? #f)

  ;; The main thread, held weakly: a blocked main that nothing else
  ;; holds must be collectable (D103, §8.6). The car is the thread, or
  ;; #!bwp once it is gone.
  (define main-cell (weak-cons (current-thread) '()))

  ;; The main thread, or #!bwp if it was collected. #!bwp is never
  ;; eq? to a thread.
  (define (main) (car main-cell))

  ;; The async marker's type. Private, so no Haskell value is eq? to
  ;; the marker (a wake value can be any Haskell value, a placeholder
  ;; symbol too).
  (define-record-type async-wake
    (nongenerative vhc:async-wake)
    (sealed #t))

  ;; The wake value that says: throwTo took the thread off its queue
  ;; (Note [Delivery]).
  (define async-marker (make-async-wake))

  ;; mvar's remove-from-mvar-queue!, set by mvar at load: mvar imports
  ;; sched, so sched can't import it. Until then nothing is an MVar
  ;; waiter.
  (define mvar-remove-hook (lambda (t) #f))

  ;;; The timer
  ;; See Note [The timer].

  ;; What fork# leaves the parent, and a -C0 slice. Chez's own event
  ;; granularity.
  (define quick-switch-ticks 1000)

  ;; Ticks per ms: the first guess (spike S4) and the bounds.
  (define initial-tick-rate 200000)
  (define min-tick-rate 1000)
  (define max-tick-rate 100000000)

  ;; The quantum in ns (-C). 0: switch at every expiry.
  (define quantum-ns default-quantum-ns)

  ;; Ticks per ms of mutator time, learned at each expiry.
  (define tick-rate initial-tick-rate)

  ;; The current slice: its ticks, and the monotonic and collector
  ;; clocks when it was armed, in ns.
  (define slice-ticks 0)
  (define slice-start-ns 0)
  (define slice-gc-ns 0)

  ;; Expiries with a current thread, and the switches they made.
  (define expiries 0)
  (define timer-switches 0)

  ;; Should the timer run? The one place D267's choice goes: always,
  ;; or only with more than one live thread.
  (define (timer-wanted?) #t)

  ;; The real time spent in the collector so far.
  (define (collector-ns) (time->ns (current-time 'time-collector-real)))

  ;; The ticks for ns of mutator time at the current rate. At least
  ;; quick-switch-ticks, at most a fixnum.
  (define (ticks-for ns)
    (max quick-switch-ticks
         (min (most-positive-fixnum) (quotient (* ns tick-rate) 1000000))))

  ;; The ticks of the next slice.
  (define (slice-length)
    (cond
      [(> quantum-ns 0) (ticks-for quantum-ns)]
      [(and (null? run-head) (not (waiters?))) (ticks-for default-quantum-ns)]
      [else quick-switch-ticks]))

  ;; Starts a slice when the timer is wanted: notes its ticks and the
  ;; clocks, and sets the timer. Interrupts off: the timer starts
  ;; when they come back on.
  (define (arm-timer!)
    (when (timer-wanted?)
      (let ([n (slice-length)])
        (set! slice-ticks n)
        (set! slice-start-ns (monotonic-ns))
        (set! slice-gc-ns (collector-ns))
        (set! context-switch? #f)
        (set-timer n))))

  ;; The tick rate after a slice of ticks that took ns of mutator
  ;; time. The sample, held within x2 of rate, counts half, and the
  ;; result stays in the bounds. ns <= 0 (the clock did not move)
  ;; changes nothing.
  (define (next-tick-rate rate ticks ns)
    (if (<= ns 0)
        rate
        (let ([sample (max (quotient rate 2)
                           (min (* 2 rate) (quotient (* ticks 1000000) ns)))])
          (max min-tick-rate (min max-tick-rate (quotient (+ rate sample) 2))))))

  ;; The timer handler, set at load. Switches to the next thread when
  ;; one is runnable, else arms a new slice. Returns when the current
  ;; thread runs again.
  (define (timer-expired!)
    (disable-interrupts)
    (let ([t (current-thread)])
      (when t
        (let ([now (monotonic-ns)]
              [gc (collector-ns)])
          (set! expiries (+ expiries 1))
          (unless context-switch?
            (set! tick-rate
                  (next-tick-rate tick-rate slice-ticks
                                  (- (- now slice-start-ns) (- gc slice-gc-ns)))))))
      ;; The marked spot: S02.T05, T06 and S04 add their checks here,
      ;; for a current t (Note [The timer]).
      (cond
        [(not t) (enable-interrupts)]
        [(deliverable? t)
         (arm-timer!)
         (deliver-pending!)
         (enable-interrupts)]
        [(or (thread-trec t) (and (null? run-head) (not (waiters?))))
         (arm-timer!)
         (enable-interrupts)]
        [else
         (set! timer-switches (+ timer-switches 1))
         (enqueue! t)
         (suspend! return-0)])))

  ;; fork#: the parent keeps at most quick-switch-ticks of its slice.
  ;; Interrupts off.
  (define (quick-switch!)
    (let ([left (set-timer quick-switch-ticks)])
      (when (< 0 left quick-switch-ticks) (set-timer left)))
    (set! context-switch? #t))

  ;; forkOn#: the slice goes on, but the timer runs. Interrupts off.
  (define (ensure-armed!)
    (let ([left (set-timer 0)])
      (cond
        [(= left 0) (arm-timer!)]
        [else (set-timer left) (void)])))

  ;; Sets the quantum: ns, an exact integer >= 0 (-C). The next slice
  ;; uses it.
  (define (set-scheduler-quantum! ns)
    (unless (and (integer? ns) (exact? ns) (>= ns 0))
      (error 'set-scheduler-quantum! "not an exact integer >= 0" ns))
    (set! quantum-ns ns))

  ;; The quantum in ns.
  (define (scheduler-quantum) quantum-ns)

  ;;; Sleepers and IO waiters
  ;; See Note [Timers and IO].

  ;; The threads in delay#, sorted by wake-at, first to wake first.
  (define sleepers '())

  ;; The threads in waitRead# and waitWrite#, first to block first.
  ;; io-tail is its last pair. Both '() when empty.
  (define io-waiters '())
  (define io-tail '())

  ;; The pollfds of a round: 8 bytes per IO waiter (fd, events,
  ;; revents), grown by doubling. Not pinned: poll is a foreign-call
  ;; with no collection in it (Note [Foreign calls] in (vhc runtime
  ;; ffi)).
  (define poll-buffer (make-bytevector 64 0))

  ;; Did ensure-poll! run?
  (define poll-ready? #f)

  ;; The rounds so far, for the tests.
  (define rounds 0)

  ;; The longest poll timeout, in ms (an int32).
  (define max-poll-ms 2147483647)

  (define c-poll (foreign-call "poll" '(unlifted word int32) 'int32))

  ;; The largest fd poll takes (an int32).
  (define max-fd 2147483647)

  ;; Are there sleepers or IO waiters?
  (define (waiters?) (or (pair? sleepers) (pair? io-waiters)))

  ;; Sets the IO waiters to the list ts, and io-tail to its last pair.
  ;; Interrupts off.
  (define (set-io-waiters! ts)
    (set! io-waiters ts)
    (set! io-tail (if (null? ts) '() (last-pair ts))))

  ;; Puts t at the back of the IO waiters. Interrupts off.
  (define (append-io-waiter! t)
    (let ([cell (list t)])
      (if (null? io-waiters)
          (set! io-waiters cell)
          (set-cdr! io-tail cell))
      (set! io-tail cell)))

  ;;; The run queue

  ;; Puts t at the back of the run queue.
  (define (enqueue! t)
    (disable-interrupts)
    (let ([cell (list t)])
      (if (null? run-head)
          (set! run-head cell)
          (set-cdr! run-tail cell))
      (set! run-tail cell))
    (enable-interrupts))

  ;; Takes the first thread off the queue, or #f if it is empty.
  ;; Interrupts off.
  (define (dequeue!)
    (if (null? run-head)
        #f
        (let ([t (car run-head)])
          (set! run-head (cdr run-head))
          (when (null? run-head) (set! run-tail '()))
          t)))

  ;;; The switch
  ;;; See Note [The switch].

  ;; t stops running: the live state goes into its fields, and no
  ;; thread is current. Interrupts off.
  (define (switch-out! t)
    (thread-saved-head-set! t (update-list-head))
    (set-update-list-head! #f)
    (switch-blackhole! #f)
    (thread-errno-set! t (current-errno))
    (save-alloc-counter! t)
    (set-current-thread! #f))

  ;; t starts running: the live state comes from its fields, then its
  ;; cont is called with its wake value. Interrupts off: the landing
  ;; turns them on. Never returns. A Chez error if t has no cont (it
  ;; runs, or ended, or was queued twice).
  (define (switch-in! t)
    (let ([k (thread-cont t)]
          [v (thread-wake-value t)])
      (unless k
        (enable-interrupts)
        (error 'switch-in! "the thread has no continuation" (thread-id t)))
      (set-current-thread! t)
      (set-update-list-head! (thread-saved-head t))
      (thread-saved-head-set! t #f)
      (switch-blackhole! t)
      (set-current-errno! (thread-errno t))
      (load-alloc-counter! t)
      (thread-cont-set! t #f)
      (thread-wake-value-set! t 0)
      (arm-timer!)
      (k v)))

  ;; Puts t at the front of the run queue. Interrupts off.
  (define (push! t)
    (let ([cell (cons t run-head)])
      (when (null? run-head) (set! run-tail cell))
      (set! run-head cell)))

  ;; Runs the next thread of the queue, after a round of the waiters.
  ;; Interrupts off, no current thread. Never returns. With nothing
  ;; to run but waiters, the idle loop. With nothing at all, a Chez
  ;; error.
  (define (run-next!)
    (when (waiters?) (check-waiters!))
    (let ([t (dequeue!)])
      (cond
        [t (switch-in! t)]
        [(waiters?)
         (set-timer 0)
         (run-in-empty-continuation idle-loop!)]
        [else (no-runnable!)])))

  ;; Waits for a waiter to wake, then runs it. In an empty
  ;; continuation, interrupts off. Never returns.
  (define (idle-loop!)
    (wait-for-waiters!)
    (let ([t (dequeue!)])
      (if t
          (switch-in! t)
          (no-runnable!))))

  ;; Nothing to run: a Chez error, interrupts on.
  (define (no-runnable!)
    (enable-interrupts)
    (error 'no-runnable! "no threads to run: infinite loop or deadlock?"))

  ;;; Blocking and waking

  ;; Stops the current thread and runs the next one. Disable count
  ;; exactly 1 at entry (Note [Windows in sched]). Returns the wake
  ;; value when the thread runs again, with interrupts on. The return
  ;; is safe point (i): it covers block! and all its callers (Note
  ;; [Removing a blocked thread], Note [Delivery]).
  ;;
  ;; resume: a procedure of no arguments, the caller's way to go on
  ;; when an async exception took the thread off the queue it waited
  ;; in (GHC's stg_block_* return frames). An MVar op runs again; the
  ;; others give 0 (return-0). Called only in a resumer (D278 (1)).
  (define (suspend! resume)
    (let* ([t (current-thread)]
           [v (call/1cc
               (lambda (k)
                 (thread-cont-set! t k)
                 (switch-out! t)
                 (run-next!)))])
      ;; Count 1. Read the current thread again: in a resumer this code
      ;; runs in another thread than the one that blocked.
      (let ([me (current-thread)])
        (cond
          [(eq? v async-marker)
           (when (and (pair? (thread-pending me)) (not (thread-trec me)))
             (deliver-pending!))
           (enable-interrupts)
           (resume)]
          [(deliverable? me)
           (deliver-pending!)
           (enable-interrupts)
           v]
          [else (enable-interrupts) v]))))

  ;; Blocks the current thread on reason (thread-blocked-on says what
  ;; it can be) until wake!. status is the code threadStatus# gives
  ;; meanwhile (GHC's why_blocked, e.g. status-blocked-on-mvar).
  ;; Disable count exactly 1 at entry (Note [Windows in sched]), and
  ;; the thread already on the object's queue, so no waker can miss
  ;; it. Returns the wake value, with interrupts on. It returns
  ;; through suspend!, where async exceptions are raised, so a caller
  ;; need not check (Note [Removing a blocked thread]). resume is
  ;; suspend!'s.
  ;;
  ;; The entry is safe point (ii): with an exception pending and the
  ;; thread interruptible in this block, it is taken off the queue
  ;; again and the exception is raised instead (GHC's threadPaused,
  ;; then maybePerformBlockedException).
  (define (block! reason status resume)
    (let ([t (current-thread)])
      (thread-blocked-on-set! t reason)
      (thread-status-set! t status)
      (cond
        [(and (pair? (thread-pending t)) (interruptible-now? t status))
         (unblock-to-deliver! t)
         (deliver-pending!)
         (enable-interrupts)
         (resume)]
        [else (suspend! resume)])))

  ;; block!'s entry, before a delivery: takes t off the queue it was
  ;; just put on, and makes it running again. A Chez error if it is
  ;; not there. Count 1.
  (define (unblock-to-deliver! t)
    (unless (remove-blocked! t)
      (all-interrupts-on!)
      (error 'block! "the thread is not on the queue it blocks on" (thread-id t)))
    (thread-blocked-on-set! t #f)
    (thread-status-set! t status-running))

  ;; The resume of every wait that just gives 0 when it ends: yield#,
  ;; the timer, delay#, waitRead#, waitWrite#, a blackhole (thunk's
  ;; wait! forces the thunk again whatever it gets).
  (define (return-0) 0)

  ;; Makes the blocked thread t runnable: status running again, at the
  ;; back of the run queue. The caller keeps running (GHC's
  ;; tryWakeupThread). block! returns v in t. A Chez error if t is
  ;; not blocked; interrupts on first, even inside a caller's window.
  (define (wake! t v)
    (unless (thread-blocked-on t)
      (all-interrupts-on!)
      (error 'wake! "the thread is not blocked" (thread-id t)))
    (disable-interrupts)
    (thread-blocked-on-set! t #f)
    (thread-status-set! t status-running)
    (thread-wake-value-set! t v)
    (enqueue! t)
    (enable-interrupts))

  ;; Blocks the current thread on a thunk that owner evaluates. w is
  ;; its waiter (thunk's force-slow queued it). The disable count must
  ;; be exactly 1. The owner runs next (GHC's messageBlackHole). thunk
  ;; calls it through its hook.
  (define (block-on-blackhole! w owner)
    (promote! owner)
    (block! w status-blocked-on-black-hole return-0))

  ;; Moves t to the front of the run queue, if it is runnable and
  ;; queued (GHC's promoteInRunQueue). Else nothing.
  (define (promote! t)
    (disable-interrupts)
    (when (and (= (thread-status t) status-running)
               (pair? run-head)
               (not (eq? (car run-head) t)))
      (let loop ([prev run-head])
        (let ([cell (cdr prev)])
          (cond
            [(null? cell) (void)]
            [(eq? (car cell) t)
             (set-cdr! prev (cdr cell))
             (when (eq? cell run-tail) (set! run-tail prev))
             (set-cdr! cell run-head)
             (set! run-head cell)]
            [else (loop cell)]))))
    (enable-interrupts))

  ;; Takes t out of the run queue. #t if it was there. Interrupts off.
  (define (unqueue! t)
    (cond
      [(null? run-head) #f]
      [(eq? (car run-head) t) (dequeue!) #t]
      [else
       (let loop ([prev run-head])
         (let ([cell (cdr prev)])
           (cond
             [(null? cell) #f]
             [(eq? (car cell) t)
              (set-cdr! prev (cdr cell))
              (when (eq? cell run-tail) (set! run-tail prev))
              #t]
             [else (loop cell)])))]))

  ;;; Rounds of the waiters
  ;;; See Note [Timers and IO].

  ;; One round: wakes the sleepers whose time came, else polls the IO
  ;; waiters with timeout 0. Interrupts off, no current thread.
  (define (check-waiters!)
    (set! rounds (+ rounds 1))
    (unless (wake-sleepers! (monotonic-ns))
      (when (pair? io-waiters) (poll-waiters! 0))))

  ;; The idle loop's rounds: each waits in poll until the first
  ;; sleeper's time or an IO waiter is ready. Returns when a thread
  ;; is runnable, or no waiter is left. Interrupts off, no current
  ;; thread.
  (define (wait-for-waiters!)
    (set! rounds (+ rounds 1))
    (let loop ()
      (unless (wake-sleepers! (monotonic-ns))
        (poll-waiters! (idle-timeout))
        (when (and (null? run-head) (waiters?)) (loop)))))

  ;; Polls the IO waiters (maybe none) with timeout ms, and wakes the
  ;; ready ones. On EINTR, one window, then the sleepers whose time
  ;; came wake. Any other error is a Chez error, interrupts on.
  (define (poll-waiters! ms)
    (let* ([n (fill-poll-buffer!)]
           [r (c-poll poll-buffer n ms)])
      (cond
        [(> r 0) (wake-ready-io!)]
        [(= r 0) (void)]
        [(= (current-errno) const-eintr)
         ;; The deferred Chez signal handlers run here. S04 starts the
         ;; handler threads of pending signals here.
         (enable-interrupts)
         (disable-interrupts)
         (wake-sleepers! (monotonic-ns))
         (void)]
        [else
         (all-interrupts-on!)
         (error 'poll-waiters! "poll failed" (current-errno))])))

  ;; Wakes the sleepers with a wake-at up to now, to the front. Says
  ;; whether any woke.
  (define (wake-sleepers! now)
    (let loop ([woke? #f])
      (if (and (pair? sleepers) (>= now (thread-wake-at (car sleepers))))
          (let ([t (car sleepers)])
            (set! sleepers (cdr sleepers))
            (wake-to-front! t)
            (loop #t))
          woke?)))

  ;; The idle poll's timeout in ms: the first sleeper's wake-at
  ;; rounded up, or -1 (none) with no sleeper. The sleepers whose time
  ;; came are woken already.
  (define (idle-timeout)
    (cond
      [(pair? sleepers)
       (let ([ns (- (thread-wake-at (car sleepers)) (monotonic-ns))])
         (max 0 (min max-poll-ms (quotient (+ ns 999999) 1000000))))]
      [else -1]))

  ;; Writes the IO waiters' pollfds into poll-buffer, in list order.
  ;; Gives their number.
  (define (fill-poll-buffer!)
    (let ([n (length io-waiters)])
      (when (> (* 8 n) (bytevector-length poll-buffer))
        (set! poll-buffer
              (make-bytevector
               (let grow ([size (* 2 (bytevector-length poll-buffer))])
                 (if (>= size (* 8 n)) size (grow (* 2 size))))
               0)))
      (let fill ([ts io-waiters] [off 0])
        (when (pair? ts)
          (let ([t (car ts)])
            (bytevector-s32-native-set! poll-buffer off (thread-fd t))
            (bytevector-u16-native-set! poll-buffer (+ off 4)
                                        (if (eq? (thread-blocked-on t) 'read)
                                            pollin
                                            pollout))
            (bytevector-u16-native-set! poll-buffer (+ off 6) 0)
            (fill (cdr ts) (+ off 8)))))
      n))

  ;; Wakes, to the front, the IO waiters with revents set by the last
  ;; poll. The others keep their order.
  (define (wake-ready-io!)
    (let loop ([ts io-waiters] [off 0] [kept '()])
      (if (pair? ts)
          (let ([t (car ts)])
            (if (= 0 (bytevector-u16-native-ref poll-buffer (+ off 6)))
                (loop (cdr ts) (+ off 8) (cons t kept))
                (begin
                  (wake-to-front! t)
                  (loop (cdr ts) (+ off 8) kept))))
          (set-io-waiters! (reverse kept)))))

  ;; Makes the sleeper or IO waiter t runnable, at the front of the
  ;; run queue (GHC's pushOnRunQueue). Interrupts off.
  (define (wake-to-front! t)
    (thread-blocked-on-set! t #f)
    (thread-status-set! t status-running)
    (thread-wake-at-set! t #f)
    (thread-fd-set! t #f)
    (thread-wake-value-set! t 0)
    (push! t))

  ;; Puts t in sleepers, before the first thread with a wake-at not
  ;; smaller than at. Interrupts off.
  (define (insert-sleeper! t at)
    (set! sleepers
          (let loop ([ts sleepers])
            (if (and (pair? ts) (< (thread-wake-at (car ts)) at))
                (cons (car ts) (loop (cdr ts)))
                (cons t ts)))))

  ;; Finds poll for foreign-call, so no lookup runs in a round. Leaves
  ;; the errno cache as it was. Call it outside any window.
  (define (ensure-poll!)
    (unless poll-ready?
      (let ([saved (current-errno)])
        (c-poll poll-buffer 0 0)
        (set-current-errno! saved))
      (set! poll-ready? #t)))

  ;; GHC's syncDelayCancel and syncIOCancel, for throwTo. If t sleeps
  ;; or waits on IO, unlinks it and gives #t: t stays blocked, and the
  ;; caller wakes it. Else #f. Call it with interrupts off. See Note
  ;; [Removing a blocked thread].
  (define (remove-from-waiters! t)
    (case (thread-blocked-on t)
      [(delay)
       (set! sleepers (remq t sleepers))
       (thread-wake-at-set! t #f)
       #t]
      [(read write)
       (set-io-waiters! (remq t io-waiters))
       (thread-fd-set! t #f)
       #t]
      [else #f]))

  ;;; Async exceptions
  ;;; See Note [Delivery].

  ;; For mvar, at load.
  (define (set-mvar-remove-hook! p) (set! mvar-remove-hook p))

  ;; Takes the blocked thread t off what it waits on: GHC's
  ;; removeFromQueues. #t if it was there. Interrupts off. See Note
  ;; [Removing a blocked thread].
  (define (remove-blocked! t)
    (or (remove-from-blackhole-queue! t)
        (remove-from-waiters! t)
        (remove-from-pending-queue! t)
        (mvar-remove-hook t)))

  ;; GHC's doneWithMsgThrowTo (rts/RaiseAsync.c, from removeFromQueues):
  ;; if t is blocked in throwTo, takes its entry out of its target's
  ;; pending and gives #t. Else #f. Interrupts off.
  (define (remove-from-pending-queue! t)
    (let ([entry (thread-blocked-on t)])
      (and (throwto-msg? entry)
           (eq? (throwto-msg-source entry) t)
           (let ([target (throwto-msg-target entry)])
             (thread-pending-set! target (remq entry (thread-pending target)))
             #t))))

  ;; Can a block with status be interrupted? GHC's interruptible()
  ;; (rts/RaiseAsync.h): the MVar ops, read, write, delay, throwTo.
  ;; Not a blackhole. STM (6) is S03's.
  (define (interruptible-status? status)
    (or (= status status-blocked-on-mvar)
        (= status status-blocked-on-mvar-read)
        (= status status-blocked-on-read)
        (= status status-blocked-on-write)
        (= status status-blocked-on-delay)
        (= status status-blocked-on-msg-throw-to)))

  ;; Can an async exception interrupt t in a block with status? Mask
  ;; 0, or mask 2 and an interruptible block; never inside
  ;; atomically#.
  (define (interruptible-now? t status)
    (and (not (thread-trec t))
         (let ([m (thread-mask t)])
           (or (= m 0)
               (and (= m 2) (interruptible-status? status))))))

  ;; Does t take a pending exception at a plain safe point? Something
  ;; pending, mask 0, not inside atomically#.
  (define (deliverable? t)
    (and (pair? (thread-pending t))
         (= (thread-mask t) 0)
         (not (thread-trec t))))

  ;; Raises the first pending exception in the current thread. Count
  ;; exactly 1 (a Chez error else: a wrong count would hang later).
  ;; Never returns, except in a resumer (a thread that forced a
  ;; frozen thunk): there it gives 'resume, with the count at 1. See
  ;; Note [Delivery].
  (define (deliver-pending!)
    (let ([n (disable-interrupts)])
      (enable-interrupts)
      (unless (= n 2)
        (all-interrupts-on!)
        (error 'deliver-pending! "the disable count is not 1" (- n 1))))
    (let* ([t (current-thread)]
           [entry (car (thread-pending t))]
           [frames (thread-handlers t)]
           [f (and (pair? frames) (car frames))]
           [stop (and f (handler-frame-head f))]
           [source (throwto-msg-source entry)])
      (thread-pending-set! t (cdr (thread-pending t)))
      ;; GHC's maybePerformBlockedException wakes the thrower.
      (when (and source (eq? (thread-blocked-on source) entry))
        (wake! source 0))
      (call/cc
       (lambda (k)
         (freeze-update-list! (update-list-head) stop (lambda () (k 'resume))
                              (thread-metacont t))
         (set-update-list-head! stop)
         (cond
           [f
            (thread-mask-set! t (if (= (handler-frame-mask f) 1) 1 2))
            (enable-interrupts)
            ((handler-frame-escape f)
             (make-thrown f (throwto-msg-payload entry) (throwto-msg-message entry)))]
           [(main-thread? t)
            (all-interrupts-on!)
            (error 'deliver-pending! "no handler frame in the main thread"
                   (throwto-msg-message entry))]
           [else
            (enable-interrupts)
            (thread-exit! status-died)])))))

  ;; killThread# on the current thread (GHC's stg_killMyself): raises
  ;; payload now, mask or not. Count 0. Gives 0, in a resumer only
  ;; (killThread# returns as if it had returned). Inside atomically#
  ;; a Chez error.
  (define (throw-to-self! payload message)
    (disable-interrupts)
    (let ([t (current-thread)])
      (when (thread-trec t)
        (all-interrupts-on!)
        (error 'prim:killThread^ "throwTo the current thread inside atomically#: S03"
               (thread-id t)))
      ;; The front: this one is raised now, the others wait.
      (thread-pending-set! t (cons (make-throwto-msg t t payload message #f)
                                   (thread-pending t)))
      (deliver-pending!)
      (enable-interrupts)
      0))

  ;; The runtime's own async exception for the current thread (-K,
  ;; the allocation limit; GHC's throwToSelf). Count 1, from the
  ;; timer's marked spot. Mask 0 outside atomically#: raised now (the
  ;; timer armed first, Note [The timer]). Else queued as any other
  ;; entry (insert-entry!), source #f. Returns with the count at 1:
  ;; queued, or in a resumer.
  (define (raise-async-self! payload message)
    (let ([t (current-thread)])
      (if (and (= (thread-mask t) 0) (not (thread-trec t)))
          (begin
            (thread-pending-set! t (cons (make-throwto-msg #f t payload message #f)
                                         (thread-pending t)))
            (arm-timer!)
            (deliver-pending!)
            (void))
          (begin
            (insert-entry! t (make-throwto-msg #f t payload message #f))
            (void)))))

  ;; Puts entry in t's pending: at the front, but after a raised first
  ;; entry (GHC's blockedThrowTo: LIFO). Interrupts off.
  (define (insert-entry! t entry)
    (let ([pending (thread-pending t)])
      (thread-pending-set!
       t
       (if (and (pair? pending) (throwto-msg-raised? (car pending)))
           (cons (car pending) (cons entry (cdr pending)))
           (cons entry pending)))))

  ;; Puts an async exception for target in its pending list
  ;; (insert-entry!). source is the thrower or #f. Gives the entry.
  ;; Nothing is delivered or woken here: (vhc runtime async)'s
  ;; throwTo does that.
  (define (queue-throwto! target source payload message)
    (let ([entry (make-throwto-msg source target payload message #f)])
      (disable-interrupts)
      (insert-entry! target entry)
      (enable-interrupts)
      entry))

  ;; The effect of GHC's raiseAsync for throwTo (rts/RaiseAsync.c), on
  ;; target, which is not the current thread and can take the
  ;; exception now. Count 1, the caller's window. See Note [Delivery]:
  ;; - no frame, nothing under evaluation, not main: it dies now
  ;;   (raiseAsync's STOP_FRAME case);
  ;; - blocked: off its queue (a Chez error if it is not there), the
  ;;   raised entry first, woken with the async marker (to the back,
  ;;   as GHC's raiseAsync at done:);
  ;; - runnable: only the raised entry first.
  (define (raise-in! target source payload message)
    (let ([blocked? (not (= (thread-status target) status-running))])
      (when blocked?
        (unless (remove-blocked! target)
          (all-interrupts-on!)
          (error 'raise-in! "the thread is not on the queue it blocks on"
                 (thread-id target))))
      (cond
        [(and (null? (thread-handlers target))
              (not (thread-saved-head target))
              (not (main-thread? target)))
         (if blocked?
             (begin
               (thread-blocked-on-set! target #f)
               (thread-wake-at-set! target #f)
               (thread-fd-set! target #f))
             (unless (unqueue! target)
               (all-interrupts-on!)
               (error 'raise-in! "a runnable thread not in the run queue"
                      (thread-id target))))
         (finish-thread! target status-died)]
        [else
         (thread-pending-set! target
                              (cons (make-throwto-msg source target payload message #t)
                                    (thread-pending target)))
         (when blocked? (wake! target async-marker))])))

  ;;; Threads

  ;; A new thread that runs (action s), then exits. It inherits the
  ;; current thread's mask (GHC), or 0 with no current thread. It is
  ;; queued: it runs at a later switch, at the latest after
  ;; quick-switch-ticks (Note [The timer]).
  (define (fork! action)
    (let ([t (new-child action)])
      (disable-interrupts)
      (launch! t)
      (quick-switch!)
      (enable-interrupts)
      t))

  ;; fork! for forkOn#: the thread is locked (GHC's TSO_LOCKED). The
  ;; current slice goes on.
  (define (fork-on! action)
    (let ([t (new-child action)])
      (thread-locked?-set! t #t)
      (disable-interrupts)
      (launch! t)
      (ensure-armed!)
      (enable-interrupts)
      t))

  ;; A thread for fork!, not queued yet: only listThreads# sees it.
  (define (new-child action)
    (let* ([parent (current-thread)]
           [mask (if parent (thread-mask parent) 0)]
           [t (new-thread!)])
      (thread-mask-set! t mask)
      (thread-cont-set! t (lambda (v)
                            (run-in-empty-continuation
                             (lambda () (start-thread! action)))))
      t))

  ;; Counts t as live and queues it. Interrupts off.
  (define (launch! t)
    (set! live-threads (+ live-threads 1))
    (enqueue! t))

  ;; The body of a forked thread, in its empty continuation. action
  ;; may be a thunk. Count 1 at entry. Safe point (iv): a thread
  ;; killed before it ran dies here (Note [Delivery]).
  (define (start-thread! action)
    (when (deliverable? (current-thread)) (deliver-pending!))
    (enable-interrupts)
    (apply1 (whnf action) 0)
    (thread-exit! status-finished))

  ;; Ends the current thread with status, and runs the next one. Never
  ;; returns.
  (define (thread-exit! status)
    (disable-interrupts)
    (let ([t (current-thread)])
      (finish-thread! t status)
      (switch-out! t)
      (run-next!)))

  ;; t is done, with status (finished or died): no cont, one live
  ;; thread less. The throwers blocked on its entries wake with 0, and
  ;; pending is emptied (GHC's awakenBlockedExceptionQueue, called for
  ;; every thread that ends). Interrupts off.
  (define (finish-thread! t status)
    (thread-status-set! t status)
    (thread-cont-set! t #f)
    (set! live-threads (- live-threads 1))
    (for-each (lambda (entry)
                (let ([source (throwto-msg-source entry)])
                  (when (and source (eq? (thread-blocked-on source) entry))
                    (wake! source 0))))
              (thread-pending t))
    (thread-pending-set! t '()))

  ;; Runs body as the main thread and never returns. For hs-main: the
  ;; current thread must be main. Its live state goes into its fields,
  ;; it is queued and run-next! starts it in an empty continuation,
  ;; like a forked thread. So a raise body doesn't catch goes to
  ;; base-exception-handler. body must not return: it ends in exit.
  (define (run-main-thread! body)
    (let ([t (current-thread)])
      (unless (and t (eq? t (main)))
        (error 'run-main-thread! "not the main thread"))
      (disable-interrupts)
      (thread-cont-set! t (lambda (v)
                            (run-in-empty-continuation
                             (lambda () (enable-interrupts) (body)))))
      (switch-out! t)
      (enqueue! t)
      (run-next!)))

  ;;; Primops

  ;; fork# action s: the new thread.
  (define (prim:fork^ action) (fork! action))

  ;; forkOn# cap action s: cap is ignored (one capability).
  (define (prim:forkOn^ cap action) (fork-on! action))

  ;; yield# s: to the back of the run queue. Queued before suspend!
  ;; stores its cont: nothing runs in between, interrupts are off.
  (define (prim:yield^)
    (disable-interrupts)
    (enqueue! (current-thread))
    (suspend! return-0))

  ;; delay# us s: sleeps at least us microseconds (Note [Timers and
  ;; IO]).
  (define (prim:delay^ us)
    (ensure-poll!)
    (let ([at (+ (monotonic-ns) (* us 1000))])
      (disable-interrupts)
      (let ([t (current-thread)])
        (thread-wake-at-set! t at)
        (insert-sleeper! t at))
      (block! 'delay status-blocked-on-delay return-0)))

  ;; waitRead# fd s and waitWrite# fd s: wait until fd is ready.
  (define (prim:waitRead^ fd)
    (wait-fd! 'waitRead fd 'read status-blocked-on-read))
  (define (prim:waitWrite^ fd)
    (wait-fd! 'waitWrite fd 'write status-blocked-on-write))

  ;; Blocks the current thread until fd is ready: reason is 'read or
  ;; 'write. An fd below 0 or above max-fd is a Chez error, before
  ;; blocking: a round could not poll it.
  (define (wait-fd! who fd reason status)
    (unless (<= 0 fd max-fd)
      (assertion-violation who "file descriptor out of range" fd))
    (ensure-poll!)
    (disable-interrupts)
    (let ([t (current-thread)])
      (thread-fd-set! t fd)
      (append-io-waiter! t))
    (block! reason status return-0))

  ;;; The tool rule

  ;; Back to one thread: the main thread is current again (its live
  ;; state from its fields, if it was not running), the queue is
  ;; empty (the threads in it are dropped), main has no pending async
  ;; exception, listThreads# gives main only, the timer is off. If
  ;; main was collected, a new thread takes its place.
  ;; reset-haskell-state! in (vhc runtime control) calls it first.
  ;;
  ;; A main that is not current is taken as switched out: its fields
  ;; hold its head, errno and counter. A caller that made another
  ;; thread current with set-current-thread!, with no switch, gets
  ;; main's counter re-based twice and a stale errno. set-current-thread!
  ;; alone doesn't swap the-blackhole either: this always sets main's.
  (define (reset-scheduler!)
    (disable-interrupts)
    (unless (haskell-thread? (main))
      (set! main-cell (weak-cons (new-thread!) '())))
    (let ([m (main)])
      (unless (eq? (current-thread) m)
        (set-current-thread! m)
        (set-update-list-head! (thread-saved-head m))
        (thread-saved-head-set! m #f)
        (set-current-errno! (thread-errno m))
        (load-alloc-counter! m))
      (switch-blackhole! m)
      (reset-thread-registry! m)
      (set! run-head '())
      (set! run-tail '())
      (set! sleepers '())
      (set-io-waiters! '())
      (set! live-threads 1)
      (set! context-switch? #f)
      (thread-cont-set! m #f)
      (thread-blocked-on-set! m #f)
      (thread-wake-at-set! m #f)
      (thread-fd-set! m #f)
      (thread-wake-value-set! m 0)
      (thread-pending-set! m '())
      (thread-metacont-set! m '())
      (thread-status-set! m status-running)
      (set-timer 0)
      (enable-interrupts)))

  ;;; For the tests

  ;; The number of threads in the run queue.
  (define (run-queue-length) (length run-head))

  ;; Two values: the expiries and the switches they made, so far.
  (define (timer-counts) (values expiries timer-switches))

  ;; The tick rate now, in ticks per ms.
  (define (scheduler-tick-rate) tick-rate)

  ;; The number of threads that have not exited, main included.
  (define (live-thread-count) live-threads)

  ;; Is t the main thread?
  (define (main-thread? t) (eq? t (main)))

  ;; The number of sleepers.
  (define (sleeper-count) (length sleepers))

  ;; The number of IO waiters.
  (define (io-waiter-count) (length io-waiters))

  ;; The rounds of the waiters so far.
  (define (waiter-rounds) rounds)

  ;;; At load

  (set-blackhole-hooks! block-on-blackhole! wake!)
  ;; mvar sets mvar-remove-hook when it loads.
  ;; A thread parameter, not bound in a continuation: the empty
  ;; continuation keeps it.
  (timer-interrupt-handler timer-expired!))
