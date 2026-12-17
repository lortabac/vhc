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
;;; Nothing can wake a retry yet, so a retry# that reaches
;;; atomically# in a valid transaction raises BlockedIndefinitelyOnSTM
;;; (D231). T03 makes it wait.
;;;
;;; The thread's trec field holds the innermost trec level, or #f.
;;; See Note [STM frames] for the landings.
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - call/1cc, as catch# (control.sls);
;;; - a value that is a thrown record, the retry marker or any Haskell
;;;   value (r in the landings): the record tests tell them apart;
;;; - a handler-frame whose handler is an STM tag, not a function
;;;   (Note [STM frames]);
;;; - a value that is an entry, a trec or #f (the lookups);
;;; - the primops have no comment each when primops.txt says it all;
;;; - names with `:` and `^` (Note [Primop names] in (vhc backend
;;;   names)).
;;; The source is the same in both variants.
(library (vhc runtime stm)
  (export prim:atomically^ prim:retry^ prim:catchRetry^ prim:catchSTM^
          prim:newTVar^ prim:readTVar^ prim:readTVarIO^ prim:writeTVar^)
  (import (chezscheme)
          (vhc runtime exception)
          (vhc runtime thunk)
          (vhc runtime thread)
          (vhc runtime apply)
          (vhc runtime control))

  ;;; Records

  ;; A TVar#: the committed value. T03 adds the wait queue.
  (define-record-type tvar
    (fields (mutable value))
    (nongenerative vhc:tvar)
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

  #| Note [STM frames]

  atomically#, catchRetry# and catchSTM# each push a handler-frame on
  the thread's handlers, with a tag in the handler slot
  (atomically-frame-tag, catch-retry-frame-tag, catch-stm-frame-tag
  in (vhc runtime exception)). These are GHC's ATOMICALLY_FRAME,
  CATCH_RETRY_FRAME and CATCH_STM_FRAME. Each landing closes over
  what it needs (the trec level, outer, head, mask, catchSTM#'s
  handler), so the frame is only the escape and the tag (D285).
  catchRetry# and catchSTM# open a trec level, set inside the
  call/1cc lambda, just before the push (Note [The log]).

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
    and does its trec work in that window. While the trec is set the
    timer does not switch and nothing is delivered (until T04). But
    yield# and a blocking primop through unsafeIOToSTM do switch, and
    the window makes the commit atomic whatever T04 changes.
  - atomically# pushes the atomically frame. Only one of the escape
    or the normal return ever lands. The landing:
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
      looks at the frame. The walk runs at mask 1, as
      handle-uncaught! does, so no delivery lands between two thunks
      of the walk. The mask goes back after the walk, and at 0 that
      may deliver a pending exception, to the frame outside: GHC's
      async exception at the start of the re-run;
    - a retry: validate too (GHC's stmWait does). Invalid: run again.
      Valid: raise BlockedIndefinitelyOnSTM from atomically#'s caller.
      Only IO-level frames can catch it, as GHC's deadlock detection
      delivers it to the blocked atomically. T03 waits instead.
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
      update, the head. But the handler is not masked: GHC's
      CATCH_STM_FRAME branch leaves the mask alone. The mask is put
      back to the one at the push only if it differs (a mask primop
      inside unsafeIOToSTM raised), as Note [Mask frames] in
      control.sls asks of every writer. GHC's handler runs masked
      then: its raise skips the unmask frame and CATCH_STM_FRAME
      leaves the mask (§11, D285). The handler runs in the parent
      level, in tail position.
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
    level up to the top is. atomically#'s thrown branch uses the nest
    (GHC's stmValidateNestOfTransactions, reused by T04a) and its retry
    branch the level: after unwind-to! both check the top only, so
    they agree.
  - The commit (stmCommitTransaction) writes only the updates. GHC
    writes back every entry: no one can tell.
  - readTVarIO# reads the TVar: the committed value.

  Lookup is linear up the chain, as GHC's get_entry_for. So a
  transaction over n TVars costs O(n²) (D286 has the numbers).

  Not ported: the trec chunks (a list instead), num_updates (no
  version: eq? on the value), the TVar locks, the read phase, the
  invariants (gone from GHC). Validation of a running transaction at
  a switch (Note [STM Validation] (B)) is T04's.

  A TVar# made inside an aborted transaction is just garbage, as in
  GHC. Effects of unsafeIOToSTM are not undone (nor are they in GHC).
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

  ;; Writes the updates of the top level tr. Interrupts are off and tr
  ;; is valid.
  (define (commit! tr)
    (for-each (lambda (e)
                (unless (eq? (entry-new e) (entry-expected e))
                  (tvar-value-set! (entry-tvar e) (entry-new e))))
              (trec-entries tr)))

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

  ;;; atomically#, retry#, catchRetry#, catchSTM#

  ;; atomically# stm s. State# is erased. stm may be a thunk: it is
  ;; forced after the push, as catch# does. One value. See Note [STM
  ;; frames].
  (define (prim:atomically^ stm)
    (let ([t (current-thread)])
      (when (thread-trec t) (raise-nested-atomically))
      (let* ([tr (make-trec #f '() #f)]
             [outer (thread-handlers t)]
             [head (update-list-head)]
             [mask (thread-mask t)]
             [r (call/1cc
                 (lambda (k)
                   (thread-trec-set! t tr)
                   ;; Depth 0: no metacontinuation (D57).
                   (thread-handlers-set!
                    t
                    (cons (make-handler-frame atomically-frame-tag head mask k 0 outer)
                          outer))
                   (apply1 (whnf stm) 0)))])
        ;; The landing: a normal return, an exception or a retry. One
        ;; window from here to the trec's clear: the validation and
        ;; the writes are atomic. The thread is read again, as
        ;; catch#'s landing does (D278 (2)).
        (disable-interrupts)
        (let ([t (current-thread)])
          (thread-handlers-set! t outer)
          (cond
            [(thrown? r)
             (unwind-to! t tr)
             (thread-trec-set! t #f)
             (if (valid-nest? tr)
                 (raise-haskell-exception-in-window (thrown-payload r) (thrown-message r))
                 (begin
                   ;; Mask 1 for the walk (Note [STM frames]).
                   (thread-mask-set! t 1)
                   (enable-interrupts)
                   (re-raise-update! head (thrown-payload r) (thrown-message r))
                   (set-update-list-head! head)
                   (restore-mask! t mask)
                   (prim:atomically^ stm)))]
            [(eq? r retry-mark)
             (unwind-to! t tr)
             (let ([valid? (valid-level? tr)])
               (thread-trec-set! t #f)
               (enable-interrupts)
               (back-to! t head mask)
               (if valid?
                   (raise-blocked-on-stm)
                   (prim:atomically^ stm)))]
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
                (prim:atomically^ stm)])])))))

  ;; retry# s. Calls the escape of the innermost catchRetry# or
  ;; atomically# frame, past catchSTM# frames (GHC's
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
                [(eq? h catch-stm-frame-tag) (loop (cdr fs))]
                [else
                 (error 'prim:retry^ "retry# across a catch# frame (unsupported)")])))
          (raise-blocked-on-stm))))

  ;; catchRetry# first alt s (orElse). See Note [STM frames].
  (define (prim:catchRetry^ first alt)
    (let* ([t (current-thread)]
           [parent (trec-of t 'prim:catchRetry^)]
           [level (make-trec parent '() #f)]
           [outer (thread-handlers t)]
           [head (update-list-head)]
           [mask (thread-mask t)]
           [r (call/1cc
               (lambda (k)
                 (thread-trec-set! t level)
                 ;; Depth 0: no metacontinuation (D57).
                 (thread-handlers-set!
                  t
                  (cons (make-handler-frame catch-retry-frame-tag head mask k 0 outer)
                        outer))
                 (apply1 (whnf first) 0)))])
      ;; The landing, in a window up to the trec's reset. The thread
      ;; is read again, as catch#'s landing does.
      (disable-interrupts)
      (let ([t (current-thread)])
        (thread-handlers-set! t outer)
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
           [outer (thread-handlers t)]
           [r (call/1cc
               (lambda (k)
                 (thread-trec-set! t level)
                 ;; Depth 0: no metacontinuation (D57).
                 (thread-handlers-set!
                  t
                  (cons (make-handler-frame catch-stm-frame-tag (update-list-head)
                                            (thread-mask t) k 0 outer)
                        outer))
                 (apply1 (whnf code) 0)))])
      ;; The landing, in a window up to the trec's reset. The thread
      ;; is read again, as catch#'s landing does.
      (disable-interrupts)
      (let ([t (current-thread)])
        (thread-handlers-set! t outer)
        (cond
          [(thrown? r)
           (unwind-to! t level)
           (abort-nested! level)
           (thread-trec-set! t parent)
           (enable-interrupts)
           (let* ([frame (thrown-frame r)]
                  [stop (handler-frame-head frame)]
                  [saved (handler-frame-mask frame)])
             (re-raise-update! stop (thrown-payload r) (thrown-message r))
             (set-update-list-head! stop)
             (unless (= (thread-mask t) saved) (restore-mask! t saved))
             (apply2 (whnf handler) (thrown-payload r) 0))]
          [else
           (check-level! t level 'prim:catchSTM^)
           (commit-nested! level)
           (thread-trec-set! t parent)
           (enable-interrupts)
           r]))))

  ;;; TVars

  (define (prim:newTVar^ v) (make-tvar v))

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
            (add-entry! level tv (if o (entry-expected o) (tvar-value tv)) v))))))
