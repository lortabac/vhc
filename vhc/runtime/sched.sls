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
;;; deliver-pending! and the safe points (Note [Delivery]). Inside a
;;; transaction a delivery aborts it. (vhc runtime async) has
;;; killThread#.
;;;
;;; A thread switched in inside a transaction validates it, and
;;; restarts it if it is invalid (Note [In-flight validation]).
;;;
;;; Nothing to run and no waiter: the deadlock loop, when hs-main set
;;; the hooks; else (tools) a Chez error (Note [Deadlock]).
;;;
;;; A safe foreign call runs between two hooks here (Note [Safe
;;; calls]).
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - top-level variables that are set! (the queue, the sleepers, the
;;;   IO waiters, the poll buffer and its flag, the counts, the
;;;   timer's state);
;;; - work at load: main-cell holds the current thread then, the
;;;   blackhole hooks are set in thunk (Note [Blackholes and waiters]
;;;   in (vhc runtime thunk)), the safe-call hooks in ffi (Note [Safe
;;;   calls]), and timer-interrupt-handler is set to timer-expired!;
;;; - set-cdr! on the queue's pairs: the last one (enqueue!), and a
;;;   middle one and the moved one (promote!, unqueue!); and on the IO
;;;   waiters' last pair (append-io-waiter!);
;;; - the symbols 'delay, 'read and 'write in blocked-on, read with
;;;   case: thread's blocked-on field mixes tags and records (see the
;;;   header of (vhc runtime thread));
;;; - a wake value that is a Haskell value or the async marker, a
;;;   private record (Note [Delivery]);
;;; - call/cc in deliver-pending!'s deliver-to! (Note [Delivery]) and
;;;   restart-transaction! (Note [In-flight validation]): every other
;;;   capture is call/1cc;
;;; - mvar-remove-hook, stm-remove-hook, stm-switch-in-hook and
;;;   stm-abort-hook, set! by mvar and stm at load (both import
;;;   sched); deadlock-step and deadlock-give-up, set! by hs-main
;;;   (Note [Deadlock]); thread-died-hook and reset-hook, set! by
;;;   callback at load (Note [Work items]);
;;; - the run queue holds threads and work items (procedures), told
;;;   apart with procedure? (Note [Work items]);
;;; - cond tests with an effect: the -K and allocation limit arms of
;;;   check-only! and slice-expired! raise, or reset the counter
;;;   (Note [The stack limit], Note [The allocation limit]);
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
          has-handler-frame? set-mvar-remove-hook! set-stm-remove-hook!
          ;; Transactions
          set-stm-switch-in-hook! set-stm-abort-hook! restart-transaction!
          ;; Safe calls
          safe-call-enter! safe-call-leave!
          ;; Threads
          fork! fork-on! spawn-thread! thread-exit! finish-thread! run-main-thread!
          main-thread?
          ;; Callbacks
          set-thread-died-hook! set-reset-hook!
          ;; Deadlock
          set-deadlock-hooks!
          ;; The tool rule
          reset-scheduler!
          ;; The timer
          timer-expired! set-scheduler-quantum! scheduler-quantum
          bring-check-forward!
          ;; The stack limit
          set-stack-limit-words! stack-limit-words
          ;; The allocation limit
          set-alloc-limit-flags! alloc-limit-flags check-alloc-limit!
          ;; For the tests
          check-expiry-count slice-state thread-stack-words last-walk-hops
          run-queue-length live-thread-count timer-counts restart-count
          scheduler-tick-rate next-tick-rate
          sleeper-count io-waiter-count waiter-rounds deadlock-hooks)
  (import (chezscheme)
          (vhc runtime thread)
          (vhc runtime thunk)
          (vhc runtime apply)
          (only (vhc runtime ffi) foreign-call current-errno set-current-errno!
                set-safe-call-hooks! reset-c-finalizer-count!)
          (only (vhc runtime platform) pollin pollout const-eintr)
          (only (vhc runtime rtsflags) default-quantum-ns)
          (only (vhc runtime stats) time->ns monotonic-ns)
          (only (vhc runtime exception) stack-overflow-name
                allocation-limit-exceeded-name atomically-frame-tag stm-rerun-mark
                stm-frame?)
          (only (vhc runtime prims) run-in-empty-continuation stack-walk prims-variant))

  #| Note [The switch]

  A thread that is not running keeps in its cont field what resumes
  it: the call/1cc continuation taken by switch-away!, or, for a
  thread that never ran, its start procedure. Both take the wake
  value.

  switch-away! is the one capture point, through suspend! and
  suspend-runnable! (which also runs the switch-in hook). It stores
  k, switch-out!s the thread and runs run-next!. yield# queues the thread first, block!
  does not. run-next! pops the next thread and switch-in!s it: the
  live state comes back from its fields, cont is cleared (a second
  resume is then a named error, and the stack can go), and cont is
  called with the wake value. A work item popped there is called
  instead (Note [Work items]). A blocked thread is resumed by wake!:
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
  call/1cc): its switch-away! one and its frame escapes still work, they
  just cost a copy (D278 (4), Note [Delivery]).

  A thread woken by its op keeps the value: wake! with a value that is
  not the async marker means the op is done. throwTo never writes the
  marker over such a value: it writes it only on a thread still
  blocked, after the hook took it off its queue (Note [Delivery]).

  The timer handler is a capture point too, through
  suspend-runnable!: it queues the thread first, as yield# (Note [The
  timer]).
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
  escapes to the handler at count 1, as the raise funnel: the
  landing takes the window over. It turns interrupts on before it
  exits the thread. It returns only in a resumer (a thread that
  forced a frozen thunk), with the count at 1 again: the caller then
  enables, as if deliver-pending! had not run.

  A round of the waiters and the idle loop (Note [Timers and IO]) run
  with the count at 1 and no current thread. Each idle round opens
  one window before its poll (wait-for-waiters!, D298), and a poll
  that failed with EINTR opens one too, in any round (poll-waiters!):
  enable-interrupts then disable-interrupts, so Chez runs the
  handlers it deferred (signals, a collect request). In practice only
  the idle wait gets EINTR: a poll with timeout 0 does not on Linux.

  A safe foreign call is one window, from before the C call to after
  its delivery (Note [Safe calls]). It is opened at count 0 only,
  and it delivers at count 1, as suspend!'s return.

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
  handler, timer-expired!, runs when the n ticks are used. With a
  stack limit the slice is armed in parts, and the expiries between
  them only run the checks (Note [The stack limit]). A tick is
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
  - A part's end with slice ticks left (a stack limit is set, or
    bring-check-forward! ran): check-only!, the checks only (-K, the
    allocation limit), then the next part.
  - The marked spot. A pending async exception at mask 0 (inside a
    transaction too: it aborts): with a switch due (as below), the
    slice ends and suspend!'s return delivers it. Else arm the timer,
    deliver (Note [Delivery]), and in a resumer enable and return.
    The arm comes first: the delivery escapes, and the timer is off
    in the handler, so the thread would never be preempted again
    (spike S10, case 10b). So a delivery never gets a fresh slice
    past a switch.
  - Then the -K check (Note [The stack limit]): over the limit, a
    StackOverflow to the thread itself. With another thread to run,
    queued, and the slice ends as below. Else raised now at mask 0
    (and in a resumer, enable and return), or queued (masked).
  - Then the allocation limit (Note [The allocation limit]), the
    same way.
  - Another thread runnable, or a sleeper or IO waiter: queue the
    current one and suspend! it (count exactly 1), as yield#. So
    run-next! runs a round of the waiters (Note [Timers and IO]). The
    next thread's switch-in! arms.
  - Else: arm again and return, no capture.
  - A switch inside a transaction is fine (the log, D286). When the
    thread runs again, suspend-runnable!'s return calls the switch-in
    hook before the slice starts. It validates the transaction (Note
    [In-flight validation]). A check-only expiry makes no switch, so
    no hook.
  Signals need no check here: the Chez signal handler starts the
  handler thread itself, at the back of the queue (D296, Note
  [Signals] in (vhc runtime rts)). It runs at the next switch.

  -C0 (quantum 0): slices of quick-switch-ticks while another thread
  is runnable or a thread sleeps or waits on IO, else the default 20
  ms (GHC's rule, Schedule.c). Only fork# trims a running slice: a
  wake! does not.

  fork# is GHC's context_switch: the parent goes on for at most
  quick-switch-ticks (GHC: the rest of its nursery block), then the
  expiry puts it at the back of the queue. That slice gives no rate
  sample (context-switch?), and it has no parts left, or one if
  bring-check-forward! runs in it (Note [The allocation limit]).
  forkOn# keeps the slice (GHC's stg_forkOnzh sets no
  context_switch), but arms the timer if it was off. A child never
  runs at once: main/fork-noyield (checked with GHC) prints main
  first.

  reset-scheduler!, the exit (rts) and the idle loop turn the timer
  off. The handler does nothing in the idle loop anyway (no current
  thread).
  |#

  #| Note [The stack limit]

  -K (GHC's maxStkSize, rts/Threads.c threadStackOverflow): a thread
  whose stack has reached stack-limit words gets StackOverflow, thrown
  to itself (GHC's throwToSelf). 0 is no limit: tools and tests start
  there; hs-main sets -K or GHC's default (80% of the physical
  memory, Note [Program start] in (vhc runtime entry)).

  The check runs at the timer's expiries, not at each stack growth as
  GHC. It runs at a slice's end (the marked spot), and inside a long
  slice too: with a limit, arm-chunk! arms the slice in parts of
  max(1000, limit) ticks (a tick pushes a word or two). At a part's
  end with ticks left, check-only! delivers an entry queued earlier
  (as the marked spot does: a StackOverflow queued under a mask comes
  at the next part after the mask ends), or runs the
  checks (-K, and the allocation limit), then arms the next part:
  no rate sample, no switch. A raise there arms the rest of the
  slice, not a fresh one (raise-async-self!'s arm!). At the slice's
  end, a thread over the limit with another thread to run gets the
  entry queued and switches (suspend!'s return delivers it when it
  runs again); with none, it is raised with a fresh slice. The
  delivery arm before it does the same with an entry already
  pending. So a thread that overflows again and again still gives up
  the CPU at each slice's end: one switch decision per slice (D270
  as amended by D282). With no limit, or a limit above the slice's ticks (the
  default limit, with more than about 130 MB of physical memory),
  there are no parts. The walk (thread-stack-words: stack-walk with
  the thread's marks, Note [Stack words] in (vhc runtime prims))
  goes from $current-stack-link, with no capture, and stops at a
  mark or the limit. So:
  - a thread can go past the limit by one part of pushes before the
    check sees it (about the limit again; D282 has the numbers);
  - the walk misses the used part of the current segment (at most one
    segment, about 64 KB), so a limit below that acts as one segment;
  - each expiry still over the limit raises, so after a large
    overshoot handlers on the way back up can get another one (GHC
    raises only when the stack must grow);
  - a thread runs in an empty continuation, so the walk sees only its
    own frames. The main thread of a tool sees the tool's too;
  - Chez's one-shot headroom (about 384 words per catch#,
    atomically# or switch) is not counted, so a recursion with a
    catch# at each level holds far more than the limit (§11).

  The marks: stack-marks maps a thread (an ephemeron key) to up to
  three weak pairs (link . words), the top links of its last whole
  walk: a stale mark holds nothing alive. Not a thread field: the
  record is final (S04, S05). A walk stopped at the limit sets no
  mark.

  The value is base's stackOverflow by name, else the placeholder
  StackOverflow; the message "stack overflow". At mask 0 it is raised
  now, inside a transaction too (which it aborts, D290): the thunks
  under evaluation are frozen and the handler lands, at a shallower
  depth. Masked it is queued, and the thread goes on: its stack keeps
  growing (Chez grows it) and the exception comes at a safe point,
  restore-mask! to 0 for one. GHC 9.14.1 hangs there instead (its
  throwToSelf blocks the thread on its own message): §11.

  One queued StackOverflow at a time: while one is in pending (source
  #f, the message stack-overflow-message, eq?), the check is skipped.
  Else each masked slice would add one more, and each later safe
  point would raise another.

  A resumer (Note [Resuming] in (vhc runtime thunk)) can get the
  delivery back: deliver-pending! returns 'resume, raise-async-self!
  #t, and the handler enables and returns, as for any delivery
  at the marked spot. The resumer goes on with the frozen
  computation; if its stack is still over the limit it gets its own
  StackOverflow at its next expiry (GHC: the AP_STACK is pushed on the
  resumer, and it overflows). Its walk does not see its frames from
  before the force (they are in the force's continuation, not in the
  chain), so it counts low.

  rts:reportStackOverflow (base's handlers call it for an uncaught
  one) prints the reporting thread's stack at report time, after the
  unwind, as GHC does (tot_stack_size then).
  |#

  #| Note [The allocation limit]

  GHC's per-thread allocation limit (rts/Schedule.c,
  schedulePostRunThread). The counter and the flag are thread's
  (alloc-counter, alloc-limit?): setThreadAllocationCounter# and
  rts_enableThreadAllocationLimit set them. The counter counts Chez's
  bytes (bytes-allocated plus bytes-deallocated), exact to the byte.

  The check: a thread with its flag on and its counter below 0. With
  alloc-limit-kill? (GHC's allocLimitKill, on by default) it gets
  AllocationLimitExceeded, thrown to itself (GHC's throwToSelf), and
  the counter goes back to the grace, 100 KiB (GHC's allocLimitGrace,
  fixed: no -xq). The flag stays on, so the thread gets another one
  each 100 KiB until it turns the limit off or sets the counter.
  With kill off the flag is cleared and nothing is thrown.
  alloc-limit-hook? (GHC's allocLimitRunHook) is kept but not read:
  GHC then runs base's handler in a new thread, we don't (§11).
  setAllocLimitKill sets both; base never calls it.

  The counter is reset before the raise: the raise does not return in
  t, and in a resumer the current thread is another one, so a write
  after it would hit the wrong thread.

  Where it runs:
  - the timer's marked spot, after -K, the same way (Note [The
    timer]): with another thread to run, queued and the slice ends;
    else raised now with a fresh slice, or queued (masked);
  - check-only! (with a stack limit in the internal variant: Note
    [The stack limit]; or right after a collection, below): raised
    with the rest of the slice, or queued;
  - control's restore-mask! to 0 (check-alloc-limit!), inside a
    transaction too: queued, and restore-mask! delivers it. So
    allocLimit3's mask_ gets it at its end, whether an expiry landed
    inside the mask or not (GHC: queued inside, raised at the
    unmask).
  After a collection (D294), gc's collect-request handler calls
  bring-check-forward!. For a thread over its limit, it sets the
  timer to 1 and moves the rest of the timer to slice-left. So the
  next tick is a check-only! expiry, and the slice keeps its ticks:
  no rate sample, no switch. The handler itself can't raise, so it
  only moves the timer. A fork# slice keeps its context-switch?, so
  its end still takes no sample. The perform*GC entries don't call
  it: they run in the thread's own window.

  GHC checks at each return to the scheduler: each 4 KiB block, each
  yield, block or switch. So a thread here can go past its limit by
  about collect-trip-bytes (8 MiB; D294 has the numbers), and a
  thread that blocks before each expiry is checked only at its
  unmasks. A blocked thread over its limit stays blocked (GHC's
  throwToSelf takes it off its queue).

  Masked: queued, delivered at a safe point. Inside a transaction at
  mask 0 it is raised as outside and aborts the transaction. One
  queued AllocationLimitExceeded at a time (self-throw-queued?), but
  the counter is still reset at each hit. GHC queues one each block
  past the grace.

  A resumer gets the delivery back as for -K: raise-async-self!
  gives #t, the arm enables and returns.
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

  The window before poll: each round of the idle loop first opens one
  window (enable-interrupts then disable-interrupts), so Chez runs the
  signal handlers it deferred while interrupts were off (the
  primop's window, the switch, the round). They see (current-thread)
  #f and queue the handler threads (D296). If one queued a thread,
  the round doesn't poll. Without it, a signal sent just before a
  block (UserInterrupt: an unsafe raise(SIGINT), then threadDelay)
  waited for the whole delay: no EINTR, since it came before poll
  (D298, found by trunk-check). The deadlock wait does the same
  (Note [Deadlock]). The race from that window to poll stays: a
  signal Chez queues there makes no EINTR and runs only at the
  timeout or at the next EINTR (GHC's select has the same race).

  EINTR: one window (Note [Windows in sched]), so the deferred Chez
  signal handlers run, as above. Then the sleepers are checked
  again. Any other poll error turns interrupts on
  and is a Chez error.

  errno: the round's poll is a foreign-call, so it writes the errno
  cache. A round runs only with no current thread: switch-out! saved
  the cache in the thread, and switch-in! puts it back. So the cache
  is scratch there. foreign-call finds poll lazily (a lookup and an
  eval): ensure-poll! does that once, at the top of each primop and
  before its window. Rounds run only when there are waiters, so
  after that.

  D103: sleepers and io-waiters hold their threads strongly, as GHC's
  sleeping_queue and blocked_queue (roots). Such a thread is never
  BlockedIndefinitely. The deadlock loop (a collection, then maybe a
  wait for a signal, Note [Deadlock]) only runs when the run queue,
  the sleepers and the IO waiters are all empty. Threads blocked on
  an unreachable MVar are still found at every major collection,
  sleepers or not (GHC's resurrectThreads). Idling starts no
  collection (GHC's non-threaded RTS neither), but a collect request
  Chez deferred runs in the idle window before poll (D298).

  remove-from-waiters! is S02's hook (throwTo, killThread of a thread
  in threadDelay): GHC's syncDelayCancel and syncIOCancel. See Note
  [Removing a blocked thread].
  |#

  #| Note [Deadlock]

  D297. A port of GHC 9.14.1's scheduleDetectDeadlock (rts/Schedule.c)
  and awaitUserSignals (rts/posix/Signals.c).

  run-next! with nothing queued and no waiter runs deadlock-loop!, if
  hs-main set the hooks (set-deadlock-hooks!). It runs in an empty
  continuation, so the frames of the thread that blocked last are not
  held. The timer is off, the count is 1 and no thread is current.
  The loop:
  0. One window first. The Chez handlers of signals deferred before
     the loop run there and queue their threads (D296). If one is
     queued, it runs, with no step. GHC's schedule() also starts the
     pending handlers before scheduleDetectDeadlock.
  1. The step: gc's deadlock-step!. A full collection step (Note [The
     collection step] in (vhc runtime gc)). It may queue the finalizer
     thread and the threads nothing reaches (they get their
     BlockedIndefinitely). It says whether to wait: the
     --install-signal-handlers flag is on and some signal has a
     Haskell handler (GHC's anyUserHandlers).
  2. A thread is queued: it runs.
  3. Else, to wait: one window, then poll with no fd and no timeout,
     while nothing is queued. A signal that came during the step was
     deferred by Chez. Its handler runs in the window and queues its
     thread (D296). Each EINTR opens one window too (poll-waiters!).
  4. Else the give-up: rts's no-threads-exit!. It queues a thread
     that flushes, writes "no threads to run" and exits 1. If it is
     called again (that flush blocked), it writes the message and
     exits 1 with no flush.

  We loop on the wait, not on the step: an EINTR that queues no
  thread polls again, with no new collection. GHC goes back to the
  scheduler, which runs the detection again. An EINTR with no thread
  does happen: SIGPIPE's handler does nothing, and a signal whose
  action was set back to the default before its handler ran starts
  nothing. But such a wake can't make a
  thread unreachable, nor make a finalizer due: no Haskell code ran.
  So the step would find nothing new, and waiting again is right.

  The race: a signal that Chez queues after the last window and
  before poll makes no EINTR. It is seen at the next signal only.
  GHC's pause has the same race. The window before poll only takes
  the signals deferred during the step.

  Tools (vhc-run's NAMEs, the tests) don't set the hooks. There a
  deadlock stays no-runnable!'s Chez error, raised in the stack of
  the thread that blocked last, where the tool's guard is. The loop
  runs in an empty continuation, so there a Chez error (the
  give-up's, or a raise in the step) would go to
  base-exception-handler and miss the tool's guard.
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
  - the trec (status 6, BlockedOnSTM): remove-from-tvar-queues!, in
    stm. It takes the thread off the watch queue of each TVar the
    trec read.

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

  remove-blocked! does the dispatch: the five hooks, in turn (mvar's
  through mvar-remove-hook, stm's through stm-remove-hook).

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
  frame (0). Here and below, "a frame" means one that is not an STM
  frame or a mask frame (has-handler-frame?): those don't catch an
  async exception. A thread has at most one raised entry. Every runnable
  thread that is not current goes on at safe point (i) or (iv), so it
  takes the raised entry before any Haskell code.

  A target with no frame and nothing under evaluation (no saved head)
  dies at once, in the thrower's window (GHC's STOP_FRAME case): off
  the run queue or its block queue, status died, its trec and STM
  frames dropped (raiseAsync aborts at the ATOMICALLY_FRAME first).
  Not main.

  thread-exit! wakes, with 0, every thrower still blocked on one of
  the thread's entries, and empties pending (GHC's
  awakenBlockedExceptionQueue, also for a thread that died).

  deliver-pending! (count exactly 1) takes the first entry and:
  - wakes its source with 0, if the source is blocked on this entry
    (a blocked thrower, GHC's tryWakeupThread);
  - finds the target f: the innermost frame that is not an STM frame
    or a mask frame. The mask frames on the way are passed and kept:
    the ones pushed inside a thunk that is frozen now go in the
    records' frames, and a resume puts copies back (Note [Resuming]
    in (vhc runtime thunk), D302). The STM frames on the way are
    passed (GHC's raiseAsync at
    ATOMICALLY_FRAME, CATCH_STM_FRAME and CATCH_RETRY_FRAME): past
    the atomically# frame, the transaction is aborted, the trec just
    dropped; else the levels of the n catchSTM# and catchRetry#
    frames passed are aborted, their reads merged into the parent
    (stmAbortTransaction). stm does that through stm-abort-hook. So a
    catch# inside a transaction (through unsafeIOToSTM) is a target:
    the exception lands there and the transaction goes on, as GHC
    stops at a CATCH_FRAME;
  - takes the continuation K with call/cc, and freezes the update
    list down to f's head with one record (thunk's
    freeze-update-list!, Note [Freezing] in (vhc runtime thunk)). Its
    resume calls K with 'resume. Past an atomically# frame af, two
    records (freeze-transaction!): run 1, from the head down to af's
    head, resume K: the pure thunks forced inside the transaction;
    run 2, from af's head down to f's head: the thunk whose code
    called atomically# (unsafePerformIO (atomically ...)) and those
    under it. Run 2's resume calls af's escape with stm-rerun-mark:
    in the resumer the landing runs atomically# again, and its value
    goes on into that thunk's code. This is GHC's stg_atomically
    closure (#5866), which raiseAsync puts in place of the frames up
    to the ATOMICALLY_FRAME. The escape was a call/1cc continuation:
    the call/cc here promotes it, so it can be called after the
    thread has moved past it, from another thread's stack. Run 2's
    record is resumed at most once, so the escape is called at most
    once more. With af's head = f's head there is no run 2: the
    transaction is just gone, as GHC drops it with the stack;
  - cuts the head to the frame's head, writes the frame's mask (1
    stays 1, else 2, GHC's Note [Apply the handler directly in
    raiseAsync]) and escapes to the frame with a thrown record, at
    count 1 as the raise funnel. The landing is catch#'s; it takes
    the window over. With no frame the thread exits with status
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
    again). Any other value with mask 0: deliver,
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

  Inside a transaction every safe point delivers as outside (D290):
  the delivery aborts the transaction. Frames left inside the frozen
  runs: the STM frames passed (never re-entered: their levels were
  aborted) and the mask frames passed (kept in the record's segment,
  back as copies at a resume, D302). No catch#: a catch# above af
  would be f. The restart is another story: it keeps catch# frames
  pushed inside the forced thunks (D303). The frames f's landing
  drops are popped by its own pop to the frame's outer (D300). The
  atomically# landing is the one frame code that runs again, in a
  resumer of run 2: it tests stm-rerun-mark first and reads none of
  its closed-over state (Note [STM frames] in (vhc runtime stm)). So
  the question in Note [In-flight validation] (a frame pushed
  inside a forced thunk) does not come up here: a catch# inside
  such a thunk is f itself and is not frozen. A frame inside a
  thunk under evaluation that calls STM primops (catchSTM# from
  unsafePerformIO code) stays unsupported: the level count could be
  wrong (stm-abort-hook raises a Chez error when it runs out of
  levels).

  The self-throws:
  - throw-to-self! (killThread# on the current thread,
    stg_killMyself): the entry goes at the front, and is delivered at
    once, mask or not (GHC #3279).
  - raise-async-self! (the runtime's own: -K, the allocation limit,
    GHC's throwToSelf): at mask 0 the same, else the entry goes in
    as any other (LIFO), with source #f, and waits for a safe point
    (Note [Throw to self when masked] in GHC's RaiseAsync.c). It
    gives #t when it raised (it returns then only in a resumer, when
    deliver-pending! returns), and #f when the entry waits. The
    caller (the marked spot) puts at most one such entry per kind in
    pending (self-throw-queued?).

  Memory: a frozen record holds K, so the whole Chez stack below the
  handler stays alive while a frozen thunk does (GHC keeps AP_STACKs
  of the same size).
  |#

  #| Note [Safe calls]

  A port of GHC 9.14.1's suspendThread and resumeThread
  (rts/Schedule.c), with one capability. ffi's wrapper of a safe or
  interruptible C call calls the two hooks (Note [Foreign calls] in
  (vhc runtime ffi)); sched sets them at load (ffi can't import
  sched):

  - safe-call-enter! status: opens the window (the count must go
    from 0 to 1, else a Chez error), and marks the current thread:
    status 10 (11 for interruptible), blocked-on 'foreign. A safe
    call with no current thread is a Chez error too.
  - safe-call-leave!: status 0, blocked-on #f. Then, if the thread
    is deliverable (something pending, mask 0), deliver-pending! at
    count 1: it escapes to the handler, or returns in a resumer.
    Then it shuts the window. This is resumeThread's
    maybePerformBlockedException, which delivers only when
    TSO_BLOCKEX is clear.

  The errno write, the C call and the errno store are inside the
  window. So the thread is never runnable at 10 or 11: no timer
  switch, no event check, nothing in between. GHC has no such gap
  either: suspendThread, the call and resumeThread follow each other
  in the code StgToCmm makes. So "10 or 11" means "in C, not queued,
  held by the C side", and only these see such a thread:
  - throwTo blocks the thrower, whatever the mask ((vhc runtime
    async), RaiseAsync.c's BlockedOnCCall). The leave hook delivers
    and wakes it. Without THREADED_RTS GHC treats
    BlockedOnCCall_Interruptible the same;
  - raise-in! and remove-blocked! never get one: throwTo blocks
    instead;
  - gc's resurrect! does nothing for one. Mostly it is the current
    thread. While a callback runs, the caller (safe, or unsafe and
    marked 10 by the callback) is switched out, but its incall
    record holds it strongly, and resurrect!'s else arm leaves it
    alone (Note [Incall levels] in (vhc runtime callback));
  - threadStatus# gives 10 or 11 (BlockedOnForeignCall in base).

  Not needed with one capability: the capability release, the lazy
  blackholing of threadPaused and the errno save in the TSO (nothing
  runs between the hooks).

  A callable that C calls back from a safe call runs inside the
  window: a __disable_interrupts one starts at count 2, at count 1
  from an unsafe call (D306; rt-ffi.ss checks both). A callback puts
  the caller back as the current thread before C returns, so the
  leave hook reads the right thread (Note [Incall levels] in (vhc
  runtime callback)).
  |#

  #| Note [Work items]

  The run queue holds threads and work items. A work item is a
  procedure of no args: (vhc runtime callback) queues one to return a
  parked callback result (Note [Incall levels] there). The four
  places that run what dequeue! gives (run-next!, idle-loop! and two
  in deadlock-loop!) go through run-queued!: a thread is switched in,
  a work item is called. A work item runs with interrupts off (count
  1) and no current thread, as switch-in! would. It never returns:
  it ends in switch-in! or run-next!.

  Everything else that reads the queue compares with eq? against a
  thread (unqueue!, promote!), so it never matches a work item.
  run-queue-length counts them. reset-scheduler! drops them with the
  rest.

  Two hooks for callback, which sched can't import (callback imports
  sched): thread-died-hook, called by finish-thread! when a thread
  dies, and reset-hook, called at the end of reset-scheduler!'s
  window. Both are no-ops until callback loads.
  |#

  #| Note [In-flight validation]

  A port of GHC 9.14.1's schedulePostRunThread (rts/Schedule.c), Note
  [STM Validation] (B) (rts/STM.c) and raiseAsync's
  stop_at_atomically path (rts/RaiseAsync.c).

  The timer switches inside a transaction (D288). Another thread may
  then commit to a TVar the transaction read. The transaction goes on
  with values that never were consistent: a zombie. It can loop
  forever (Note [STM Validation]'s [a,b] with a /= b), so it must be
  stopped before its commit.

  - When. In suspend!'s return window after yield# and a slice's end
    (suspend-runnable!), count 1, before the enable that starts the
    slice. The Chez timer is stopped while interrupts are off, so the
    check uses no tick of the slice (D313). Not after a block (GHC
    validates only when why_blocked is NotBlocked), and not after a
    check-only expiry (no switch).
    GHC validates at every return to its scheduler; VHC at these two
    points only, so a zombie runs up to one more slice. A zombie
    after a block is stopped at its next yield#, slice end or commit
    (§11).
  - What. stm's validate-in-flight!: in sched's window, with a trec
    set, check the whole nest (valid-nest?,
    stmValidateNestOfTransactions).
    Invalid: restart-transaction!. Nothing is kept across a switch.
  - The restart (restart-transaction!, count 1). Find the atomically
    frame af. With call/cc take K, and freeze the update list from
    the head down to af's head with one record whose resume calls K
    with 'resume: the pure thunks forced inside the transaction.
    Then cut the head to af's head, clear the trec, pop the handlers
    to af's outer and write af's mask (a plain write: GHC replays the
    mask frames it strips; a mask_ through unsafeIOToSTM must not
    leak). Enable, and call af's escape with stm-rerun-mark. The
    frames the body pushed between it and af (catch# ones too, head =
    af's head) are dropped without running, as GHC drops the frames
    right above the ATOMICALLY_FRAME; the ones inside forced thunks
    are kept (below).
  - A frame pushed inside a thunk the transaction forced (a catch#
    or a mask frame; head not af's) is kept: it goes in the frozen
    record's segment, and the resume puts a copy on the resumer's
    list (Note [Resuming] in (vhc runtime thunk)). Its landing pops
    the top frame, the copy, so it never writes the old list back.
    GHC keeps such frames in the AP_STACK (D303).
  - The landing tests stm-rerun-mark first and only runs
    prim:atomically^ again, reading nothing it closed over (Note [STM
    frames] in (vhc runtime stm)).
  - A resumer of the frozen thunks continues K: restart-transaction!
    gives 'resume, switch-away! enables, and the old thunk's code
    runs on to its update. The stm code below is never re-run.
  - The hook reads (current-thread). In a resumer of a thunk frozen
    at a delivery in yield# (K holds deliver-pending!'s return in
    switch-away!, before the hook), the hook runs in the resumer and
    checks the resumer's own transaction. That is right: it is the
    resumer's.
  - Fairness (D282): the switch has happened already and switch-in!
    armed the slice, but it starts only at the enable. The restart
    arms nothing, and the re-run has the whole slice.

  GHC condemns the trec and returns a dummy result into the
  ATOMICALLY_FRAME, whose commit fails and re-runs. VHC escapes to
  the frame with the marker instead; the result is the same.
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

  ;; stm's remove-from-tvar-queues!, set by stm at load, as
  ;; mvar-remove-hook.
  (define stm-remove-hook (lambda (t) #f))

  ;; stm's validate-in-flight!, set by stm at load. Called with no
  ;; argument at count 1, and returns at count 1 (Note [In-flight
  ;; validation]).
  (define stm-switch-in-hook (lambda () (void)))

  ;; stm's abort-transaction!, set by stm at load. Called by
  ;; deliver-pending! as (hook t whole? n), interrupts off (Note
  ;; [Delivery]). Until then nothing is a transaction.
  (define stm-abort-hook (lambda (t whole? n) (void)))

  ;; The transactions restart-transaction! restarted so far. Never
  ;; reset: the tests compare two reads.
  (define restarts 0)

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
  ;; clocks when it was armed, in ns. slice-left: its ticks not armed
  ;; yet, for the check-only expiries (Note [The stack limit]).
  (define slice-ticks 0)
  (define slice-left 0)
  (define slice-start-ns 0)
  (define slice-gc-ns 0)

  ;; Expiries with a current thread, and the switches they made.
  ;; check-expiries: the check-only ones, not in expiries.
  (define expiries 0)
  (define timer-switches 0)
  (define check-expiries 0)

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
        (arm-chunk! n))))

  ;; Sets the timer for the next part of the slice, left ticks: all of
  ;; it, or with a stack limit at most max(1000, limit) ticks (a tick
  ;; pushes about a word or two), so the -K check also runs inside a
  ;; long slice (Note [The stack limit]). Interrupts off.
  (define (arm-chunk! left)
    (let ([chunk (if (and (> stack-limit 0) (eq? prims-variant 'internal))
                     (min left (max quick-switch-ticks stack-limit))
                     left)])
      (set! slice-left (- left chunk))
      (set-timer chunk)))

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
      (if (and t (> slice-left 0))
          (check-only! t)
          (slice-expired! t))))

  ;; A check-only expiry: slice ticks are left (arm-chunk!, or
  ;; bring-check-forward!'s credit). Only the
  ;; checks run, and a delivery; no rate sample, no switch. The slice
  ;; goes on: the next part is armed, also before a raise. Count 1 at
  ;; entry.
  (define (check-only! t)
    (set! check-expiries (+ check-expiries 1))
    (cond
      ;; An entry queued earlier (a StackOverflow queued under a
      ;; mask, now ended): as at the marked spot.
      [(deliverable? t)
       (arm-chunk! slice-left)
       (deliver-pending!)
       (enable-interrupts)]
      ;; -K. Raised: no return, except in a resumer. Queued: the slice
      ;; goes on.
      [(and (stack-over-limit? t)
            (raise-async-self! (stack-overflow-value) stack-overflow-message
                               (lambda () (arm-chunk! slice-left))))
       (enable-interrupts)]
      ;; The allocation limit, the same way.
      [(and (alloc-limit-throw! t)
            (raise-async-self! (alloc-limit-value) alloc-limit-message
                               (lambda () (arm-chunk! slice-left))))
       (enable-interrupts)]
      [else
       (arm-chunk! slice-left)
       (enable-interrupts)]))

  ;; The expiry at a slice's end. Count 1 at entry.
  (define (slice-expired! t)
    (when t
      (let ([now (monotonic-ns)]
            [gc (collector-ns)])
        (set! expiries (+ expiries 1))
        (unless context-switch?
          (set! tick-rate
                (next-tick-rate tick-rate slice-ticks
                                (- (- now slice-start-ns) (- gc slice-gc-ns)))))))
    ;; The marked spot (Note [The timer]).
    (cond
      [(not t) (enable-interrupts)]
      ;; A switch due: suspend!'s return delivers. Else arm, deliver.
      [(deliverable? t)
       (cond
         [(switch-due? t) (end-slice! t)]
         [else
          (arm-timer!)
          (deliver-pending!)
          (enable-interrupts)])]
      ;; -K (Note [The stack limit]).
      [(stack-over-limit? t)
       (raise-at-slice-end! t (stack-overflow-value) stack-overflow-message)]
      ;; The allocation limit (Note [The allocation limit]).
      [(alloc-limit-throw! t)
       (raise-at-slice-end! t (alloc-limit-value) alloc-limit-message)]
      [else (end-slice! t)]))

  ;; A runtime self-throw at the end of t's slice (-K, the allocation
  ;; limit). With another thread to run: queued, and the switch goes
  ;; on (suspend!'s return delivers it). Else raised now with a fresh
  ;; slice: no return, except in a resumer; or queued (masked) and
  ;; the slice ends. Count 1 at entry.
  (define (raise-at-slice-end! t payload message)
    (cond
      [(switch-due? t)
       (insert-entry! t (make-throwto-msg #f t payload message #f))
       (end-slice! t)]
      [(raise-async-self! payload message) (enable-interrupts)]
      [else (end-slice! t)]))

  ;; Does t's slice end switch to another thread? Only with a thread
  ;; runnable or a waiter. Inside a transaction too (D288).
  (define (switch-due? t)
    (not (and (null? run-head) (not (waiters?)))))

  ;; The end of t's slice, from timer-expired!'s window: switch to the
  ;; next thread, or arm again (Note [The timer]). The switch runs the
  ;; switch-in hook before the slice starts (suspend-runnable!, Note
  ;; [In-flight validation]).
  (define (end-slice! t)
    (cond
      [(not (switch-due? t))
       (arm-timer!)
       (enable-interrupts)]
      [else
       (set! timer-switches (+ timer-switches 1))
       (enqueue! t)
       (suspend-runnable!)]))

  ;; fork#: the parent keeps at most quick-switch-ticks of its slice.
  ;; Interrupts off.
  (define (quick-switch!)
    (let ([left (set-timer quick-switch-ticks)])
      (when (< 0 left quick-switch-ticks) (set-timer left)))
    (set! slice-left 0)
    (set! context-switch? #t))

  ;; After a collection: a current thread over its allocation limit
  ;; gets a check-only expiry at the next tick. A timer at 1 or off
  ;; is left as it was. Interrupts off. See Note [The allocation
  ;; limit].
  (define (bring-check-forward!)
    (let ([t (current-thread)])
      (when (and t
                 (thread-alloc-limit? t)
                 (< (rts:stg_getThreadAllocationCounterzh) 0))
        (let ([left (set-timer 1)])
          (if (> left 1)
              (set! slice-left (+ slice-left (- left 1)))
              (set-timer left))))))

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

  ;;; The stack limit
  ;; See Note [The stack limit].

  ;; -K in words. 0: no limit.
  (define stack-limit 0)

  ;; Sets the stack limit: words, a fixnum >= 0 (0: none; the walk
  ;; sums with fx ops). The next expiry uses it.
  (define (set-stack-limit-words! n)
    (unless (and (fixnum? n) (>= n 0))
      (error 'set-stack-limit-words! "not a fixnum >= 0" n))
    (set! stack-limit n))

  ;; The stack limit in words.
  (define (stack-limit-words) stack-limit)

  ;; The message of a StackOverflow entry. One string, so
  ;; self-throw-queued? can find the entry with eq?.
  (define stack-overflow-message "stack overflow")

  ;; base's stackOverflow, or the placeholder StackOverflow
  ;; (raise-base-exception's lookup).
  (define (stack-overflow-value)
    (if (top-level-bound? stack-overflow-name)
        (top-level-value stack-overflow-name)
        'StackOverflow))

  ;; Should t get a StackOverflow now? A limit, none queued, and the
  ;; walk reaches the limit (never in the portable variant).
  ;; Interrupts off.
  (define (stack-over-limit? t)
    (and (> stack-limit 0)
         (not (self-throw-queued? t stack-overflow-message))
         (let ([w (thread-stack-words t stack-limit)])
           (and w (>= w stack-limit)))))

  ;; The walk's marks: thread -> a list of weak pairs (link . words),
  ;; the top three links of t's last whole walk and the words from
  ;; each down (prims's stack-walk). Three, so a short catch# popped
  ;; and pushed again on top of a deep stack still meets one. The
  ;; pairs are weak, so a stale mark (the stack shrank below it) holds
  ;; nothing alive; the key is an ephemeron. Not a thread field: the
  ;; record is final (S04, S05).
  (define stack-marks (make-ephemeron-eq-hashtable))

  ;; The links the last walk visited, for the tests.
  (define walk-hops 0)

  ;; The words of t's stack (t is current), from the walk: it stops at
  ;; the first mark it meets and adds its words. Stops at limit (then
  ;; >= limit, and the marks stay). #f in the portable variant.
  ;; Interrupts off.
  (define (thread-stack-words t limit)
    (let-values ([(w marks hops)
                  (stack-walk limit (eq-hashtable-ref stack-marks t '()))])
      (set! walk-hops hops)
      (when marks
        (eq-hashtable-set! stack-marks t marks))
      w))

  ;; The links the last thread-stack-words visited.
  (define (last-walk-hops) walk-hops)

  ;; Is a runtime self-throw (source #f) with this message (eq?) in
  ;; t's pending? Interrupts off.
  (define (self-throw-queued? t message)
    (exists (lambda (e)
              (and (not (throwto-msg-source e)) (eq? (throwto-msg-message e) message)))
            (thread-pending t)))

  ;;; The allocation limit
  ;; See Note [The allocation limit].

  ;; GHC's allocLimitKill and allocLimitRunHook (rts/Schedule.c), set
  ;; by setAllocLimitKill. Nothing reads the hook flag: no hook thread.
  (define alloc-limit-kill? #t)
  (define alloc-limit-hook? #f)

  ;; setAllocLimitKill's two bools: 0 is false, anything else true.
  (define (set-alloc-limit-flags! kill hook)
    (set! alloc-limit-kill? (not (eqv? kill 0)))
    (set! alloc-limit-hook? (not (eqv? hook 0))))

  ;; The two flags, kill and hook, for the tests.
  (define (alloc-limit-flags) (values alloc-limit-kill? alloc-limit-hook?))

  ;; The counter after a throw: GHC's allocLimitGrace (100 KiB,
  ;; rts/RtsFlags.c), fixed (-xq is not taken).
  (define alloc-limit-grace (* 100 1024))

  ;; The message of an AllocationLimitExceeded entry. One string, so
  ;; self-throw-queued? can find the entry with eq?.
  (define alloc-limit-message "allocation limit exceeded")

  ;; base's allocationLimitExceeded, or the placeholder
  ;; AllocationLimitExceeded.
  (define (alloc-limit-value)
    (if (top-level-bound? allocation-limit-exceeded-name)
        (top-level-value allocation-limit-exceeded-name)
        'AllocationLimitExceeded))

  ;; Should t (current) get an AllocationLimitExceeded now? Its flag is
  ;; on and its counter below 0. Then with kill on, the counter goes
  ;; back to the grace (hence the !), and #t unless one is queued. The reset comes
  ;; first: the raise does not return in t. With kill off the flag is
  ;; cleared, #f. A port of GHC's schedulePostRunThread
  ;; (rts/Schedule.c). Interrupts off.
  (define (alloc-limit-throw! t)
    (and (thread-alloc-limit? t)
         (< (rts:stg_getThreadAllocationCounterzh) 0)
         (cond
           [alloc-limit-kill?
            (prim:setThreadAllocationCounter^ alloc-limit-grace)
            (not (self-throw-queued? t alloc-limit-message))]
           [else
            (rts:rts_disableThreadAllocationLimit t)
            #f])))

  ;; The check at control's restore-mask! to 0:
  ;; queues the entry, and the caller delivers it. t is current.
  ;; Interrupts off.
  (define (check-alloc-limit! t)
    (when (alloc-limit-throw! t)
      (insert-entry! t (make-throwto-msg #f t (alloc-limit-value)
                                         alloc-limit-message #f))))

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

  ;; Puts t at the back of the run queue. t is a thread or a work
  ;; item (Note [Work items]).
  (define (enqueue! t)
    (disable-interrupts)
    (let ([cell (list t)])
      (if (null? run-head)
          (set! run-head cell)
          (set-cdr! run-tail cell))
      (set! run-tail cell))
    (enable-interrupts))

  ;; Takes the first thread or work item off the queue, or #f if it
  ;; is empty. Interrupts off.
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

  ;; Runs x, taken off the queue: switches a thread in, or calls a
  ;; work item (Note [Work items]). Interrupts off, no current thread.
  ;; Never returns.
  (define (run-queued! x)
    (if (procedure? x) (x) (switch-in! x)))

  ;; Puts t at the front of the run queue. Interrupts off.
  (define (push! t)
    (let ([cell (cons t run-head)])
      (when (null? run-head) (set! run-tail cell))
      (set! run-head cell)))

  ;; Runs the next thread of the queue, after a round of the waiters.
  ;; Interrupts off, no current thread. Never returns. With nothing
  ;; to run but waiters, the idle loop. With nothing at all, the
  ;; deadlock loop, or a Chez error with no hooks (Note [Deadlock]).
  (define (run-next!)
    (when (waiters?) (check-waiters!))
    (let ([t (dequeue!)])
      (cond
        [t (run-queued! t)]
        [(waiters?)
         (set-timer 0)
         (run-in-empty-continuation idle-loop!)]
        [deadlock-step
         (set-timer 0)
         (run-in-empty-continuation deadlock-loop!)]
        [else (no-runnable!)])))

  ;; Waits for a waiter to wake, then runs it. In an empty
  ;; continuation, interrupts off. Never returns.
  (define (idle-loop!)
    (wait-for-waiters!)
    (let ([t (dequeue!)])
      (cond
        [t (run-queued! t)]
        [deadlock-step (deadlock-loop!)]
        [else (no-runnable!)])))

  ;;; Deadlock
  ;;; See Note [Deadlock].

  ;; gc's deadlock-step! and rts's no-threads-exit!, or #f (tools).
  (define deadlock-step #f)
  (define deadlock-give-up #f)

  ;; Sets the deadlock hooks: step is gc's deadlock-step!, give-up
  ;; rts's no-threads-exit!. #f for both takes them off. Call it
  ;; outside any window.
  (define (set-deadlock-hooks! step give-up)
    (when step (ensure-poll!))
    (set! deadlock-step step)
    (set! deadlock-give-up give-up))

  ;; The deadlock loop. In an empty continuation, timer off, count 1,
  ;; no current thread. Never returns.
  (define (deadlock-loop!)
    ;; First the signals Chez deferred: their threads run, no step.
    (enable-interrupts)
    (disable-interrupts)
    (if (pair? run-head)
        (run-queued! (dequeue!))
        (let ([wait? (deadlock-step)])
          (cond
            [(pair? run-head) (run-queued! (dequeue!))]
            [wait?
             (wait-for-signal!)
             (run-queued! (dequeue!))]
            [else
             (deadlock-give-up)
             (let ([t (dequeue!)])
               (if t (run-queued! t) (no-runnable!)))]))))

  ;; Waits until a signal handler queues a thread: one window, then
  ;; poll with no fd and no timeout, until the queue is not empty.
  ;; poll-waiters! opens a window on each EINTR. Count 1.
  (define (wait-for-signal!)
    (enable-interrupts)
    (disable-interrupts)
    (let loop ()
      (when (null? run-head)
        (poll-waiters! -1)
        (loop))))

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
  (define (suspend! resume) (switch-away! resume #f))

  ;; suspend! for a thread that stays runnable (yield#, a slice's
  ;; end): the return also runs the switch-in hook, at count 1,
  ;; before the enable that starts the slice (Note [In-flight
  ;; validation]).
  (define (suspend-runnable!) (switch-away! return-0 #t))

  ;; suspend!'s body. validate?: run the switch-in hook at the return.
  (define (switch-away! resume validate?)
    (let* ([t (current-thread)]
           [v (call/1cc
               (lambda (k)
                 (thread-cont-set! t k)
                 (switch-out! t)
                 (run-next!)))])
      ;; Count 1. Read the current thread again: in a resumer this code
      ;; runs in another thread than the one that blocked. The hook
      ;; goes after a delivery: deliver-pending! returns only in a
      ;; resumer, and the hook then checks the resumer's transaction.
      (let ([me (current-thread)])
        (cond
          [(eq? v async-marker)
           (when (pair? (thread-pending me))
             (deliver-pending!))
           (when validate? (stm-switch-in-hook))
           (enable-interrupts)
           (resume)]
          [(deliverable? me)
           (deliver-pending!)
           (when validate? (stm-switch-in-hook))
           (enable-interrupts)
           v]
          [else
           (when validate? (stm-switch-in-hook))
           (enable-interrupts)
           v]))))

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

  ;; The idle loop's rounds: each opens one window, so the signals
  ;; Chez deferred start their threads (D298), then, if none did,
  ;; waits in poll until the first sleeper's time or an IO waiter is
  ;; ready. Returns when a thread is runnable, or no waiter is left.
  ;; Interrupts off, no current thread.
  (define (wait-for-waiters!)
    (set! rounds (+ rounds 1))
    (let loop ()
      (unless (wake-sleepers! (monotonic-ns))
        (enable-interrupts)
        (disable-interrupts)
        (when (null? run-head)
          (poll-waiters! (idle-timeout)))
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
         ;; The deferred Chez signal handlers run here, and queue the
         ;; handler threads (D296).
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

  ;; For stm, at load.
  (define (set-stm-remove-hook! p) (set! stm-remove-hook p))

  ;; For stm, at load (Note [In-flight validation]).
  (define (set-stm-switch-in-hook! p) (set! stm-switch-in-hook p))

  ;; For stm, at load (Note [Delivery]).
  (define (set-stm-abort-hook! p) (set! stm-abort-hook p))

  ;; Takes the blocked thread t off what it waits on: GHC's
  ;; removeFromQueues. #t if it was there. Interrupts off. See Note
  ;; [Removing a blocked thread].
  (define (remove-blocked! t)
    (or (remove-from-blackhole-queue! t)
        (remove-from-waiters! t)
        (remove-from-pending-queue! t)
        (mvar-remove-hook t)
        (stm-remove-hook t)))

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
  ;; (rts/RaiseAsync.h): the MVar ops, read, write, delay, STM,
  ;; throwTo. Not a blackhole.
  (define (interruptible-status? status)
    (or (= status status-blocked-on-mvar)
        (= status status-blocked-on-mvar-read)
        (= status status-blocked-on-read)
        (= status status-blocked-on-write)
        (= status status-blocked-on-delay)
        (= status status-blocked-on-stm)
        (= status status-blocked-on-msg-throw-to)))

  ;; Can an async exception interrupt t in a block with status? Mask
  ;; 0, or mask 2 and an interruptible block. Inside a transaction
  ;; too: the delivery aborts it (GHC's interruptible() has no trec
  ;; test either).
  (define (interruptible-now? t status)
    (let ([m (thread-mask t)])
      (or (= m 0)
          (and (= m 2) (interruptible-status? status)))))

  ;; Does t take a pending exception at a plain safe point? Something
  ;; pending, mask 0.
  (define (deliverable? t)
    (and (pair? (thread-pending t))
         (= (thread-mask t) 0)))

  ;; Has t a frame that is not an STM frame or a mask frame? Without
  ;; one an async exception kills t (raise-in!, async's throwTo).
  (define (has-handler-frame? t)
    (exists (lambda (f) (not (or (stm-frame? f) (mask-frame? f))))
            (thread-handlers t)))

  ;; Raises the first pending exception in the current thread. Count
  ;; exactly 1 (a Chez error else: a wrong count would hang later).
  ;; Never returns, except in a resumer (a thread that forced a
  ;; frozen thunk): there it gives 'resume, with the count at 1. Past
  ;; STM frames it aborts the transaction, or the levels passed. See
  ;; Note [Delivery].
  (define (deliver-pending!)
    (let ([n (disable-interrupts)])
      (enable-interrupts)
      (unless (= n 2)
        (all-interrupts-on!)
        (error 'deliver-pending! "the disable count is not 1" (- n 1))))
    (let* ([t (current-thread)]
           [entry (car (thread-pending t))]
           [source (throwto-msg-source entry)])
      (thread-pending-set! t (cdr (thread-pending t)))
      ;; GHC's maybePerformBlockedException wakes the thrower.
      (when (and source (eq? (thread-blocked-on source) entry))
        (wake! source 0))
      ;; f: the first frame that is not an STM frame or a mask frame,
      ;; or #f. af: the atomically# frame on the way, or #f. n: the
      ;; catchSTM# and catchRetry# frames on the way. m1, m2: the mask
      ;; frames on the way above af and below it, innermost first
      ;; (reversed here). STM frames passed are not kept: their levels
      ;; are aborted.
      (let loop ([fs (thread-handlers t)] [af #f] [n 0] [m1 '()] [m2 '()])
        (cond
          [(and (pair? fs) (mask-frame? (car fs)))
           (if af
               (loop (cdr fs) af n m1 (cons (car fs) m2))
               (loop (cdr fs) af n (cons (car fs) m1) m2))]
          [(and (pair? fs) (stm-frame? (car fs)))
           (if (eq? (handler-frame-handler (car fs)) atomically-frame-tag)
               (loop (cdr fs) (car fs) n m1 m2)
               (loop (cdr fs) af (+ n 1) m1 m2))]
          [else
           (when (or af (> n 0)) (stm-abort-hook t (and af #t) n))
           (deliver-to! t entry (and (pair? fs) (car fs)) af
                        (reverse m1) (reverse m2))]))))

  ;; deliver-pending!'s freeze and escape to frame f (#f: none), past
  ;; the atomically# frame af (#f: none). frames1, frames2: the mask
  ;; frames passed above af and below it (all of them with no af),
  ;; top first. See Note [Delivery].
  (define (deliver-to! t entry f af frames1 frames2)
    (let ([stop (and f (handler-frame-head f))]
          ;; The prompt frames above f. Memory only: the resume keeps
          ;; only the frames of its run anyway.
          [mc (frames-above (thread-metacont t) (if f (handler-frame-depth f) 0))])
      (call/cc
       (lambda (k)
         (if af
             (freeze-transaction! t af stop (lambda () (k 'resume)) mc frames1 frames2)
             (freeze-update-list! (update-list-head) stop (lambda () (k 'resume))
                                  mc frames1))
         (set-update-list-head! stop)
         (cond
           [f
            (thread-mask-set! t (if (= (handler-frame-mask f) 1) 1 2))
            ;; Count 1, as the raise funnel: the landing takes the
            ;; window over.
            ((handler-frame-escape f)
             (make-thrown f (throwto-msg-payload entry) (throwto-msg-message entry)))]
           [(main-thread? t)
            (all-interrupts-on!)
            (error 'deliver-pending! "no handler frame in the main thread"
                   (throwto-msg-message entry))]
           [else
            ;; A dead thread keeps no STM frame (as raise-in!).
            ;; thread-exit! opens its own window: count 0 at entry.
            (thread-handlers-set! t '())
            (enable-interrupts)
            (thread-exit! status-died)])))))

  ;; The prompt frames of mc (top first) whose mdepth is above depth.
  (define (frames-above mc depth)
    (if (and (pair? mc) (> (prompt-frame-mdepth (car mc)) depth))
        (cons (car mc) (frames-above (cdr mc) depth))
        '()))

  ;; A delivery past af freezes two runs. Run 1, the head down to
  ;; af's head: thunks forced inside the transaction; resume K. Run 2,
  ;; af's head down to stop: the thunk that called atomically# and
  ;; those under it; resume = af's escape with the re-run marker, so
  ;; the resumer runs the transaction again (GHC's stg_atomically,
  ;; #5866). The escape goes at count 1; the landing takes the window
  ;; over. mc: the prompt frames above the target. frames1, frames2:
  ;; the mask frames for run 1 and run 2. Count 1. See Note
  ;; [Delivery].
  (define (freeze-transaction! t af stop resume mc frames1 frames2)
    (let ([ha (handler-frame-head af)])
      (freeze-update-list! (update-list-head) ha resume mc frames1)
      (freeze-update-list! ha stop
                           (lambda () ((handler-frame-escape af) stm-rerun-mark))
                           mc frames2)))

  ;; The atomically# frame on t's handlers, the innermost one. None is
  ;; a Chez error named who.
  (define (atomically-frame-of t who)
    (let loop ([fs (thread-handlers t)])
      (cond
        [(null? fs)
         (all-interrupts-on!)
         (error who "no atomically# frame" (thread-id t))]
        [(eq? (handler-frame-handler (car fs)) atomically-frame-tag) (car fs)]
        [else (loop (cdr fs))])))

  ;; The frames above af on t's handlers that were pushed inside a
  ;; thunk the transaction forced (head not af's): catch# and mask
  ;; frames, top first. GHC keeps them in the AP_STACK (RaiseAsync.c:
  ;; a CATCH_FRAME is passed when there is no exception). An STM
  ;; frame always has af's head: no thunk runs STM code, except
  ;; through unsafeCoerce; then a Chez error at the copy's landing
  ;; (GHC: undefined). Count 1.
  (define (frames-in-thunks t af)
    (let ([stop (handler-frame-head af)])
      (let loop ([fs (thread-handlers t)])
        (cond
          [(eq? (car fs) af) '()]
          [(eq? (handler-frame-head (car fs)) stop) (loop (cdr fs))]
          [else (cons (car fs) (loop (cdr fs)))]))))

  ;; Runs the current thread's transaction again: stm's switch-in hook
  ;; found it invalid. Count exactly 1 (a Chez error else). Never
  ;; returns, except in a resumer of the thunks it froze: there it
  ;; gives 'resume, count 1, and the caller enables. See Note
  ;; [In-flight validation].
  (define (restart-transaction!)
    (let ([n (disable-interrupts)])
      (enable-interrupts)
      (unless (= n 2)
        (all-interrupts-on!)
        (error 'restart-transaction! "the disable count is not 1" (- n 1))))
    (let* ([t (current-thread)]
           [af (atomically-frame-of t 'restart-transaction!)])
      (set! restarts (+ restarts 1))
      (restart-from! t af (handler-frame-head af))))

  ;; restart-transaction!'s freeze and escape.
  (define (restart-from! t af stop)
    (call/cc
     (lambda (k)
       ;; The frames pushed inside the forced thunks go in the
       ;; record's segment; a resume puts copies back (Note [Resuming]
       ;; in (vhc runtime thunk), D303). Before the handlers are cut.
       ;; The whole metacont, where deliver-to! keeps only the frames
       ;; above f: both are right, since the resume keeps only the
       ;; frames whose head is in its run. deliver-to!'s cut just
       ;; saves memory.
       (freeze-update-list! (update-list-head) stop (lambda () (k 'resume))
                            (thread-metacont t) (frames-in-thunks t af))
       (set-update-list-head! stop)
       (thread-trec-set! t #f)
       (thread-handlers-set! t (handler-frame-outer af))
       ;; A prompt pushed in run 1 must not stay for run 2 (D300).
       (cut-metacont! t (handler-frame-depth af))
       ;; A plain write: GHC replays the mask frames it strips.
       (thread-mask-set! t (handler-frame-mask af))
       (enable-interrupts)
       ((handler-frame-escape af) stm-rerun-mark))))

  ;; killThread# on the current thread (GHC's stg_killMyself): raises
  ;; payload now, mask or not, inside a transaction too (it aborts).
  ;; Count 0. Gives 0, in a resumer only (killThread# returns as if it
  ;; had returned).
  (define (throw-to-self! payload message)
    (disable-interrupts)
    (let ([t (current-thread)])
      ;; The front: this one is raised now, the others wait.
      (thread-pending-set! t (cons (make-throwto-msg t t payload message #f)
                                   (thread-pending t)))
      (deliver-pending!)
      (enable-interrupts)
      0))

  ;; The runtime's own async exception for the current thread (-K,
  ;; the allocation limit; GHC's throwToSelf). Count 1, from the
  ;; timer's handler. Mask 0: raised now (inside a transaction too:
  ;; it aborts), the timer armed first by (arm!) (Note [The timer]; a
  ;; fresh slice by default, the rest of the slice from a check-only
  ;; expiry); it returns only in a resumer, and gives #t: raised.
  ;; Else queued as
  ;; any other entry (insert-entry!), source #f, and gives #f. The
  ;; count is 1 at the return.
  (define raise-async-self!
    (case-lambda
      [(payload message) (raise-async-self! payload message arm-timer!)]
      [(payload message arm!)
       (let* ([t (current-thread)]
              [entry (make-throwto-msg #f t payload message #f)])
         (cond
           [(= (thread-mask t) 0)
            (thread-pending-set! t (cons entry (thread-pending t)))
            (arm!)
            (deliver-pending!)
            #t]
           [else
            (insert-entry! t entry)
            #f]))]))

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
  ;; exception now. Count 1 or more, the caller's window: throwTo
  ;; calls it at 1, gc's step at 1 or more, maybe with no current
  ;; thread, for an unreachable thread (D295). See Note [Delivery]:
  ;; - no frame but STM ones, nothing under evaluation, not main: it
  ;;   dies now (raiseAsync's STOP_FRAME case, after the
  ;;   ATOMICALLY_FRAME's abort: the trec is cleared);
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
        [(and (not (has-handler-frame? target))
              (not (thread-saved-head target))
              (not (main-thread? target)))
         (thread-trec-set! target #f)
         (thread-handlers-set! target '())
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
    (let ([t (new-child action (inherited-mask))])
      (disable-interrupts)
      (launch! t)
      (quick-switch!)
      (enable-interrupts)
      t))

  ;; fork! for forkOn#: the thread is locked (GHC's TSO_LOCKED). The
  ;; current slice goes on.
  (define (fork-on! action)
    (let ([t (new-child action (inherited-mask))])
      (thread-locked?-set! t #t)
      (disable-interrupts)
      (launch! t)
      (ensure-armed!)
      (enable-interrupts)
      t))

  ;; A thread the runtime starts (the finalizer batch, the signal
  ;; handlers): it runs (action s), then exits. Unmasked, as GHC's
  ;; createIOThread. Queued at the back, with no quick-switch!: it
  ;; runs at a later switch. Works with no current thread, at any
  ;; disable count (the collect handler is at 1 or more).
  (define (spawn-thread! action)
    (let ([t (new-child action 0)])
      (disable-interrupts)
      (launch! t)
      (enable-interrupts)
      t))

  ;; The current thread's mask, or 0 with no current thread: what a
  ;; forked thread starts with (GHC).
  (define (inherited-mask)
    (let ([parent (current-thread)])
      (if parent (thread-mask parent) 0)))

  ;; A thread with mask mask, not queued yet: only listThreads# sees
  ;; it.
  (define (new-child action mask)
    (let ([t (new-thread!)])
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
  ;; every thread that ends). A death goes to thread-died-hook last.
  ;; A t that is done already is not counted again: main finishes in
  ;; wait-for-incalls! and then runs the exit flush ((vhc runtime
  ;; callback)). Interrupts off.
  (define (finish-thread! t status)
    (unless (>= (thread-status t) status-finished)
      (set! live-threads (- live-threads 1)))
    (thread-status-set! t status)
    (thread-cont-set! t #f)
    (for-each (lambda (entry)
                (let ([source (throwto-msg-source entry)])
                  (when (and source (eq? (thread-blocked-on source) entry))
                    (wake! source 0))))
              (thread-pending t))
    (thread-pending-set! t '())
    (when (= status status-died) (thread-died-hook t)))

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

  ;; yield# s: to the back of the run queue. Queued before
  ;; suspend-runnable! stores its cont: nothing runs in between,
  ;; interrupts are off. Its return runs the switch-in hook (Note
  ;; [In-flight validation]).
  (define (prim:yield^)
    (disable-interrupts)
    (enqueue! (current-thread))
    (suspend-runnable!))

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

  ;;; Callbacks
  ;;; See Note [Work items].

  ;; Called by finish-thread! with a thread that died, and by
  ;; reset-scheduler!, in their windows. callback sets both at load.
  (define thread-died-hook (lambda (t) (void)))
  (define reset-hook (lambda () (void)))

  (define (set-thread-died-hook! p) (set! thread-died-hook p))
  (define (set-reset-hook! p) (set! reset-hook p))

  ;;; The tool rule

  ;; Back to one thread: the main thread is current again (its live
  ;; state from its fields, if it was not running), the queue is
  ;; empty (the threads in it are dropped), main has no pending async
  ;; exception, listThreads# gives main only, the timer is off, no
  ;; stack limit (-K: hs-main sets it after), the allocation limit
  ;; flags are GHC's defaults and main's limit is off. Then
  ;; reset-hook (callback's: no incall level left). If main was
  ;; collected, a new thread takes its place. reset-haskell-state! in
  ;; (vhc runtime control) calls it first.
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
      (set! slice-left 0)
      (set! stack-limit 0)
      (hashtable-clear! stack-marks)
      (set-alloc-limit-flags! 1 0)
      (rts:rts_disableThreadAllocationLimit m)
      (thread-cont-set! m #f)
      (thread-blocked-on-set! m #f)
      (thread-wake-at-set! m #f)
      (thread-fd-set! m #f)
      (thread-wake-value-set! m 0)
      (thread-pending-set! m '())
      (thread-metacont-set! m '())
      (thread-status-set! m status-running)
      (set-timer 0)
      (reset-c-finalizer-count!)
      (reset-hook)
      (enable-interrupts)))

  ;;; For the tests

  ;; The number of threads in the run queue.
  (define (run-queue-length) (length run-head))

  ;; The deadlock hooks: (step give-up), #f when unset.
  (define (deadlock-hooks) (list deadlock-step deadlock-give-up))

  ;; Two values: the expiries and the switches they made, so far.
  (define (timer-counts) (values expiries timer-switches))

  ;; The transactions restarted at a switch-in so far.
  (define (restart-count) restarts)

  ;; The check-only expiries so far.
  (define (check-expiry-count) check-expiries)

  ;; The current slice as a list: its ticks, the ticks not armed yet
  ;; (slice-left), the fork# flag (context-switch?) and its start in
  ;; ns.
  (define (slice-state)
    (list slice-ticks slice-left context-switch? slice-start-ns))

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

  ;;; Safe calls
  ;;; See Note [Safe calls].

  ;; The enter hook: opens the window and marks the current thread
  ;; with status (10 or 11). The count must be 0 at entry. The who of
  ;; the errors is 'foreign-call, the public name, as in ffi.
  (define (safe-call-enter! status)
    (let* ([n (disable-interrupts)] [t (current-thread)])
      (unless (= n 1)
        (all-interrupts-on!)
        (error 'foreign-call "a safe call inside a window" (- n 1)))
      (unless t
        (all-interrupts-on!)
        (error 'foreign-call "a safe call with no current thread"))
      (thread-status-set! t status)
      (thread-blocked-on-set! t 'foreign)))

  ;; The leave hook: count 1. Status 0, then the pending exception
  ;; if the thread takes one now, then the window shuts.
  (define (safe-call-leave!)
    (let ([t (current-thread)])
      (thread-status-set! t status-running)
      (thread-blocked-on-set! t #f)
      (when (deliverable? t) (deliver-pending!))
      (enable-interrupts)))

  ;;; At load

  (set-blackhole-hooks! block-on-blackhole! wake!)
  (set-safe-call-hooks! safe-call-enter! safe-call-leave!)
  ;; mvar and stm set their remove hooks when they load.
  ;; A thread parameter, not bound in a continuation: the empty
  ;; continuation keeps it.
  (timer-interrupt-handler timer-expired!))
