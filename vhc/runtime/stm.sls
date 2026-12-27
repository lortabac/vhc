;;; The STM primops: TVar#, atomically#, retry#, catchRetry#,
;;; catchSTM# (spec §8.3, §8.6, docs/runtime.md). One procedure per
;;; primop, named by Note [Primop names] in (vhc backend names):
;;; atomically# is prim:atomically^.
;;;
;;; A port of GHC 9.14.1's STM with STM_UNIPROC (rts/STM.c): a
;;; transaction keeps a log, a chain of trec levels (Note [The log]).
;;; Nothing reaches a TVar before the commit. The commit validates
;;; the log and writes it in one interrupt window: that window is the
;;; global lock of §8.6. An invalid transaction runs again.
;;;
;;; A retry# that reaches atomically# in a valid transaction blocks
;;; the thread until a commit changes a TVar it read (Note [The
;;; wait]).
;;;
;;; A thread switched in inside a transaction validates it, and an
;;; invalid one runs again (validate-in-flight!, Note [In-flight
;;; validation] in (vhc runtime sched)). An async exception aborts the
;;; transaction (abort-transaction!, Note [Delivery] there).
;;;
;;; The thread's trec field holds the innermost trec level, or #f.
;;; See Note [STM frames] for the landings.
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - call/1cc, as catch# (control.sls);
;;; - a value that is a thrown record, the retry marker, the re-run
;;;   marker or any Haskell value (r in the landings): the record
;;;   tests tell them apart;
;;; - a handler-frame whose handler is an STM tag, not a function
;;;   (Note [STM frames]);
;;; - a value that is an entry, a trec or #f (the lookups);
;;; - a wake value that is the private stm-woken marker or a whole
;;;   transaction's result (Note [The wait]);
;;; - a watch node that is a pair (thread . trec), not a record: one
;;;   per wait, shared by all its queues;
;;; - work at load: it gives sched remove-from-tvar-queues!,
;;;   validate-in-flight! and abort-transaction!;
;;; - the primops have no comment each when primops.txt says it all;
;;; - names with `:` and `^` (Note [Primop names] in (vhc backend
;;;   names)).
;;; The source is the same in both variants.
(library (vhc runtime stm)
  (export prim:atomically^ prim:retry^ prim:catchRetry^ prim:catchSTM^
          prim:newTVar^ prim:readTVar^ prim:readTVarIO^ prim:writeTVar^
          ;; For sched's hook and the tests
          remove-from-tvar-queues!
          ;; For the tests
          tvar-watcher-count)
  (import (chezscheme)
          (vhc runtime exception)
          (vhc runtime thunk)
          (vhc runtime thread)
          (vhc runtime apply)
          (vhc runtime control)
          (only (vhc runtime sched) block! wake! set-stm-remove-hook!
                set-stm-switch-in-hook! set-stm-abort-hook! restart-transaction!))

  ;;; Records

  ;; A TVar#: the committed value, and the watch queue: the nodes of
  ;; the threads waiting for it to change, newest first, '() for none
  ;; (Note [The wait]).
  (define-record-type tvar
    (fields (mutable value) (mutable watchers))
    (nongenerative vhc:tvar-2)
    (sealed #t))

  ;; One level of a transaction (GHC's TRec header). parent: the
  ;; enclosing level, #f at the top. entries: this level's entries,
  ;; newest first. condemned?: a merge found two entries that start
  ;; from different values (GHC's TREC_CONDEMNED). See Note [The log].
  (define-record-type trec
    (fields parent (mutable entries) (mutable condemned?))
    (nongenerative vhc:trec-3)
    (sealed #t))

  ;; One TVar in one level (GHC's TRecEntry): the value seen first
  ;; (expected) and the value now (new). An update when new is not
  ;; eq? to expected.
  (define-record-type entry
    (fields tvar expected (mutable new))
    (nongenerative vhc:trec-entry)
    (sealed #t))

  ;; The retry marker's type. Private, so no Haskell value is eq? to
  ;; the marker.
  (define-record-type retried
    (nongenerative vhc:retried)
    (sealed #t))

  ;; What a retry escape passes to its landing.
  (define retry-mark (make-retried))

  ;; The wake marker's type. Private, as retried.
  (define-record-type stm-wake
    (nongenerative vhc:stm-wake)
    (sealed #t))

  ;; What a commit passes to wake! (Note [The wait]).
  (define stm-woken (make-stm-wake))

  #| Note [STM frames]

  atomically#, catchRetry# and catchSTM# each push a handler-frame on
  the thread's handlers, with a tag in the handler slot
  (atomically-frame-tag, catch-retry-frame-tag, catch-stm-frame-tag
  in (vhc runtime exception)). These are GHC's ATOMICALLY_FRAME,
  CATCH_RETRY_FRAME and CATCH_STM_FRAME. Each landing closes over
  what it needs (the trec level, head, mask, catchSTM#'s handler),
  so the frame is only the escape and the tag (D285). catchRetry#
  and catchSTM# open a trec level, set inside the call/1cc lambda,
  just before the push (Note [The log]). The trec store and the push
  are one window that also reads the thread (D300 (6)). In a
  resumer (a delivery froze a thunk just before the push) the push
  goes on the resumer, but the closed-over head, mask and parent
  level are still the old thread's: STM primops from unsafePerformIO
  code are unsupported (Note [Delivery] in (vhc runtime sched)).

  - Every landing pops to its frame's outer and cuts the
    metacontinuation to its depth (pop-to-frame!, D300). The frame
    is the thrown's, or the top one on a normal return. A retry
    escapes past catchSTM# frames, so for a retry it is the first
    frame that is not one (stm-landing-frame).

  - Exceptions take the one funnel (raise-haskell-exception). It
    does not write the mask at an STM frame: GHC's stg_raisezh only
    touches the mask at a CATCH_FRAME.
  - Retry is not an exception (GHC's findRetryFrameHelper). retry#
    walks handlers to the innermost catchRetry# or atomically# frame
    and calls its escape with the retry marker. It passes catchSTM#
    frames: their landings don't run. The landing that gets the retry
    aborts their levels first (unwind-to!), as findRetryFrameHelper
    does. A plain catch# frame on the way (an IO catch# through
    unsafeIOToSTM) is a Chez error: GHC asserts there is none.
  - Every landing turns interrupts off first, then pops its frame,
    and does its trec work in that window. The window makes the
    commit atomic. A raise and run 2's resume (below) escape at count
    1 (their window goes on into the landing); a retry, the restart's
    marker and a normal return come at 0. The landing's first form,
    take-landing-window! ((vhc runtime exception)), leaves the count
    at exactly 1 either way. A delivery never lands here: it passes
    the STM frames. The timer,
    yield# and a blocking primop through unsafeIOToSTM switch inside
    a transaction. After yield# and a slice's end the transaction is
    validated, and an invalid one runs again (Note [In-flight
    validation] in (vhc runtime sched)).
  - An async exception aborts the transaction (D290, Note [Delivery]
    in (vhc runtime sched)): it goes to the first frame that is not
    an STM frame, so no STM landing sees it. sched's deliver-pending!
    calls abort-transaction! (through its abort hook) for the STM
    frames it passes: past the atomically# frame the trec is dropped;
    else, for a catch# inside the transaction, the passed levels are
    aborted. A thunk whose code called atomically# is frozen with a
    resume that calls the atomically# escape with the re-run marker
    (GHC's stg_atomically closure, #5866). The abort counts one
    level per frame, so no interrupt check may sit between a
    primop's trec store and its frame push. None does: both are in
    the push's window.
  - atomically# pushes the atomically frame. Only one of the escape
    or the normal return ever lands. The landing:
    - the re-run marker (stm-rerun-mark), sent by sched's
      restart-transaction! in this thread, or by run 2's resume of a
      delivery in a resumer (another thread, or this one later):
      tested first. It runs atomically# again and nothing else. It
      reads nothing the landing closed over (tr, head, mask):
      the restart already cleared the trec, popped the handlers, cut
      the head and wrote the mask, and in a resumer they are the
      resumer's, set by resume!. So it is right in any thread (GHC's
      stg_atomically closure, #5866);
    - normal return: validate. Valid: write the updates and clear the
      trec (GHC's stmCommitTransaction). Invalid: clear the trec and
      run the transaction again by a tail call (stg_atomically_frame's
      return). The re-run runs in constant stack;
    - an exception: validate first (stg_raisezh at an
      ATOMICALLY_FRAME, Note [STM Validation] (A) in GHC). Valid: drop
      the trec and raise it again, with the same message, to the next
      frame out. The head and the mask are left alone: the outer
      frame's landing does the re-raise update from the raise point
      and sets its own mask. The clear and the re-raise are one
      window, so no async exception comes between them. Invalid: the
      exception may come from values that never were consistent, so
      run the transaction again. Before that, the thunks above the
      frame's head get the re-raise update, the head is cut back and
      the mask put back to the one at the push. GHC does the same:
      raiseExceptionHelper updates the thunks before stg_raisezh
      looks at the frame. The walk and the head cut stay in the
      landing's window (re-raise-update-in-window!), so no switch or
      delivery lands between two thunks of the walk. Between the
      window and restore-mask! the mask is the raise point's (the
      funnel writes none at an STM frame). restore-mask! then writes
      the push's mask, and at 0 that may deliver a pending exception,
      to the frame outside: GHC's async exception at the start of the
      re-run;
    - a retry: abort the catchSTM# levels the retry passed, clear the
      trec, then wait (Note [The wait]). The wait validates first, as
      GHC's stmWait: invalid, the transaction runs again.
  - A nested atomically# raises NestedAtomically by name, as
    stg_atomicallyzh does.
  - catchRetry# (orElse) pushes the catchRetry frame. The landing:
    - normal return: merge the level into the parent;
    - a retry: abort the level (its reads go to the parent), then
      call alt in tail position, in the parent level. So a retry in
      alt goes to the next frame out, and orElse loops run in
      constant stack. GHC keeps the frame with running_alt_code = 1
      and runs alt in a new level; the parent ends with the same
      entries;
    - an exception: abort the level and raise it again in the window,
      as atomically# does. GHC's raiseExceptionHelper aborts the
      nested trec at a CATCH_RETRY_FRAME and walks on without landing:
      the result is the same. The head and the mask are left to the
      outer landing.
  - catchSTM#:
    - normal return: merge the level into the parent;
    - an exception: abort the level (its reads go to the parent), set
      the trec to the parent, then land like catch#: the re-raise
      update and the head cut, still in the landing's window (a
      switch or a delivery mid-walk would freeze thunks that have the
      raise code). But the handler is not masked: GHC's
      CATCH_STM_FRAME branch leaves the mask alone. After the window
      restore-mask! puts back the mask at the push (it differs when a
      mask primop inside unsafeIOToSTM raised), as Note [Mask frames]
      in control.sls asks of every writer. Always, not only when it
      differs: at 0 a pending async exception is delivered there and
      aborts the transaction before the handler runs (GHC's
      raiseAsync does not stop at a CATCH_STM_FRAME). GHC's handler
      runs masked when the mask differed: its raise skips the unmask
      frame and CATCH_STM_FRAME leaves the mask (§11, D285). The
      handler runs in the parent level, in tail position.
  - A retry landing checks that the update-list head is the one at
    the push. A retry from inside a thunk under evaluation is a Chez
    error (unsupported). GHC doesn't expect update frames on that
    path either, and normal code can't get there.
  - The mask after a retry is the one at the catchRetry# or
    atomically# push (back-to!), as Note [Mask frames] asks. GHC's
    findRetryFrameHelper skips the mask frames without applying them,
    so a retry from inside mask_ (through unsafeIOToSTM) leaves GHC's
    thread masked, even after atomically returns. Ours is unmasked
    again. Only reachable through unsafeIOToSTM.
  - An IO catch# (through unsafeIOToSTM) inside a transaction that
    catches an exception from inside a nested catchRetry#: the
    catchRetry# landing has run already, so its level is aborted and
    its frame is gone. A later retry# finds the right frame.
  - catchRetry#, catchSTM#, readTVar# and writeTVar# outside
    atomically# are a Chez error. retry# outside raises
    BlockedIndefinitelyOnSTM. Types forbid all of them.
  - A Chez error or a panic inside atomically# is a plain Scheme
    raise: no landing runs. The tool rule (reset-haskell-state!) drops
    the trec. Nothing was written to the TVars. GHC would abort the
    process.
  |#

  #| Note [The log]

  A port of GHC 9.14.1's rts/STM.c, STM_UNIPROC (one capability, no
  TVar locks, no read phase). The thread's trec is the innermost
  level. atomically# makes the top level; catchRetry# and catchSTM#
  each open a level whose parent is the current one. A level is a
  list of entries (tvar, expected, new), at most one per TVar.

  - readTVar# (stmReadTVar): an entry in the current level gives its
    new value. An entry in an outer level is copied into the current
    level, with its expected and new values. With no entry, the
    TVar's value v is read and (tvar v v) added.
  - writeTVar# (stmWriteTVar): sets new in the current level's entry.
    An entry in an outer level gives the expected value of the new
    entry; with none it is the TVar's value.
  - Never a fresh read entry in an inner level when an outer level
    has one (GHC #7493, Note in merge_read_into). So an inner entry is
    always the newest, and a merge can write its new value over the
    parent's, even when it writes back the original value.
  - A level that returns normally is merged into its parent
    (merge_update_into, every entry): the new value goes into the
    parent's entry, or a new one. Two entries with different
    expected values condemn the parent. GHC validates the nested
    level first (stmCommitNestedTransaction); with one capability the
    top-level commit decides, so we don't (§11). A condemned level
    condemns its parent when it merges, so the top level sees it.
    GHC re-runs at the failed level instead; the end result is the
    same.
  - A level that ends by a retry or an exception is aborted
    (stmAbortTransaction): its writes go, its reads are merged into
    the parent (merge_read_into). An entry for the TVar anywhere up
    the chain is checked: a different expected value condemns that
    level. With none, a read entry (tvar expected expected) is added
    to the parent. So a transaction whose orElse or catchSTM branch
    read a TVar runs again if the TVar changes, as GHC.
  - Validation (validate_and_acquire_ownership): a level is valid when
    it is not condemned and every entry's TVar holds the expected
    value, by eq? (GHC compares pointers). A nest is valid when every
    level up to the top is. atomically#'s thrown branch and
    validate-in-flight! use the nest (GHC's
    stmValidateNestOfTransactions), and the wait the level: after
    unwind-to! both check the top only, so they agree.
  - The commit (stmCommitTransaction) writes only the updates, and
    wakes their watchers (Note [The wait]). GHC writes back every
    entry: no one can tell.
  - readTVarIO# reads the TVar: the committed value.

  Lookup is linear up the chain, as GHC's get_entry_for. So a
  transaction over n TVars costs O(n²) (D286 has the numbers).

  Not ported: the trec chunks (a list instead), num_updates (no
  version: eq? on the value), the TVar locks, the read phase, the
  invariants (gone from GHC). A running transaction is validated at
  a switch-in (validate-in-flight!, Note [STM Validation] (B)).

  A TVar# made inside an aborted transaction is just garbage, as in
  GHC. Effects of unsafeIOToSTM are not undone (nor are they in GHC).
  |#

  #| Note [The wait]

  A port of GHC 9.14.1's stmWait, stmReWait, unpark_waiters_on and
  remove_watch_queue_entries_for_trec (rts/STM.c), and of
  stg_retryzh and stg_atomically_waiting_frame (rts/PrimOps.cmm). The
  protocol is MVar's (Note [MVar queue] in (vhc runtime mvar)).

  - A TVar's watchers is its watch queue: a list of nodes, newest
    first. A node is (thread . trec), one per wait, shared by the
    queues of every TVar the trec read. The node is live while its
    thread's blocked-on is still that trec. Every other node is stale:
    the walks skip and drop it.
  - The wait (stm-wait!, stmWait). A retry lands at atomically#: the
    landing aborts the catchSTM# levels, clears the trec and puts the
    mask back (back-to!). Then, in one window: validate the top level;
    valid, push one node on the queue of each TVar of its entries,
    and block! with status 6, blocked-on the trec. thread-trec is #f
    while the thread waits, so sched treats it as outside a
    transaction. Invalid: run the transaction again. The reads of
    aborted orElse and catchSTM# levels are in the top level (Note
    [The log]), so the thread waits on them too. An empty read set
    registers nothing and waits forever (GHC too, until its deadlock
    detection).
  - The wake (wake-updated!, the end of stmCommitTransaction). In the
    commit's window, for each updated TVar, entries oldest first:
    empty its queue, and wake! each live node's thread with stm-woken,
    oldest first (unpark_waiters_on walks from the tail, #2319). Then
    the other queues of the woken threads are swept: a woken thread
    leaves all its queues at the wake. Only updated TVars wake: GHC
    with STM_UNIPROC writes back every entry and so also wakes the
    watchers of TVars that were only read; they wait again.
  - The re-wait (stm-woken!, stmReWait). block! gives either
    stm-woken, or, in a resumer, resume's value: a whole
    transaction's result. The eq? test tells them apart. On
    stm-woken, in the thread that blocked: wait again with the same
    trec. Still valid, it blocks again with no Haskell code run;
    invalid, a fresh atomically#. Each re-wait is a tail call, so
    the stack stays the same.
  - Resumers. A thread killed while waiting, or woken and then killed
    before it ran, leaves a frozen thunk. A resumer that is another
    thread runs a fresh atomically#, as GHC's stg_atomically AP: resume
    when block! got the async marker, stm-woken! when it got
    stm-woken. When the thread that blocked forces the thunk itself
    (it caught the kill), stm-woken! waits again with the old trec:
    still valid, the body does not run again, where GHC's AP runs it.
    Only unsafeIOToSTM effects can show it.
  - The removal (remove-from-tvar-queues!, for throwTo and block!'s
    entry; Note [Removing a blocked thread] in (vhc runtime sched)):
    it takes the thread's nodes off the queue of each TVar of its
    trec. GHC removes them when the stack walk aborts the waiting
    trec; VHC has no frame left, so the hook does it. It gives #t for
    any trec, even with no entries. Status 6 is interruptible (GHC's
    interruptible()): a kill at mask 0 or 2 takes the thread off its
    queues and raises; at mask 1 the thrower blocks.

  Invariant: a thread has nodes exactly while it waits with status 6
  and blocked-on its trec. Each step is one window. The tool reset
  breaks it: main's nodes stay, stale, until a wake or sweep drops
  them. Children waiting at a reset keep live nodes, as MVar waiters
  do: tests wake or kill them first.

  D103: only the TVars' queues hold a waiting thread (thread -> trec
  -> entry -> TVar -> node -> thread is a cycle the collector can
  drop whole).

  Not ported: GHC's doubly linked queue (removal is O(queue length)
  here, O(1) in GHC), TREC_WAITING (thread-trec is #f and blocked-on
  the trec instead), the TVar locks. GHC keeps a woken thread's old
  entries until its re-wait; here a re-wait pushes new nodes, at the
  queue's newest end.
  |#

  ;;; The log

  ;; The entry for tv in level, or #f.
  (define (entry-in level tv)
    (let loop ([es (trec-entries level)])
      (cond
        [(null? es) #f]
        [(eq? (entry-tvar (car es)) tv) (car es)]
        [else (loop (cdr es))])))

  ;; The entry for tv in a level outside level, the nearest, or #f.
  (define (find-outer level tv)
    (let loop ([l (trec-parent level)])
      (if l
          (let ([e (entry-in l tv)])
            (if e e (loop (trec-parent l))))
          #f)))

  (define (add-entry! level tv expected new)
    (trec-entries-set! level (cons (make-entry tv expected new) (trec-entries level))))

  ;; Merges entry e of a child into parent, on the child's normal
  ;; return. GHC's merge_update_into.
  (define (merge-update! parent e)
    (let ([p (entry-in parent (entry-tvar e))])
      (cond
        [p
         (unless (eq? (entry-expected p) (entry-expected e))
           (trec-condemned?-set! parent #t))
         (entry-new-set! p (entry-new e))]
        [else (add-entry! parent (entry-tvar e) (entry-expected e) (entry-new e))])))

  ;; Merges the read of entry e of an aborted child into the chain
  ;; from parent up. GHC's merge_read_into (#7493).
  (define (merge-read! parent e)
    (let ([tv (entry-tvar e)]
          [x (entry-expected e)])
      (let loop ([l parent])
        (if l
            (let ([found (entry-in l tv)])
              (cond
                [found
                 (unless (eq? (entry-expected found) x)
                   (trec-condemned?-set! l #t))]
                [else (loop (trec-parent l))]))
            (add-entry! parent tv x x)))))

  ;; The normal return of a nested level. Interrupts are off.
  (define (commit-nested! level)
    (let ([parent (trec-parent level)])
      (for-each (lambda (e) (merge-update! parent e)) (trec-entries level))
      (when (trec-condemned? level) (trec-condemned?-set! parent #t))))

  ;; A nested level ends by a retry or an exception. GHC's
  ;; stmAbortTransaction, nested case. Interrupts are off.
  (define (abort-nested! level)
    (let ([parent (trec-parent level)])
      (for-each (lambda (e) (merge-read! parent e)) (trec-entries level))))

  ;; Aborts the levels of t above level, innermost first, and leaves
  ;; the trec at level: the catchSTM# levels a retry passed. level not
  ;; on the chain is a Chez error. Interrupts are off.
  (define (unwind-to! t level)
    (let loop ()
      (let ([cur (thread-trec t)])
        (unless (eq? cur level)
          (let ([parent (or (and cur (trec-parent cur)) (off-chain! level))])
            (abort-nested! cur)
            (thread-trec-set! t parent)
            (loop))))))

  ;; unwind-to!'s error: level is not on the chain. Never returns.
  (define (off-chain! level)
    (all-interrupts-on!)
    (error 'prim:atomically^ "the trec level is not on the thread's chain" level))

  ;; Is level valid on its own? See Note [The log].
  (define (valid-level? level)
    (and (not (trec-condemned? level))
         (for-all (lambda (e) (eq? (tvar-value (entry-tvar e)) (entry-expected e)))
                  (trec-entries level))))

  ;; Is every level from level up to the top valid? level is a trec,
  ;; or #f past the top (true). GHC's stmValidateNestOfTransactions.
  (define (valid-nest? level)
    (or (not level)
        (and (valid-level? level) (valid-nest? (trec-parent level)))))

  ;; Is e an update?
  (define (updated? e) (not (eq? (entry-new e) (entry-expected e))))

  ;; Writes the updates of the top level tr, then wakes the watchers
  ;; of the updated TVars. Interrupts are off and tr is valid.
  (define (commit! tr)
    (let loop ([es (trec-entries tr)] [wake? #f])
      (cond
        [(null? es) (when wake? (wake-updated! tr))]
        [(updated? (car es))
         (let ([tv (entry-tvar (car es))])
           (tvar-value-set! tv (entry-new (car es)))
           (loop (cdr es) (or wake? (pair? (tvar-watchers tv)))))]
        [else (loop (cdr es) wake?)])))

  ;;; The watch queues
  ;;; See Note [The wait]. All of these run with interrupts off.

  ;; Is node n still waited on?
  (define (live? n) (eq? (thread-blocked-on (car n)) (cdr n)))

  (define (push-watcher! tv n)
    (tvar-watchers-set! tv (cons n (tvar-watchers tv))))

  ;; Takes t's nodes off the queue of each TVar of tr's entries. GHC's
  ;; remove_watch_queue_entries_for_trec.
  (define (unlink-all! t tr)
    (for-each (lambda (e)
                (let ([tv (entry-tvar e)])
                  (tvar-watchers-set! tv (remp (lambda (n) (eq? (car n) t))
                                               (tvar-watchers tv)))))
              (trec-entries tr)))

  ;; The end of GHC's stmCommitTransaction: wakes the watchers of each
  ;; updated TVar of tr, entries oldest first, then sweeps the woken
  ;; threads' other queues.
  (define (wake-updated! tr)
    (let ([woken (fold-left (lambda (acc e)
                              (if (updated? e) (wake-watchers! (entry-tvar e) acc) acc))
                            '()
                            (reverse (trec-entries tr)))])
      (unless (null? woken) (sweep! woken))))

  ;; Empties tv's queue and wakes each live node's thread, oldest
  ;; first (GHC's unpark_waiters_on). Gives the woken trecs consed
  ;; onto acc.
  (define (wake-watchers! tv acc)
    (let ([q (tvar-watchers tv)])
      (tvar-watchers-set! tv '())
      (fold-left (lambda (acc n)
                   (cond
                     [(live? n) (wake! (car n) stm-woken) (cons (cdr n) acc)]
                     [else acc]))
                 acc
                 (reverse q))))

  ;; Drops the nodes that are not live from the queue of each TVar the
  ;; trecs read: the woken threads leave all their queues. Each queue
  ;; is walked once, so waking n threads that share m TVars costs
  ;; O(n + the queues' lengths). One trec has each TVar once.
  (define (sweep! trecs)
    (define (sweep-tvar! tv) (tvar-watchers-set! tv (filter live? (tvar-watchers tv))))
    (if (null? (cdr trecs))
        (for-each (lambda (e) (sweep-tvar! (entry-tvar e))) (trec-entries (car trecs)))
        (let ([seen (make-eq-hashtable)])
          (for-each (lambda (tr)
                      (for-each (lambda (e)
                                  (let ([tv (entry-tvar e)])
                                    (unless (hashtable-contains? seen tv)
                                      (hashtable-set! seen tv #t)
                                      (sweep-tvar! tv))))
                                (trec-entries tr)))
                    trecs))))

  ;; Takes the waiting thread t off its TVar queues: GHC's
  ;; removeFromQueues for BlockedOnSTM. #t if t waits in a retry (even
  ;; with no entries), else #f. Interrupts off. sched calls it through
  ;; its hook (Note [Removing a blocked thread] in (vhc runtime
  ;; sched)).
  (define (remove-from-tvar-queues! t)
    (let ([tr (thread-blocked-on t)])
      (and (trec? tr)
           (begin (unlink-all! t tr) #t))))

  ;; The number of nodes in tv's queue, stale ones too. For the tests.
  (define (tvar-watcher-count tv) (length (tvar-watchers tv)))

  ;;; The wait
  ;;; See Note [The wait].

  ;; GHC's stmWait, and stmReWait when called again. tr is the top
  ;; level, no longer the thread's trec. Count 0 at entry.
  (define (stm-wait! tr stm)
    (disable-interrupts)
    (let ([t (current-thread)])
      (cond
        [(valid-level? tr)
         (let ([n (cons t tr)])
           (for-each (lambda (e) (push-watcher! (entry-tvar e) n)) (trec-entries tr))
           (let ([v (block! tr status-blocked-on-stm (lambda () (prim:atomically^ stm)))])
             ;; stm-woken is a wake. Anything else is resume's value in a
             ;; resumer: the transaction's result.
             (if (eq? v stm-woken) (stm-woken! t tr stm) v)))]
        [else
         (enable-interrupts)
         (prim:atomically^ stm)])))

  ;; After a commit woke the wait of thread t on tr. In t, wait again;
  ;; in another thread (a resumer), run fresh. Count 0.
  (define (stm-woken! t tr stm)
    (if (eq? (current-thread) t)
        (stm-wait! tr stm)
        (prim:atomically^ stm)))

  ;; The innermost level of thread t. Outside atomically#, a Chez
  ;; error named who.
  (define (trec-of t who)
    (let ([tr (thread-trec t)])
      (unless tr (error who "outside atomically#"))
      tr))

  ;; At a normal return the trec must be the landing's level.
  ;; Interrupts are off.
  (define (check-level! t level who)
    (unless (eq? (thread-trec t) level)
      (all-interrupts-on!)
      (error who "the trec is not the frame's level at its return" level)))

  ;; After a retry landed: the head must be the one at the push (Note
  ;; [STM frames]). Puts the mask back if it differs. The error names
  ;; prim:retry^: the user's retry# is what went wrong.
  (define (back-to! t head mask)
    (unless (eq? (update-list-head) head)
      (error 'prim:retry^ "retry# across a thunk under evaluation (unsupported)"))
    (unless (= (thread-mask t) mask) (restore-mask! t mask)))

  ;; The frame an STM landing pops (pop-to-frame!, D300). A retry
  ;; escapes past catchSTM# frames and mask frames without their
  ;; landings or exits, so for a retry it is the first frame that is
  ;; neither. Else landing-frame's.
  (define (stm-landing-frame t r)
    (if (eq? r retry-mark)
        (let loop ([fs (thread-handlers t)])
          (if (or (eq? (handler-frame-handler (car fs)) catch-stm-frame-tag)
                  (mask-frame? (car fs)))
              (loop (cdr fs))
              (car fs)))
        (landing-frame t r)))

  ;;; atomically#, retry#, catchRetry#, catchSTM#

  ;; atomically# stm s. State# is erased. stm may be a thunk: it is
  ;; forced after the push, as catch# does. One value. See Note [STM
  ;; frames].
  (define (prim:atomically^ stm)
    (let ([t (current-thread)])
      (when (thread-trec t) (raise-nested-atomically))
      (let* ([tr (make-trec #f '() #f)]
             [head (update-list-head)]
             [mask (thread-mask t)]
             [r (call/1cc
                 (lambda (k)
                   ;; The push in a window, as catch#'s (D300 (6)).
                   (disable-interrupts)
                   (let* ([t (current-thread)]
                          [hs (thread-handlers t)])
                     (thread-trec-set! t tr)
                     (thread-handlers-set!
                      t
                      (cons (make-handler-frame atomically-frame-tag head mask k
                                                (metacont-depth t) hs)
                            hs)))
                   (enable-interrupts)
                   (apply1 (whnf stm) 0)))])
        ;; The landing: the re-run marker, a normal return, an
        ;; exception or a retry. One window from here to the trec's
        ;; clear: the validation and the writes are atomic. The thread
        ;; is read again, as catch#'s landing does (D278 (2)).
        (take-landing-window!)
        (if (eq? r stm-rerun-mark)
            ;; First, and reads only stm, not tr, head or mask: it may
            ;; run in a resumer (Note [STM frames]).
            (begin
              (enable-interrupts)
              (prim:atomically^ stm))
            (atomically-landing r stm tr head mask)))))

  ;; prim:atomically^'s landing for all but the re-run marker. Count 1
  ;; at entry. A procedure of its own, so the marker test comes before
  ;; any read of the landing's state.
  (define (atomically-landing r stm tr head mask)
    (let ([t (current-thread)])
      (pop-to-frame! t (stm-landing-frame t r))
      (cond
        [(thrown? r)
         (unwind-to! t tr)
         (thread-trec-set! t #f)
         (if (valid-nest? tr)
             (raise-haskell-exception-in-window (thrown-payload r) (thrown-message r))
             (begin
               ;; The walk and the head cut in this window (Note [STM
               ;; frames]).
               (re-raise-update-in-window! head (thrown-payload r) (thrown-message r))
               (enable-interrupts)
               (restore-mask! t mask)
               (prim:atomically^ stm)))]
        [(eq? r retry-mark)
         ;; back-to! may deliver: nothing is registered yet. The
         ;; wait validates in its own window.
         (unwind-to! t tr)
         (thread-trec-set! t #f)
         (enable-interrupts)
         (back-to! t head mask)
         (stm-wait! tr stm)]
        [else
         (check-level! t tr 'prim:atomically^)
         (cond
           [(valid-level? tr)
            (commit! tr)
            (thread-trec-set! t #f)
            (enable-interrupts)
            r]
           [else
            (thread-trec-set! t #f)
            (enable-interrupts)
            (prim:atomically^ stm)])])))

  ;; retry# s. Calls the escape of the innermost catchRetry# or
  ;; atomically# frame, past catchSTM# frames and mask frames (GHC's
  ;; findRetryFrameHelper). See Note [STM frames].
  (define (prim:retry^)
    (let ([t (current-thread)])
      (if (thread-trec t)
          (let loop ([fs (thread-handlers t)])
            (when (null? fs) (error 'prim:retry^ "no atomically# frame"))
            (let* ([f (car fs)]
                   [h (handler-frame-handler f)])
              (cond
                [(or (eq? h atomically-frame-tag) (eq? h catch-retry-frame-tag))
                 ((handler-frame-escape f) retry-mark)]
                [(or (eq? h catch-stm-frame-tag) (mask-frame? f)) (loop (cdr fs))]
                [else
                 (error 'prim:retry^ "retry# across a catch# frame (unsupported)")])))
          (raise-blocked-on-stm))))

  ;; catchRetry# first alt s (orElse). See Note [STM frames].
  (define (prim:catchRetry^ first alt)
    (let* ([t (current-thread)]
           [parent (trec-of t 'prim:catchRetry^)]
           [level (make-trec parent '() #f)]
           [head (update-list-head)]
           [mask (thread-mask t)]
           [r (call/1cc
               (lambda (k)
                 ;; The push in a window, as catch#'s (D300 (6)).
                 (disable-interrupts)
                 (let* ([t (current-thread)]
                        [hs (thread-handlers t)])
                   (thread-trec-set! t level)
                   (thread-handlers-set!
                    t
                    (cons (make-handler-frame catch-retry-frame-tag head mask k
                                              (metacont-depth t) hs)
                          hs)))
                 (enable-interrupts)
                 (apply1 (whnf first) 0)))])
      ;; The landing, in a window up to the trec's reset. The thread
      ;; is read again, as catch#'s landing does.
      (take-landing-window!)
      (let ([t (current-thread)])
        (pop-to-frame! t (stm-landing-frame t r))
        (cond
          [(eq? r retry-mark)
           (unwind-to! t level)
           (abort-nested! level)
           (thread-trec-set! t parent)
           (enable-interrupts)
           (back-to! t head mask)
           (apply1 (whnf alt) 0)]
          [(thrown? r)
           ;; Abort this level and go on, as GHC's raiseExceptionHelper
           ;; does at a CATCH_RETRY_FRAME. The head and the mask are
           ;; left to the outer landing.
           (unwind-to! t level)
           (abort-nested! level)
           (thread-trec-set! t parent)
           (raise-haskell-exception-in-window (thrown-payload r) (thrown-message r))]
          [else
           (check-level! t level 'prim:catchRetry^)
           (commit-nested! level)
           (thread-trec-set! t parent)
           (enable-interrupts)
           r]))))

  ;; catchSTM# code handler s. See Note [STM frames].
  (define (prim:catchSTM^ code handler)
    (let* ([t (current-thread)]
           [parent (trec-of t 'prim:catchSTM^)]
           [level (make-trec parent '() #f)]
           [r (call/1cc
               (lambda (k)
                 ;; The push in a window, as catch#'s (D300 (6)).
                 (disable-interrupts)
                 (let* ([t (current-thread)]
                        [hs (thread-handlers t)])
                   (thread-trec-set! t level)
                   (thread-handlers-set!
                    t
                    (cons (make-handler-frame catch-stm-frame-tag (update-list-head)
                                              (thread-mask t) k (metacont-depth t) hs)
                          hs)))
                 (enable-interrupts)
                 (apply1 (whnf code) 0)))])
      ;; The landing, in a window up to the trec's reset. The thread
      ;; is read again, as catch#'s landing does.
      (take-landing-window!)
      (let ([t (current-thread)])
        (pop-to-frame! t (stm-landing-frame t r))
        (cond
          [(thrown? r)
           (unwind-to! t level)
           (abort-nested! level)
           (thread-trec-set! t parent)
           (let* ([frame (thrown-frame r)]
                  [stop (handler-frame-head frame)]
                  [saved (handler-frame-mask frame)])
             ;; The walk and the head cut in this window (Note [STM
             ;; frames]).
             (re-raise-update-in-window! stop (thrown-payload r) (thrown-message r))
             (enable-interrupts)
             ;; Always: at 0 a pending async exception aborts the
             ;; transaction here, before the handler runs.
             (restore-mask! t saved)
             (apply2 (whnf handler) (thrown-payload r) 0))]
          [else
           (check-level! t level 'prim:catchSTM^)
           (commit-nested! level)
           (thread-trec-set! t parent)
           (enable-interrupts)
           r]))))

  ;;; TVars

  (define (prim:newTVar^ v) (make-tvar v '()))

  ;; See Note [The log].
  (define (prim:readTVar^ tv)
    (let* ([level (trec-of (current-thread) 'prim:readTVar^)]
           [e (entry-in level tv)])
      (if e
          (entry-new e)
          (let ([o (find-outer level tv)])
            (if o
                (let ([v (entry-new o)])
                  (add-entry! level tv (entry-expected o) v)
                  v)
                (let ([v (tvar-value tv)])
                  (add-entry! level tv v v)
                  v))))))

  ;; The committed value, inside a transaction too.
  (define (prim:readTVarIO^ tv) (tvar-value tv))

  ;; See Note [The log]. One value.
  (define (prim:writeTVar^ tv v)
    (let* ([level (trec-of (current-thread) 'prim:writeTVar^)]
           [e (entry-in level tv)])
      (if e
          (entry-new-set! e v)
          (let ([o (find-outer level tv)])
            (add-entry! level tv (if o (entry-expected o) (tvar-value tv)) v)))))

  ;;; In-flight validation

  ;; sched's switch-in hook, after yield# and a slice's end. Count 0.
  ;; Inside a transaction, validates the whole nest in one window;
  ;; invalid, the transaction runs again (restart-transaction!). Gives
  ;; nothing. GHC's schedulePostRunThread (rts/Schedule.c). See Note
  ;; [In-flight validation] in (vhc runtime sched).
  (define (validate-in-flight!)
    (disable-interrupts)
    (let ([tr (thread-trec (current-thread))])
      ;; restart-transaction! returns only in a resumer, or when it
      ;; skips (a frame inside a forced thunk), count 1 both times.
      (when (and tr (not (valid-nest? tr)))
        (restart-transaction!))
      (enable-interrupts)))

  ;;; Async exceptions

  ;; sched's abort hook: deliver-pending! passed STM frames on its way
  ;; to the frame it raises at. whole?: it passed the atomically#
  ;; frame, so the transaction goes (GHC's stmAbortTransaction at the
  ;; top: nothing is merged). Else n catchSTM# and catchRetry# frames
  ;; before a catch# inside the transaction: their n levels are
  ;; aborted, innermost first, each merging its reads into its parent
  ;; (GHC's CATCH_STM_FRAME and CATCH_RETRY_FRAME cases in
  ;; raiseAsync). One level per frame, so counting is enough. A level
  ;; with no parent is a Chez error. Interrupts off.
  (define (abort-transaction! t whole? n)
    (if whole?
        (thread-trec-set! t #f)
        (let loop ([i 0])
          (when (< i n)
            (let* ([cur (thread-trec t)]
                   [parent (and cur (trec-parent cur))])
              (unless parent
                (all-interrupts-on!)
                (error 'deliver-pending! "more STM frames than trec levels" n))
              (abort-nested! cur)
              (thread-trec-set! t parent)
              (loop (+ i 1)))))))

  ;;; At load

  (set-stm-remove-hook! remove-from-tvar-queues!)
  (set-stm-switch-in-hook! validate-in-flight!)
  (set-stm-abort-hook! abort-transaction!))
