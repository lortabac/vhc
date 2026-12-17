;;; The STM primops: TVar#, atomically#, retry#, catchRetry#,
;;; catchSTM# (spec §8.3, §8.6, docs/runtime.md). One procedure per
;;; primop, named by Note [Primop names] in (vhc backend names):
;;; atomically# is prim:atomically^.
;;;
;;; M3 has one thread, so this is trivial STM. A TVar# is a record
;;; with one slot, read and written in place. A transaction keeps an
;;; undo log, so an aborted one leaves no writes (Note [The undo
;;; log]). Nothing can wake a retry, so a retry# that reaches
;;; atomically# raises BlockedIndefinitelyOnSTM at once (D231).
;;;
;;; The thread's trec field holds the running transaction (a trec
;;; record), or #f. See Note [STM frames] for the landings.
;;;
;;; M4 replaces this file: a redo log with validation, commit under
;;; the global lock (§8.6), and a retry that waits on the TVars.
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - call/1cc, as catch# (control.sls);
;;; - a value that is a thrown record, the retry marker or any Haskell
;;;   value (r in the landings): the record tests tell them apart;
;;; - a handler-frame whose handler is #f (atomically#'s);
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

  ;; A TVar#: the value. M4 adds the version and the wait queue.
  (define-record-type tvar
    (fields (mutable value))
    (nongenerative vhc:tvar)
    (sealed #t))

  ;; A transaction (GHC's TRec), in the thread's trec field while
  ;; atomically# runs. Fields:
  ;; - log: the undo entries (tvar . old value), newest first;
  ;; - retry: the escapes of the running catchRetry# and atomically#
  ;;   calls, innermost first. A retry# calls the first one.
  (define-record-type trec
    (fields (mutable log) (mutable retry))
    (nongenerative vhc:trec)
    (sealed #t))

  ;; The retry marker's type. Private, so no Haskell value is eq? to
  ;; the marker.
  (define-record-type retried
    (nongenerative vhc:retried)
    (sealed #t))

  ;; What a retry escape passes to its landing.
  (define retry-mark (make-retried))

  #| Note [STM frames]

  Retry is not an exception (GHC's findRetryFrameHelper). A retry#
  calls the innermost escape on the trec's retry list with the retry
  marker. Exceptions take the one funnel (raise-haskell-exception), so
  atomically# and catchSTM# push a normal handler frame.

  - atomically# pushes a frame with handler #f, and its call/1cc
    escape is both the frame's escape and the bottom of the retry
    list. Only one of the two, or the normal return, ever lands. The
    landing pops the frame, rolls back on an exception or a retry,
    and clears the trec (the rollback first: the timer does not
    switch while the trec is set). Then:
    - normal return: commit. The writes are already in place;
    - an exception: all writes are rolled back; raise it again, with
      the same message, to the next frame out (GHC's stg_raisezh at an
      ATOMICALLY_FRAME: abort and go on). The head and the mask are
      left alone: the outer frame's landing does the re-raise update
      from the raise point and sets its own mask. The trec's clear
      and the re-raise are one window, so no async exception is
      delivered between them (GHC's raise has no safe point there);
    - a retry: rolled back too; raise BlockedIndefinitelyOnSTM from
      atomically#'s caller. Only IO-level frames can catch it, as
      GHC's deadlock detection delivers it to the blocked atomically.
  - A nested atomically# raises NestedAtomically by name, as
    stg_atomicallyzh does.
  - catchRetry# (orElse) pushes its escape on the retry list, not a
    handler frame. On a retry it rolls back to its mark, pops the
    catchSTM# frames the retry crossed, and calls alt in tail
    position. So a retry in alt goes to the next escape out. GHC keeps
    the frame with running_alt_code = 1 for that; popping first gives
    the same result. An exception passes through catchRetry#: the
    frame that catches it rolls back to its own, older mark.
  - catchSTM# lands like catch#: the re-raise update, the head, then
    the rollback to its mark. But the handler is not masked: GHC's
    CATCH_STM_FRAME branch leaves the mask alone. The mask is put back
    to the one at the push only if it differs (a mask primop inside
    unsafeIOToSTM raised), as Note [Mask frames] in control.sls asks
    of every writer. The handler call is in tail position.
  - catchSTM# also restores the retry list it saw at entry. The
    catchRetry# calls inside it are dead: calling a dead one-shot
    continuation is undefined (a silent resume or a Chez error), so a
    retry in the handler must not see them.
  - A retry never runs a catchSTM# handler: the catchRetry# or
    atomically# landing drops the frames it crossed (GHC aborts their
    nested trecs and goes on).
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
  - Not handled: an IO catch# (through unsafeIOToSTM) inside a
    transaction that catches an exception from inside a nested
    catchRetry# leaves that catchRetry#'s escape on the retry list. A
    later retry# calls a dead continuation: undefined. It runs alt,
    then resumes silently or raises a Chez error. GHC asserts no catch
    frame on the retry path.
  - catchRetry# and catchSTM# outside atomically# are a Chez error.
    retry# outside raises BlockedIndefinitelyOnSTM. Types forbid all
    three.
  - A Chez error or a panic inside atomically# is a plain Scheme
    raise: no landing runs, so nothing is rolled back. The tool rule
    (reset-haskell-state!) drops the trec but not its writes: they
    stay in the TVars. Tools only. GHC would abort the process.
  |#

  #| Note [The undo log]

  writeTVar# inside a transaction conses (tvar . old value) on the
  trec's log, then writes in place. A landing that aborts (catchSTM#
  on an exception, catchRetry# on a retry, atomically# on either) puts
  the old values back, newest first, down to the log it saw at entry
  (its mark, a tail of the log). Nothing else touches the log: a
  normal return keeps the entries, so an outer abort undoes them too.

  For one thread this gives GHC's results: orElse sees the old values
  after a retry, a catchSTM handler sees them after an exception, and
  an exception or a retry out of atomically leaves no writes.

  Two differences remain, from writing in place:
  - readTVarIO# inside a transaction (only through unsafeIOToSTM) sees
    the writes not yet committed;
  - effects of unsafeIOToSTM are not undone (nor are they in GHC).

  readTVar# and writeTVar# outside a transaction just read and write.
  Types forbid it. A TVar# made inside an aborted transaction is just
  garbage, as in GHC.
  |#

  ;; Puts the old values back, newest first, down to mark. See Note
  ;; [The undo log].
  (define (rollback! tr mark)
    (let loop ([entries (trec-log tr)])
      (unless (eq? entries mark)
        (tvar-value-set! (caar entries) (cdar entries))
        (loop (cdr entries))))
    (trec-log-set! tr mark))

  ;; The trec of thread t, or a Chez error for primop who outside
  ;; atomically#.
  (define (trec-of t who)
    (let ([tr (thread-trec t)])
      (unless tr (error who "outside atomically#"))
      tr))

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
      (let* ([tr (make-trec '() '())]
             [outer (thread-handlers t)]
             [head (update-list-head)]
             [mask (thread-mask t)]
             [r (call/1cc
                 (lambda (k)
                   (thread-trec-set! t tr)
                   (trec-retry-set! tr (list k))
                   ;; Depth 0: no metacontinuation (D57).
                   (thread-handlers-set!
                    t
                    (cons (make-handler-frame #f head mask k 0 outer) outer))
                   (apply1 (whnf stm) 0)))])
        ;; The landing: a normal return, an exception or a retry. The
        ;; rollback comes before the trec is cleared: while it is set
        ;; the timer does not switch, so no other thread sees writes
        ;; about to be undone. The thread is read again, as catch#'s
        ;; landing does (D278 (2)).
        (let ([t (current-thread)])
          (thread-handlers-set! t outer)
          (when (or (thrown? r) (eq? r retry-mark))
            (rollback! tr '()))
          (cond
            [(thrown? r)
             ;; One window from the trec's clear to the re-raise's
             ;; escape. With the trec gone, a timer delivery there
             ;; would take this exception's place. Today Chez puts no
             ;; check there (the call's check sits above the clear),
             ;; but that is code placement, not a rule.
             (disable-interrupts)
             (thread-trec-set! t #f)
             (raise-haskell-exception-in-window (thrown-payload r) (thrown-message r))]
            [(eq? r retry-mark)
             (thread-trec-set! t #f)
             (back-to! t head mask)
             (raise-blocked-on-stm)]
            [else
             (thread-trec-set! t #f)
             r])))))

  ;; retry# s.
  (define (prim:retry^)
    (let ([tr (thread-trec (current-thread))])
      (if tr
          ((car (trec-retry tr)) retry-mark)
          (raise-blocked-on-stm))))

  ;; catchRetry# first alt s (orElse). See Note [STM frames].
  (define (prim:catchRetry^ first alt)
    (let* ([t (current-thread)]
           [tr (trec-of t 'prim:catchRetry^)]
           [outer-retry (trec-retry tr)]
           [mark (trec-log tr)]
           [outer (thread-handlers t)]
           [head (update-list-head)]
           [mask (thread-mask t)]
           [r (call/1cc
               (lambda (k)
                 (trec-retry-set! tr (cons k outer-retry))
                 (apply1 (whnf first) 0)))])
      (trec-retry-set! tr outer-retry)
      (if (eq? r retry-mark)
          (let ([t (current-thread)])
            (rollback! tr mark)
            (thread-handlers-set! t outer)
            (back-to! t head mask)
            (apply1 (whnf alt) 0))
          r)))

  ;; catchSTM# code handler s. See Note [STM frames].
  (define (prim:catchSTM^ code handler)
    (let* ([t (current-thread)]
           [tr (trec-of t 'prim:catchSTM^)]
           [outer (thread-handlers t)]
           [outer-retry (trec-retry tr)]
           [mark (trec-log tr)]
           [r (call/1cc
               (lambda (k)
                 ;; Depth 0: no metacontinuation (D57).
                 (thread-handlers-set!
                  t
                  (cons (make-handler-frame handler (update-list-head) (thread-mask t)
                                            k 0 outer)
                        outer))
                 (apply1 (whnf code) 0)))])
      ;; The thread is read again, as catch#'s landing does.
      (let ([t (current-thread)])
        (thread-handlers-set! t outer)
        (if (thrown? r)
            (let* ([frame (thrown-frame r)]
                   [stop (handler-frame-head frame)]
                   [saved (handler-frame-mask frame)])
              (re-raise-update! stop (thrown-payload r) (thrown-message r))
              (set-update-list-head! stop)
              (rollback! tr mark)
              (trec-retry-set! tr outer-retry)
              (unless (= (thread-mask t) saved) (restore-mask! t saved))
              (apply2 (whnf handler) (thrown-payload r) 0))
            r))))

  ;;; TVars

  (define (prim:newTVar^ v) (make-tvar v))

  (define (prim:readTVar^ tv) (tvar-value tv))

  (define (prim:readTVarIO^ tv) (tvar-value tv))

  ;; Logs the old value inside a transaction (Note [The undo log]).
  (define (prim:writeTVar^ tv v)
    (let ([tr (thread-trec (current-thread))])
      (when tr
        (trec-log-set! tr (cons (cons tv (tvar-value tv)) (trec-log tr)))))
    (tvar-value-set! tv v)))
