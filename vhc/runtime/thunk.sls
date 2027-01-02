;;; Thunks: records, force-thunk, the update list (spec §8.2,
;;; docs/runtime.md).
;;;
;;; A thunk is a record. Field code is its state:
;;;   a procedure      unevaluated (s1 is fv1)
;;;   a blackhole      evaluating (s1 is the update-list link)
;;;   a waiters record evaluating, and other threads wait for it
;;;   #f               evaluated (s1 is the value)
;;;   a frozen record  frozen by an async exception (s1 is still the
;;;                    link). Forcing it resumes it. See Note
;;;                    [Freezing] and Note [Resuming].
;;;   a resumed record frozen, then resumed by a thread that runs it
;;;                    now (s1 is the link). See Note [Resuming].
;;;   anything else    an invariant break: a Chez error.
;;; The blackhole is the owner thread's own (thread.sls). The running
;;; thread's is in the-blackhole; sched's switch swaps it. See Note
;;; [Blackholes and waiters].
;;; So code holds six kinds of value, and s1 three meanings, on
;;; purpose: it is the spec layout (§8.2).
;;; Slots s2... hold the other free variables. thunkK has K free
;;; variables, K = 1...8. thunkv has more: fv2... are in a vector.
;;;
;;; The code-procedure contract (what codegen emits):
;;;
;;;   (define |U:M.f%t3|
;;;     (lambda (t fv1)
;;;       (let ([fv2 (thunk3-s2 t)] [fv3 (thunk3-s3 t)])
;;;         (thunk3-s2-set! t 0)
;;;         (thunk3-s3-set! t 0)
;;;         body)))
;;;
;;; - Two parameters: the thunk and the value of slot 1.
;;; - Copy slots 2...K into locals and clear them before any call. A
;;;   literal immediate skips the write barrier; we use 0.
;;; - Never read or write s1 (it is the link while the code runs) or
;;;   code.
;;; - thunkv: read fvs, clear it with one write, then read the vector.
;;;   thunk1: nothing to clear. No free variable: a thunk1 with fv1 0.
;;; - body gives a value in WHNF, never a thunk. force-thunk does not
;;;   check it.
;;;
;;; A raise out of a thunk's code leaves it blackholed. If catch#
;;; catches it, control.sls gives the thunk a code that raises again
;;; (the re-raise update). A Chez error leaves it blackholed: a later
;;; force says <<loop>> (in the same thread, or once the owner is
;;; dead).
;;;
;;; letrec back-patching writes slots (thunk-s1-set!, thunkK-sJ-set!)
;;; before the first force. A CAF is a thunk in a top-level variable.
;;;
;;; It uses nothing from prims: the portable record ops are calls, and
;;; a call can't go in a window (Note [No interrupt check in the
;;; windows]). So it is the same in both variants.
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; checker-only STYLE rules, and does:
;;; - records with a parent (the spec's layout);
;;; - top-level variables that are set! (the update-list head, D38,
;;;   the-blackhole, the two hooks, and in-window?, in the window
;;;   test's copy);
;;; - fields that hold several kinds of value (code, s1, above; a
;;;   frozen record's running: #f, a thread or 'retired) or #f (the
;;;   waiter records' thread and next, the waiters' head, a frozen
;;;   record's stop and waiters);
;;; - work at load: the-blackhole starts as the main thread's
;;;   blackhole (thread.sls makes main at its own load), and
;;;   no-thread-blackhole is made then;
;;; - procedure?, which has no checker type;
;;; - call/cc, to resume a frozen thunk and to freeze it again (Note
;;;   [Resuming]).
(library (vhc runtime thunk)
  (export ;; The parent
          thunk? thunk-code thunk-code-set! thunk-s1 thunk-s1-set!
          ;; The children
          make-thunk1 thunk1?
          make-thunk2 thunk2?
          thunk2-s2 thunk2-s2-set!
          make-thunk3 thunk3?
          thunk3-s2 thunk3-s2-set! thunk3-s3 thunk3-s3-set!
          make-thunk4 thunk4?
          thunk4-s2 thunk4-s2-set! thunk4-s3 thunk4-s3-set!
          thunk4-s4 thunk4-s4-set!
          make-thunk5 thunk5?
          thunk5-s2 thunk5-s2-set! thunk5-s3 thunk5-s3-set!
          thunk5-s4 thunk5-s4-set! thunk5-s5 thunk5-s5-set!
          make-thunk6 thunk6?
          thunk6-s2 thunk6-s2-set! thunk6-s3 thunk6-s3-set!
          thunk6-s4 thunk6-s4-set! thunk6-s5 thunk6-s5-set!
          thunk6-s6 thunk6-s6-set!
          make-thunk7 thunk7?
          thunk7-s2 thunk7-s2-set! thunk7-s3 thunk7-s3-set!
          thunk7-s4 thunk7-s4-set! thunk7-s5 thunk7-s5-set!
          thunk7-s6 thunk7-s6-set! thunk7-s7 thunk7-s7-set!
          make-thunk8 thunk8?
          thunk8-s2 thunk8-s2-set! thunk8-s3 thunk8-s3-set!
          thunk8-s4 thunk8-s4-set! thunk8-s5 thunk8-s5-set!
          thunk8-s6 thunk8-s6-set! thunk8-s7 thunk8-s7-set!
          thunk8-s8 thunk8-s8-set!
          make-thunkv thunkv? thunkv-fvs thunkv-fvs-set!
          ;; Blackholes and waiters
          current-blackhole switch-blackhole!
          set-blackhole-hooks! wake-thunk-waiters!
          remove-from-blackhole-queue!
          blackhole-waiters? blackhole-waiters-blackhole blackhole-waiters-length
          ;; Freezing (async exceptions) and resuming
          frozen? frozen-resume frozen-dhead frozen-stop frozen-running
          frozen-waiters frozen-metacont frozen-frames freeze-update-list!
          resumed? resumed-owner resumed-rec resumed-outer retire-record!
          ;; Forcing
          force-thunk whnf
          ;; Inspection and the update list
          thunk-state update-list-head set-update-list-head!
          ;; The window test
          window-open?)
  (import (chezscheme)
          (vhc runtime exception)
          (only (vhc runtime thread)
                make-blackhole blackhole? blackhole-owner thread-blackhole
                current-thread thread-status thread-blocked-on
                status-finished status-died all-interrupts-on!
                thread-handlers thread-metacont thread-trec metacont-depth
                handler-frame-head handler-frame-mask handler-frame-depth
                prompt-frame-head prompt-frame-mask prompt-frame-hdepth
                prompt-frame-mdepth splice-handler-frames! splice-prompt-frames!))

  ;;; Records

  ;; The parent. Not sealed, never built directly: every thunk is an
  ;; instance of one of the sealed children below. thunk? is its
  ;; predicate (cp0 inlines it).
  (define-record-type thunk
    (fields (mutable code) (mutable s1))
    (nongenerative vhc:thunk))

  ;; thunkK: K free variables. s1 holds fv1, s2...sK hold fv2...fvK.
  (define-record-type thunk1
    (parent thunk)
    (nongenerative vhc:thunk1)
    (sealed #t))

  (define-record-type thunk2
    (parent thunk)
    (fields (mutable s2))
    (nongenerative vhc:thunk2)
    (sealed #t))

  (define-record-type thunk3
    (parent thunk)
    (fields (mutable s2) (mutable s3))
    (nongenerative vhc:thunk3)
    (sealed #t))

  (define-record-type thunk4
    (parent thunk)
    (fields (mutable s2) (mutable s3) (mutable s4))
    (nongenerative vhc:thunk4)
    (sealed #t))

  (define-record-type thunk5
    (parent thunk)
    (fields (mutable s2) (mutable s3) (mutable s4) (mutable s5))
    (nongenerative vhc:thunk5)
    (sealed #t))

  (define-record-type thunk6
    (parent thunk)
    (fields (mutable s2) (mutable s3) (mutable s4) (mutable s5)
            (mutable s6))
    (nongenerative vhc:thunk6)
    (sealed #t))

  (define-record-type thunk7
    (parent thunk)
    (fields (mutable s2) (mutable s3) (mutable s4) (mutable s5)
            (mutable s6) (mutable s7))
    (nongenerative vhc:thunk7)
    (sealed #t))

  (define-record-type thunk8
    (parent thunk)
    (fields (mutable s2) (mutable s3) (mutable s4) (mutable s5)
            (mutable s6) (mutable s7) (mutable s8))
    (nongenerative vhc:thunk8)
    (sealed #t))

  ;; More than 8 free variables: fvs is a vector of fv2...fvK.
  (define-record-type thunkv
    (parent thunk)
    (fields (mutable fvs))
    (nongenerative vhc:thunkv)
    (sealed #t))

  ;;; Blackholes and waiters

  #| Note [Blackholes and waiters]

  Each thread has its own blackhole (thread.sls, made by new-thread!).
  force-thunk claims a thunk with the-blackhole: the running thread's.
  It is one top-level variable, swapped by sched's switch like the
  update-list head. With no thread current it holds a blackhole with
  owner #f, so it never pins a thread (D103).

  Forcing a thunk that is being evaluated (force-slow):

  - Our own blackhole, or a waiters record that holds it: <<loop>>
    (NonTermination), as before. GHC would block on itself and find
    the loop at GC; we raise at once.
  - The blackhole of a thread that is #f, finished or died: nobody
    will ever update it, so <<loop>> too (the orphan rule, no GHC
    equivalent). It happens only after a Chez error, a panic or a
    tool's escape. It helps new forcers only: waiters already queued
    when such an owner died are never woken by it. If the thunk dies,
    the thread guardian finds them (D295). If it stays reachable (a
    CAF, or one main holds), so do they: they are never resurrected
    (§11, "CAFs never collected").
  - Another thread's blackhole: the first forcer swaps code to a new
    blackhole-waiters record (GHC's BLOCKING_QUEUE, D89), which keeps
    the owner's blackhole. Then it pushes its waiter (GHC's
    MSG_BLACKHOLE) and blocks with status 2. Later forcers push on
    the same record. sched moves the owner to the front of the run
    queue (GHC's promoteInRunQueue).
  - A woken forcer re-forces. It finds the value, the re-raise code
    (control.sls: it raises the same exception), or a new owner's
    blackhole (it blocks again). The loop is a tail call.

  The queue is a stack: push at the head, wake from the head. So the
  newest waiter wakes first. This is GHC's order (messageBlackHole,
  wakeBlockingQueue): don't make it FIFO.

  A waiter is live while its thread's blocked-on is that waiter (as
  Note [MVar queue]). The wake skips stale ones.

  The wake: the update tests the state before its writes. Not our
  blackhole: update-slow reads it again in its own window, and for a
  waiters record does the writes and wake-thunk-waiters! there, before
  the enable. A wake after the enable could be lost: a delivery at the
  enable's check freezes the thread first. control's re-raise update
  and the freeze wake them too, in the same window as their write.
  Any new code that writes over a waiters record must wake them so
  (GHC's raiseAsync).

  thunk can't import sched (sched imports thunk). So the block and
  the wake go through two hooks that sched sets at load
  (set-blackhole-hooks!). They are on slow paths only.

  The read of code in force-slow is redone in a window: the timer
  may switch threads at force-slow's entry check, and the owner may
  update the thunk meanwhile. Blocking needs the disable
  count at exactly 1 (Note [Windows in sched]): a caller's open
  window, or no current thread, is a Chez error, raised with
  interrupts fully on.

  For S02 and S04:
  - remove-from-blackhole-queue! is GHC's removeFromQueues for
    BlockedOnBlackHole: it unlinks a live waiter.
  - wait! calls the block hook not in tail position, then re-forces
    whatever the wake value is. So an async exception for a thread
    blocked here is raised in suspend!'s return, inside the hook
    (Note [Removing a blocked thread] in (vhc runtime sched)).
  - A freeze over a waiters record calls wake-thunk-waiters! after
    its write, inside the freeze's window (Note [Freezing]).
  - Haskell code run from a handler (a collect-request-handler, a
    finalizer callback) runs with the count at 1 or more already. So
    there a force of a thunk another thread evaluates is a Chez error,
    not a block.
  |#

  ;; The running thread's blackhole: what force-thunk claims with. Set
  ;; only by switch-blackhole!.
  (define the-blackhole (thread-blackhole (current-thread)))

  ;; the-blackhole while no thread is current: it pins no thread.
  (define no-thread-blackhole (make-blackhole #f))

  ;; The running thread's blackhole, or the no-thread one.
  (define (current-blackhole) the-blackhole)

  ;; For sched's switch: t's blackhole, or the no-thread one when t is
  ;; #f.
  (define (switch-blackhole! t)
    (set! the-blackhole (if t (thread-blackhole t) no-thread-blackhole)))

  ;; code of a thunk that other threads wait for (GHC's
  ;; BLOCKING_QUEUE). blackhole is the owner's. head is the newest
  ;; waiter, or #f.
  (define-record-type blackhole-waiters
    (fields blackhole (mutable head))
    (nongenerative vhc:blackhole-waiters)
    (sealed #t))

  ;; One blocked forcer (GHC's MSG_BLACKHOLE). thread is #f once
  ;; removed by the S02 hook. next is the next older waiter, or #f.
  (define-record-type blackhole-waiter
    (fields (mutable thread) waiters (mutable next))
    (nongenerative vhc:blackhole-waiter)
    (sealed #t))

  ;; The hooks: (block-hook w owner) blocks the current thread on
  ;; waiter w, count exactly 1, and returns with interrupts on.
  ;; (wake-hook t v) makes t runnable. sched sets them at load. Until
  ;; then, a Chez error.
  (define (block-hook w owner)
    (all-interrupts-on!)
    (error 'force-thunk "no scheduler"))

  (define (wake-hook t v)
    (all-interrupts-on!)
    (error 'force-thunk "no scheduler"))

  ;; For sched, at load.
  (define (set-blackhole-hooks! block wake)
    (set! block-hook block)
    (set! wake-hook wake))

  ;;; The update list

  ;; The head of the running thread's update list: the innermost thunk
  ;; being evaluated, or #f. Linked through s1. A top-level variable,
  ;; as D38 says for one capability. Chez can't export a variable that
  ;; is set!, so the two procedures below read and write it.
  (define head #f)

  ;; The head: a thunk or #f.
  (define (update-list-head) head)

  ;; For catch# (M3) and the tests.
  (define (set-update-list-head! t) (set! head t))

  ;;; Forcing

  #| Note [No interrupt check in the windows]

  force-thunk has two windows: from the read of code the claim acts
  on to the link (read code, code := blackhole, s1 := head, head := t)
  and from the read of code after the call to the last write (test
  code, head := link, s1 := v, code := #f). An interrupt (timer, GC,
  keyboard) in a window would see a half-done thunk. Chez checks for
  interrupts only where
  np-insert-trap-check puts a check:

  - a call asks for a check; seq and let move the request up, above
    the stores before the call;
  - an if whose two arms ask gets the check above the if; if one arm
    asks, the check goes at the start of that arm;
  - error calls ask for none.

  So the call (code t fv1) gets its check at the start of the
  (procedure? code) arm, before the claim. Nothing else in the two
  windows asks for one. Traced with $np-tracer on 10.4.1 at optimize
  level 2. GC runs only at a check, so it can't run in a window
  either.

  The check is at the start of the arm, so it is after the first read
  of code. A thread switch there lets another thread claim, and even
  update, t before we claim it on the old read: two runs of the body,
  the second one on the value (s1) instead of the free variable, and
  a wrong value stored (D277). So the arm reads code
  again and claims on that read. That second read is inside the
  window: the inner arms both call ((code t fv1) and force-thunk
  again), so their check moves up to the outer arm's start, where
  there is one already. No new check. That inner if is the first of
  the two ifs allowed in a window: both its arms call. One arm with no
  call would put a check at the start of the other, inside the window.

  The update's if is the second one. Its write arm makes no call, but
  here that is fine. Every path through the (procedure? code) arm
  makes the call (code t fv1), so the arm has its own check, before
  the claim. The else arm's request moves up to that check. Chez may
  put a check at the start of the else arm, but it then strips it:
  the arm's check dominates it (strip-redundant-overflow-and-trap, D278
  (3)). So no check sits between the test and the last write.

  The test is before the writes. So a thunk that needs update-slow
  stays on the list, untouched, until update-slow's window. If a
  delivery comes first, it still freezes the thunk. The else arm
  closes the window first: it wrote nothing. update-slow reads code
  again in its own window.

  The window opens at the read, right after the call returns, not at
  the pop. A stale read would be the entry race again.

  One thing can still run in a window: the write barrier (%remember).
  When its segment is full it calls a C helper (scan-remembered-set).
  That is not an interrupt check and not a collection, so it is fine.

  Keep the windows free of anything that asks for a check: no call (a
  non-inlined accessor, the portable prims record ops, a log helper,
  assert), no if or when with an arm that makes no call, no loop. The
  thunk types' own accessors are inline. force-slow and update-slow
  make the calls, out of line, outside the windows.

  With one capability the claim is a plain write, so there is no if
  in the window. M12's CAS claim adds one: then every arm after the
  claim must make a call.

  Two finer points:

  - A call to a leaf procedure (one with no check of its own) doesn't
    put a check in a window: its request moves up above the claim.
    What polls is the callee's own entry check.
  - A conditional after the claim needs its own check only if some
    path through it reaches no later call.

  The rule stays "no call in a window": a leaf call is harmless today,
  but a callee can stop being a leaf.

  The window test (tests/unit/rt-window.ss) compiles a copy of this
  file in memory with window-debug? set to #t. Then marker writes set
  in-window? around each window, and a timer handler that fires at
  every check counts the fires that see it set. The first marker is
  set just before the second read of code, the third right after the
  call returns, before the update's read. The markers are bare set!s
  under the constant, never calls. They sit outside the windows, so
  the test can only report too much, never miss a check on a path it
  runs. A path it never runs goes unseen: M12's CAS failure arm
  will need the test to drive it, or a trace. The test's first
  section has one thread, so it never runs the inner else arm of the
  entry (another thread got it first) nor the update's else arm
  (someone changed code). Its second section (D312) runs both, in
  practice: its threads share thunks under the real scheduler. The
  race test in tests/unit/rt-preempt.ss runs the first too.
  |#

  ;; #t only in the window test's copy. Keep it #f: cp0 folds the
  ;; markers away, so they cost nothing.
  (define window-debug? #f)

  ;; #t while force-thunk is in a window. Written only when
  ;; window-debug?.
  (define in-window? #f)

  ;; For the window test. Always #f in production.
  (define (window-open?) in-window?)

  ;; Forces thunk t: its value, in WHNF.
  (define (force-thunk t)
    (let ([code (thunk-code t)])
      (cond
        [(procedure? code)
         (when window-debug? (set! in-window? #t))
         ;; Read code again: this arm's interrupt check sits above it.
         ;; See Note [No interrupt check in the windows].
         (let ([code (thunk-code t)])
           (cond
             [(procedure? code)
              ;; Claim.
              (thunk-code-set! t the-blackhole)
              (let ([fv1 (thunk-s1 t)])
                ;; Link.
                (thunk-s1-set! t head)
                (set! head t)
                (when window-debug? (set! in-window? #f))
                (let ([v (code t fv1)])
                  (when window-debug? (set! in-window? #t))
                  ;; Update. Test the state before the writes: still our
                  ;; blackhole, then pop, store the value, clear code.
                  ;; The pop is by link (head := s1), not head := head's
                  ;; link: a raise caught inside an outer thunk is
                  ;; healed at the outer thunk's update. Anything else:
                  ;; update-slow, which writes nothing here.
                  (if (eq? (thunk-code t) the-blackhole)
                      (begin
                        (set! head (thunk-s1 t))
                        (thunk-s1-set! t v)
                        (thunk-code-set! t #f)
                        (when window-debug? (set! in-window? #f))
                        v)
                      (begin
                        (when window-debug? (set! in-window? #f))
                        (update-slow t v)))))]
             ;; Another thread got it first.
             [else
              (when window-debug? (set! in-window? #f))
              (force-thunk t)]))]
        [(not code) (thunk-s1 t)]
        [else (force-slow t)])))

  ;; t's code was neither a procedure nor #f. It is read again in a
  ;; window: see Note [Blackholes and waiters].
  (define (force-slow t)
    (let ([n (disable-interrupts)])
      (let ([code (thunk-code t)])
        (cond
          [(procedure? code) (enable-interrupts) (force-thunk t)]
          [(not code) (enable-interrupts) (thunk-s1 t)]
          [(and (blackhole? code) (or (eq? code the-blackhole) (orphan? code)))
           (enable-interrupts)
           (raise-non-termination)]
          [(blackhole? code)
           (let ([q (make-blackhole-waiters code #f)])
             (thunk-code-set! t q)
             (wait! t q n))]
          [(and (blackhole-waiters? code)
                (let ([bh (blackhole-waiters-blackhole code)])
                  (or (eq? bh the-blackhole) (orphan? bh))))
           (enable-interrupts)
           (raise-non-termination)]
          [(blackhole-waiters? code) (wait! t code n)]
          [(frozen? code) (force-frozen t code n)]
          ;; Another thread runs it: wait for its record to retire
          ;; (D122). Its owner itself, or a dead owner: <<loop>>.
          [(resumed? code)
           (let ([o (resumed-owner code)])
             (if (or (eq? o (current-thread)) (dead-thread? o))
                 (begin
                   (enable-interrupts)
                   (raise-non-termination))
                 (wait! t (frozen-waiters (resumed-rec code)) n)))]
          [else
           (enable-interrupts)
           (error 'force-thunk "unsupported thunk state" code)]))))

  ;; Does nobody own bh any more? Its owner is #f (claimed with no
  ;; thread current), finished or died.
  (define (orphan? bh)
    (let ([o (blackhole-owner bh)])
      (or (not o) (dead-thread? o))))

  ;; Is thread o finished or died?
  (define (dead-thread? o)
    (let ([s (thread-status o)])
      (or (= s status-finished) (= s status-died))))

  ;; Queues the current thread on q and blocks it, then forces t again.
  ;; n is the disable count force-slow's window got: it must be 1.
  (define (wait! t q n)
    (let ([me (current-thread)])
      (unless (and me (= n 1))
        (all-interrupts-on!)
        (error 'force-thunk
               (if me
                   "can't block on a blackhole inside a window"
                   "can't block on a blackhole with no current thread")))
      (let ([w (make-blackhole-waiter me q (blackhole-waiters-head q))])
        (blackhole-waiters-head-set! q w)
        (block-hook w (blackhole-owner (blackhole-waiters-blackhole q)))))
    (force-thunk t))

  ;; The update when code was not our blackhole after t ran: someone
  ;; changed it. Reads code again in its own window and does the
  ;; writes there. By code:
  ;; - our blackhole: the writes. It can't change back, but the arm
  ;;   costs nothing;
  ;; - a waiters record that holds it: the writes, then wake the
  ;;   waiters, in the window. A wake after the enable could be lost:
  ;;   a delivery at the enable's check comes first, and the waiters
  ;;   wait for ever;
  ;; - a resumed record of ours: the writes (the pop goes to the
  ;;   resumer's head, which resume! put in s1), then
  ;;   update-resumed!: it does not return here;
  ;; - anything else: a Chez error. Nothing is written.
  (define (update-slow t v)
    (disable-interrupts)
    (let ([code (thunk-code t)])
      (cond
        [(eq? code the-blackhole)
         (write-update! t v)
         (enable-interrupts)
         v]
        [(and (blackhole-waiters? code)
              (eq? (blackhole-waiters-blackhole code) the-blackhole))
         (write-update! t v)
         (wake-thunk-waiters! code)
         (enable-interrupts)
         v]
        [(and (resumed? code) (eq? (resumed-owner code) (current-thread)))
         (write-update! t v)
         (update-resumed! code v)]
        [else
         (all-interrupts-on!)
         (error 'update-slow "unsupported thunk state at update" code)])))

  ;; The update's writes, as force-thunk does them: pop by link, store
  ;; the value, clear code. x, not t: the window test finds
  ;; force-thunk's writes by their text.
  (define (write-update! x v)
    (set! head (thunk-s1 x))
    (thunk-s1-set! x v)
    (thunk-code-set! x #f))

  ;; Wakes the live waiters of q, newest first, and empties it. The
  ;; walk is one window. For the update, control's re-raise update and
  ;; S02's freeze.
  (define (wake-thunk-waiters! q)
    (disable-interrupts)
    (let loop ([w (blackhole-waiters-head q)])
      (when w
        (let ([thread (blackhole-waiter-thread w)]
              [next (blackhole-waiter-next w)])
          (blackhole-waiter-next-set! w #f)
          (when (and thread (eq? (thread-blocked-on thread) w))
            (wake-hook thread 0))
          (loop next))))
    (blackhole-waiters-head-set! q #f)
    (enable-interrupts))

  ;; GHC's removeFromQueues for BlockedOnBlackHole, for throwTo. If t
  ;; waits on a thunk (a live waiter), unlinks it and gives #t: t
  ;; stays blocked, and the caller wakes it. Else #f. Call it with
  ;; interrupts off. See Note [Removing a blocked thread] in (vhc
  ;; runtime sched).
  (define (remove-from-blackhole-queue! t)
    (let ([w (thread-blocked-on t)])
      (if (and (blackhole-waiter? w) (eq? (blackhole-waiter-thread w) t))
          (let ([q (blackhole-waiter-waiters w)])
            (let loop ([prev #f] [p (blackhole-waiters-head q)])
              (cond
                [(not p) (void)]
                [(eq? p w)
                 (if prev
                     (blackhole-waiter-next-set! prev (blackhole-waiter-next w))
                     (blackhole-waiters-head-set! q (blackhole-waiter-next w)))]
                [else (loop p (blackhole-waiter-next p))]))
            (blackhole-waiter-next-set! w #f)
            (blackhole-waiter-thread-set! w #f)
            #t)
          #f)))

  ;;; Freezing

  #| Note [Freezing]

  An async exception (sched's deliver-pending!) freezes the thunks
  the thread was evaluating down to the handler: GHC's raiseAsync
  turns each update frame into an AP_STACK (rts/RaiseAsync.c). Ours:
  deliver-pending! takes the thread's continuation K with call/cc,
  and freeze-update-list! gives every thunk from the head down to the
  frame's head (stop) one shared frozen record. One record for the
  whole run, not one per thunk: K holds all their frames (D278 (3)).

  - code := the record. s1 stays: it is the link, and the resumer
    walks it. The slots stay too: the code cleared them at entry, and
    K holds the locals.
  - code was the thread's blackhole, or a waiters record that holds
    it: then the waiters are woken, in the same window. They force
    again and find the record.
  - code is a resumed record of ours: the run rule, below.
  - Anything else on the list is an invariant break: a Chez error,
    with interrupts on. So is a #f before stop.
  - Nothing on the list (head = stop): no record. K is dropped, as
    GHC drops a stack with no update frame.

  The fields: resume goes on in K, at disable count 1 (sched's Note
  [Delivery]). dhead is the top thunk, stop the link under the last
  one. running is #f, the thread that resumed the record, or
  'retired. waiters is #f until the resume, then the queue of the
  threads that wait for the record to retire (Note [Resuming]).
  segments holds the frames pushed inside the run, as segments: one
  per delivery, top first. A segment is a pair (metacont . frames):
  the prompt frames above the delivery's target frame (D300) and the
  mask frames above it (D302), both top first, in that delivery's
  counts. Every record of one delivery gets the same segment: the
  resume keeps only the frames of its run (by head). A restart's
  segment has the catch# and mask frames above the atomically frame
  pushed inside the run (D303); a delivery's has no catch# frame
  (D290 (6): a delivery never freezes past a catch#).

  The run rule (D278 (3)). The walk meets a thunk y that this thread
  resumed (its code is a resumed record rr of ours): the thread was
  killed inside the resumed region. K holds y's frames and the ones
  above, but not the frames under y: the resumer's own, from before
  the resume. Those live only in rr's kf. So:
  - the run ends at y. y and the old record's outer thunks (rr's
    outer down to the old stop) join it: code := rec. y's s1 :=
    outer (it was the resumer's head), and rec's stop := the old
    stop. The old record's segments, cut to the frames of the outer
    thunks, go under rec's own: those frames were never put on this
    thread, and they are in the old thread's counts. GHC keeps them
    in the outer AP_STACK. The old record retires: its waiters wake
    and find rec;
  - the walk goes on at y's old link (the resumer's head) with a new
    record. Its resume forces y, then gives the value to kf. The
    enable and disable around the force keep the count rule:
    force-thunk may block (count 1 at block!), and kf wants count 1.
  So one delivery can make several records. freeze-update-list!
  gives the top one. GHC needs no such rule: there each update frame
  becomes its own AP_STACK.
  |#

  #| Note [Resuming]

  Forcing a frozen thunk t resumes its record rec, if no thread runs
  it (resume!). This is GHC's stg_AP_STACK (rts/Apply.cmm): blackhole
  the AP_STACK, push an update frame, copy the saved frames back and
  go on. Ours, in force-slow's window (count 1):
  - kf := the forcer's continuation (call/cc). It takes t's value.
  - rec's running := me, its waiters := a new queue with my
    blackhole.
  - The thunks of the run above t (rec's dhead along s1 down to t)
    get my blackhole: I evaluate them now (D122). Their links stay.
  - t's code := a resumed record (kf, me, rec, outer = t's old
    link). t's s1 := my head, head := rec's dhead.
  - Call rec's resume: K goes on, in my thread, where the delivery
    was. Its frames read the current thread, not the one K was taken
    in (D278 (2)).
  - Before the resume, in the same window, the prompt and mask frames
    pushed inside the part of the run that runs again come back on
    me as copies (splice-frozen-run!): the frames whose head is a
    thunk from rec's dhead down to t. GHC copies them back with the
    stack. The copies are placed by counts, as a control0# resume's
    (thread's splice helpers), one segment at a time, the bottom one
    first. Heads and masks stay: the thunks are
    on my list now, and the region runs at my mask. A mask frame's
    exit then writes its saved state on me (D278 (5): GHC replays
    the mask frames). A restart's catch# frames come back as copies
    too: their landing pops the top frame, the copy, to its outer,
    the resumer's list (D300, D303). Ported from spike S10 part 2
    (spikes/s10-cont/cont.ss, frozen-splice!).

  t's update (update-slow's resumed arm) does the writes, then
  update-resumed!:
  - outer is rec's stop: no thunk of the run is left. rec retires,
    and kf gets the value.
  - Else the outer thunks get a fresh record (refreeze!). Its resume
    is "go on here", taken with call/cc in the update. It keeps rec's
    stop, and the frames of rec's segments whose head is still in its
    run. Then rec retires, and kf gets the value. A
    later forcer of an outer thunk resumes the fresh record: t's
    update then returns the value into the outer thunk's code, in
    that forcer's thread. No work is done twice (D57). Without the
    fresh record a resume would run K again, from the delivery, and
    redo t's work.

  While a thread runs rec (running is a thread):
  - Another thread that forces t (resumed) or an outer thunk (frozen
    with rec) waits on rec's queue, status 2, as on a blackhole. Both
    wait for the same event, the retire, so one queue serves both.
    The newest waiter wakes first, as for a blackhole. In GHC the
    forcer enters the outer AP_STACK, which enters the inner thunk:
    that is the runner's BLACKHOLE, so it blocks there until the
    runner updates it. The same result; only the queue differs.
  - The runner itself forcing them, or anyone once the runner is
    dead: <<loop>> (NonTermination, the orphan rule of Note
    [Blackholes and waiters]).
  - An inner thunk has the runner's blackhole: the usual rules.

  A record retires (retire-record!: running := 'retired) when its
  run is over: at the update of the resumed thunk, at a delivery
  inside the region (the run rule, Note [Freezing]), or at a re-raise
  through the resumed thunk (control's re-raise update). Every thunk
  of the run gets a new code in the same window. So no code ever
  holds a retired record: if one does, a Chez error. The waiters
  wake and force again. They find the value, a fresh record, or the
  re-raise code.

  The count: resume! calls resume at count 1. kf and k2 are called
  at count 1 too, and their continuations enable once.

  The forms are ported from spike S10 (spikes/s10-resume/patches.ss:
  resume!, update-resumed!, refreeze!, s10-retire!, the freeze).
  |#

  ;; The frozen state of a run of thunks. See Note [Freezing].
  (define-record-type frozen
    (fields resume dhead (mutable stop) (mutable running) (mutable waiters)
            (mutable segments))
    (nongenerative vhc:frozen-2)
    (sealed #t))

  ;; The code of a frozen thunk that a thread resumed. kf is the
  ;; forcer's continuation (it takes the value), owner the forcer, rec
  ;; the record it runs, outer the thunk's old link. See Note
  ;; [Resuming].
  (define-record-type resumed
    (fields kf owner rec outer)
    (nongenerative vhc:resumed)
    (sealed #t))

  ;; Freezes the update list from head down to stop: one record per
  ;; run (the run rule, Note [Freezing]). The top run's resume is
  ;; resume. Every record gets one segment of metacont and frames.
  ;; Gives the top record, or #f when head is stop. Count 1
  ;; (interrupts off). The caller moves the head.
  (define (freeze-update-list! head stop resume metacont frames)
    (let run ([x head] [resume resume] [top #f])
      (if (eq? x stop)
          top
          (let ([rec (make-frozen resume x stop #f #f (segment metacont frames))])
            (let walk ([y x])
              (cond
                [(eq? y stop) (or top rec)]
                [(not y)
                 (all-interrupts-on!)
                 (error 'freeze-update-list!
                        "update list does not reach the frame's head" stop)]
                [else
                 (let ([code (thunk-code y)]
                       [next (thunk-s1 y)])
                   (cond
                     [(eq? code the-blackhole)
                      (thunk-code-set! y rec)
                      (walk next)]
                     [(and (blackhole-waiters? code)
                           (eq? (blackhole-waiters-blackhole code) the-blackhole))
                      (thunk-code-set! y rec)
                      (wake-thunk-waiters! code)
                      (walk next)]
                     [(and (resumed? code) (eq? (resumed-owner code) (current-thread)))
                      ;; The run rule. next is y's old link: the
                      ;; resumer's head.
                      (let ([old (resumed-rec code)]
                            [kf (resumed-kf code)])
                        (thunk-code-set! y rec)
                        (recode-run! (resumed-outer code) (frozen-stop old) rec)
                        ;; The old record's frames of the outer thunks
                        ;; join rec, under this delivery's.
                        (let ([outer-run (run-thunks (resumed-outer code)
                                                     (frozen-stop old))])
                          (frozen-segments-set!
                           rec (append (frozen-segments rec)
                                       (segments-in-run (frozen-segments old)
                                                        outer-run))))
                        (thunk-s1-set! y (resumed-outer code))
                        (frozen-stop-set! rec (frozen-stop old))
                        (retire-record! old)
                        (run next
                             (lambda ()
                               (enable-interrupts)
                               (let ([v (force-thunk y)])
                                 (disable-interrupts)
                                 (kf v)))
                             (or top rec)))]
                     [else
                      (all-interrupts-on!)
                      (error 'freeze-update-list! "unsupported thunk state at freeze"
                             code)]))]))))))

  ;; Sets code := c on the thunks from x along s1 down to stop. Count
  ;; 1. A #f before stop is an invariant break.
  (define (recode-run! x stop c)
    (let loop ([x x])
      (unless (eq? x stop)
        (unless x
          (all-interrupts-on!)
          (error 'force-thunk "a frozen run ends before its stop" stop))
        (let ([next (thunk-s1 x)])
          (thunk-code-set! x c)
          (loop next)))))

  ;; Forcing frozen t of record rec, in force-slow's window (count
  ;; n). See Note [Resuming].
  (define (force-frozen t rec n)
    (let ([r (frozen-running rec)])
      (cond
        [(not r) (resume! t rec n)]
        [(eq? r 'retired)
         (all-interrupts-on!)
         (error 'force-thunk "frozen with a retired record" t)]
        [(or (eq? r (current-thread)) (dead-thread? r))
         (enable-interrupts)
         (raise-non-termination)]
        [else (wait! t (frozen-waiters rec) n)])))

  ;; Resumes frozen t of record rec, which no thread runs. n is
  ;; force-slow's count: it must be 1. Gives t's value, interrupts on.
  ;; GHC's stg_AP_STACK (rts/Apply.cmm). See Note [Resuming].
  (define (resume! t rec n)
    (let ([me (current-thread)])
      (unless (and me (= n 1))
        (all-interrupts-on!)
        (error 'force-thunk
               (if me
                   "can't resume a frozen thunk inside a window"
                   "can't resume a frozen thunk with no current thread")))
      (let ([v (call/cc
                (lambda (kf)
                  (frozen-running-set! rec me)
                  (frozen-waiters-set! rec (make-blackhole-waiters the-blackhole #f))
                  ;; The thunks above t are mine now (D122).
                  (recode-run! (frozen-dhead rec) t the-blackhole)
                  ;; Read the old link and the run before the relink.
                  (let* ([outer (thunk-s1 t)]
                         [run (run-thunks (frozen-dhead rec) outer)])
                    (thunk-code-set! t (make-resumed kf me rec outer))
                    (thunk-s1-set! t head)
                    (set! head (frozen-dhead rec))
                    (splice-frozen-run! rec me run))
                  ((frozen-resume rec))))])
        (enable-interrupts)
        v)))

  ;; The thunks from x along s1 down to stop, stop not included. A #f
  ;; before stop ends the list: the callers' walks check that. Count
  ;; 1.
  (define (run-thunks x stop)
    (if (or (eq? x stop) (not x))
        '()
        (cons x (run-thunks (thunk-s1 x) stop))))

  ;; The frames of frames (top first) whose head (head-of) is in run.
  (define (frames-in-run frames run head-of)
    (filter (lambda (f) (and (memq (head-of f) run) #t)) frames))

;; A record's frames are segments, top first: one per delivery, a
  ;; pair (metacont . frames), each in its own counts. The run rule
  ;; puts the old record's segment under the new one (Note
  ;; [Freezing]). No segment for no frame.
  (define (segment metacont frames)
    (if (and (null? metacont) (null? frames)) '() (list (cons metacont frames))))

  ;; All the prompt frames, and all the handler frames (mask frames;
  ;; a restart's catch# frames), of rec's segments, top first. For
  ;; the tests.
  (define (frozen-metacont rec) (apply append (map car (frozen-segments rec))))
  (define (frozen-frames rec) (apply append (map cdr (frozen-segments rec))))

  ;; The segments with only their frames whose head is in run. Empty
  ;; segments go.
  (define (segments-in-run segs run)
    (fold-right (lambda (seg acc)
                  (append (segment (frames-in-run (car seg) run prompt-frame-head)
                                   (frames-in-run (cdr seg) run handler-frame-head))
                          acc))
                '() segs))

  ;; resume!'s splice, in its window (count 1), before the resume: the
  ;; prompt and mask frames of rec whose head is in run, and a
  ;; restart's catch# frames, come back on me as copies. One segment
  ;; at a time, the bottom one first: each is placed by its own
  ;; counts. See Note [Resuming].
  (define (splice-frozen-run! rec me run)
    (for-each (lambda (seg) (splice-segment! me (car seg) (cdr seg)))
              (reverse (segments-in-run (frozen-segments rec) run))))

  ;; Copies of pfs and hfs (one segment, top first, not both empty) on
  ;; me, re-based by counts. base-m and base-h are the metacont depth
  ;; and the handler count under the lowest frame at the freeze; dm
  ;; and dh move them to me's. Heads and masks stay. The spike's
  ;; frozen-splice! (spikes/s10-cont/cont.ss).
  (define (splice-segment! me pfs hfs)
    (let-values ([(base-m base-h)
                  (if (pair? pfs)
                      (let ([low (car (last-pair pfs))])
                        (values (- (prompt-frame-mdepth low) 1)
                                (- (prompt-frame-hdepth low)
                                   (length (filter (lambda (f)
                                                     (< (handler-frame-depth f)
                                                        (prompt-frame-mdepth low)))
                                                   hfs)))))
                      (values (handler-frame-depth (car (last-pair hfs))) 0))])
      (let ([dm (- (metacont-depth me) base-m)]
            [dh (- (length (thread-handlers me)) base-h)])
        (splice-handler-frames! me hfs (map handler-frame-head hfs)
                                (map handler-frame-mask hfs) dm)
        (splice-prompt-frames! me pfs (map prompt-frame-head pfs)
                               (map prompt-frame-mask pfs) (thread-trec me) dh dm))))

  ;; The update of resumed rr, after its writes. Count 1. Does not
  ;; return here: kf gets v, or, after a re-freeze, a later resumer of
  ;; the outer thunks goes on with v. See Note [Resuming].
  (define (update-resumed! rr v)
    (let ([rec (resumed-rec rr)]
          [outer (resumed-outer rr)])
      (if (eq? outer (frozen-stop rec))
          (begin
            (retire-record! rec)
            ((resumed-kf rr) v))
          (let ([r (call/cc
                    (lambda (k2)
                      (refreeze! outer rec (lambda () (k2 'resume)))
                      'first))])
            (if (eq? r 'first)
                (begin
                  (retire-record! rec)
                  ((resumed-kf rr) v))
                (begin
                  (enable-interrupts)
                  v))))))

  ;; The thunks from outer down to rec's stop get a fresh record that
  ;; goes on with resume. It keeps rec's stop, and the frames of rec
  ;; whose head is still in the run. The splice filters again, but we
  ;; must keep them: for a restart this is the only path that keeps an
  ;; outer thunk's catch#. Count 1.
  (define (refreeze! outer rec resume)
    (let* ([stop (frozen-stop rec)]
           [segs (segments-in-run (frozen-segments rec) (run-thunks outer stop))])
      (recode-run! outer stop (make-frozen resume outer stop #f #f segs))))

  ;; rec's run is over: no thunk has it as code any more. Its waiters
  ;; wake and force again. Interrupts off. For the update, the run
  ;; rule and control's re-raise update.
  (define (retire-record! rec)
    (frozen-running-set! rec 'retired)
    (let ([q (frozen-waiters rec)])
      (when q (wake-thunk-waiters! q))))

  ;; The number of waiters in q, stale ones too. For the tests.
  (define (blackhole-waiters-length q)
    (let loop ([w (blackhole-waiters-head q)] [n 0])
      (if w (loop (blackhole-waiter-next w) (+ n 1)) n)))

  ;; v in WHNF. Named whnf, not force: Chez's force would clash in
  ;; every library that imports (chezscheme).
  (define (whnf v) (if (thunk? v) (force-thunk v) v))

  ;; 'unevaluated, 'evaluating, 'evaluated, 'frozen or 'resumed.
  ;; Raises on anything else. Symbols, not a type: it is a helper for
  ;; debugging and tests.
  (define (thunk-state t)
    (let ([code (thunk-code t)])
      (cond
        [(procedure? code) 'unevaluated]
        [(or (blackhole? code) (blackhole-waiters? code)) 'evaluating]
        [(not code) 'evaluated]
        [(frozen? code) 'frozen]
        [(resumed? code) 'resumed]
        [else (error 'thunk-state "unsupported thunk state" code)]))))
