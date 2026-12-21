;;; Weak#, touch#, keepAlive# (spec §8.3, §8.6, docs/runtime.md). One
;;; procedure per primop, named by Note [Primop names] in (vhc backend
;;; names): mkWeak# is prim:mkWeak^.
;;;
;;; A Weak# is a record with an ephemeron (key . value) and, when it
;;; has finalizers, a second ephemeron (key . cell). The cell holds
;;; the finalizers and is the key's representative in one guardian.
;;; An ephemeron table from each key to its weaks keeps them while the
;;; key lives. See Note [Weak liveness].
;;;
;;; Nothing polls the guardian in M3 (D231): finalizers of dead keys
;;; are kept, never run, and nothing runs at exit. take-dead-weaks! is
;;; the poll. M4's collect-request-handler calls it; in M3 only the
;;; tests do.
;;;
;;; finalizeWeak# runs the C finalizers at once and hands back the
;;; Haskell one, as GHC's stg_finalizzeWeakzh.
;;;
;;; Every primop here that reads and then writes a weak, a cell or
;;; key-table does it in an interrupt window, where GHC takes
;;; LOCK_CLOSURE (Note [RTS state windows] in (vhc runtime rts)). The
;;; poll takes one window per cell. C finalizers run after the
;;; window, as GHC runs them after unlockClosure, but each C call has
;;; its own window, in call-c-finalizer: see Note [C finalizers run
;;; atomically]. A C finalizer that raises leaves the rest of its cell
;;; and of the queue, and the disable count up: the
;;; collect-request-handler that polls must guard each cell and
;;; restore the count (see the Note).
;;;
;;; Breaks of STYLE.md:
;;; - top-level shared state, made at load: the guardian and the key
;;;   table. M12 needs a lock on them;
;;; - fields that hold #f or a value (entry, finalizers, finalizer,
;;;   keep);
;;; - the long define-record-type form, to name the predicate
;;;   haskell-weak?;
;;; - the primops have no comment each: the names are GHC's, and
;;;   primops.txt says what they do;
;;; - names with `:` and `^` (Note [Primop names] in (vhc backend
;;;   names)).
;;;
;;; The source is the same in both variants.
(library (vhc runtime weak)
  (export haskell-weak? take-dead-weaks!
          prim:mkWeak^ prim:mkWeakNoFinalizer^ prim:addCFinalizerToWeak^
          prim:deRefWeak^ prim:finalizeWeak^ prim:touch^ prim:keepAlive^)
  (import (chezscheme)
          (vhc runtime thunk)
          (vhc runtime apply)
          (only (vhc runtime ffi) call-c-finalizer))

  #| Note [Weak liveness]

  GHC's rule (rts/sm/MarkWeak.c): while the key lives, the weak's
  value and finalizer live, whether or not the program still holds
  the Weak#. They are kept only through the key: a value or a
  finalizer that points back at the key does not keep it alive.

  - The runtime holds every live weak: key-table maps each key to its
    weaks. It is an ephemeron table, so the key holds them, nothing
    else. A dropped weak's value and finalizer are traced in the main
    sweep while its key lives, as GHC. That matters to other weaks: a
    key reachable only from them is not found dead.
  - The value sits in an ephemeron (key . value) in the weak: Chez
    keeps the cdr only while the car is kept from somewhere else.
  - The finalizers sit in a cell. The cell is in a second ephemeron
    (key . cell) in the weak, and is the key's representative in
    the-guardian. Chez traces the representative of a live object
    only after it has sorted the guardian's entries into live and
    dead (gc.c, pend_hold_ls). So a finalizer that refers to the key
    doesn't stop the key from being found dead. When the key dies,
    the guardian hands back the cell.
  - The weak must not hold the cell strongly. The program may hold
    the weak, so a finalizer that refers to the key would then keep
    the key alive as long as the weak lives (probed: the key never
    died).
  - The cell holds its weak until the cell is killed, so the poll can
    kill the weak. That is safe: the cell is traced only after the
    sort, or through the weak. A killed cell drops it: a dead cell
    stays in the guardian until its key dies (Chez can't unregister
    one object), and must not keep a dropped weak alive.
  - The value is not in the cell, except while there are C
    finalizers (GHC #10904: their pointers may live in the value).
    Otherwise a handed-back cell would bring the key back through a
    value that refers to it. mkWeakIORef does that (the key is r#,
    the value IORef r).

  When a finalizer refers to the key, the handed-back cell keeps the
  key alive, so the two ephemerons stay intact until the cell is
  dropped. Until a poll marks the cell dead, deRefWeak# still gives 1.
  GHC gives 0. M3 never polls, so in M3 such a weak keeps giving 1.

  One guardian, unordered, as GHC: a key reachable only from another
  dead weak's finalizer dies in the same collection (D108).

  A fixnum, char or nullary-constructor key never dies: the guardian
  never hands it back, and the table and the ephemeron keep it
  (D122).
  |#

  #| Note [C finalizers run atomically]

  call-c-finalizer (vhc runtime ffi) runs the C call with interrupts
  off (D289). The timer can't switch threads until C returns.

  Why: a C finalizer may call back into Scheme through a
  foreign-callable. Chez's callable wrapper has an event trap check
  at entry (s/syntax.ss, "ensure eventual ($event)"), so even a leaf
  callback is a place where the timer can switch. All green threads
  share one C stack, and Chez needs C frames to return in LIFO
  order (c/schlib.c, S_return). So:

  - thread A is switched out inside its callback; its C frame stays;
  - thread B calls a C finalizer, pushes its C frame above A's, and
    is switched out inside its callback;
  - A runs first and returns: the longjmp to A's frame drops B's;
  - B returns: "attempt to return to stale foreign context", and B
    dies.

  GHC runs C finalizers inside the RTS with no Haskell scheduling
  (runCFinalizers), so nothing is lost: a C finalizer is never
  preempted there either. The eval and the foreign-procedure build
  stay outside the window.

  The cost: a C finalizer that raises (a callback that raises, or a
  bad address) leaves the disable count up. Then nothing is
  preempted, in the whole process, until something resets the count,
  and a program exits through the internal-error path. Only tests
  make callbacks today, and none raises. No guard or dynamic-wind
  in call-c-finalizer (the runtime never uses dynamic-wind, §8.6):
  the catch site restores the count. For S04: a catcher at count 0
  (the finalizer thread) calls all-interrupts-on!; a catcher at
  count n >= 1 (the collect handler) keeps the count that
  disable-interrupts gave before the call and enables back down to
  n.

  An explicit yield# or a block inside a callback still switches,
  and the other threads then run with interrupts off (the count
  leaks to them) until the callback's thread gets back and finishes
  its C call. That is S06's (a callback needs its own nested
  scheduler loop, D62). S04 may run C finalizers in the finalizer
  thread, but only through call-c-finalizer: a cache by fptr must
  keep the window.
  tests/unit/rt-tables.ss ("E. C finalizers in threads") fails
  without the window.
  |#

  ;; entry: ephemeron (key . value), or #f once dead (finalizeWeak#
  ;; or the poll).
  ;; finalizers: #f (none was ever added, or dead), or ephemeron
  ;; (key . cell).
  (define-record-type (weak make-weak haskell-weak?)
    (fields (mutable entry) (mutable finalizers))
    (nongenerative vhc:weak)
    (sealed #t))

  ;; What the guardian keeps for a dead key:
  ;; - weak: the weak the cell belongs to, #f once the cell is dead;
  ;; - finalizer: the Haskell IO action (maybe a thunk), or #f;
  ;; - c-finalizers: c-finalizer records, newest first;
  ;; - keep: the value while there are C finalizers, else #f;
  ;; - dead?: set by finalizeWeak# or take-dead-weaks!.
  (define-record-type weak-cell
    (fields (mutable weak) (mutable finalizer) (mutable c-finalizers) (mutable keep)
            (mutable dead?))
    (nongenerative vhc:weak-cell)
    (sealed #t))

  ;; One addCFinalizerToWeak# (GHC's StgCFinalizerList).
  (define-record-type c-finalizer
    (fields fptr ptr flag eptr)
    (nongenerative vhc:c-finalizer)
    (sealed #t))

  ;; Every key with finalizers, with its cell as representative.
  (define the-guardian (make-guardian))

  ;; Key -> its live weaks (a list). The key holds them: see Note
  ;; [Weak liveness].
  (define key-table (make-ephemeron-eq-hashtable))

  ;; Adds w to the weaks of key k.
  (define (add-weak! k w)
    (hashtable-update! key-table k (lambda (ws) (cons w ws)) '()))

  ;; Kills w: clears it and takes it out of key-table. Its cell, if
  ;; any, is left to the caller.
  (define (unlink-weak! w)
    (let ([e (weak-entry w)])
      (when e
        (let ([k (car e)])
          (unless (bwp-object? k)
            (let ([ws (remq w (hashtable-ref key-table k '()))])
              (if (null? ws)
                  (hashtable-delete! key-table k)
                  (hashtable-set! key-table k ws))))))
      (weak-entry-set! w #f)
      (weak-finalizers-set! w #f)))

  ;; The cell of w, or #f: none, or the key is dead.
  (define (cell-of w)
    (let ([e (weak-finalizers w)])
      (and e
           (let ([c (cdr e)])
             (and (weak-cell? c) c)))))

  ;; Is w alive: not killed, key not dead, cell not dead?
  (define (alive? w)
    (let ([e (weak-entry w)])
      (and e
           (not (bwp-object? (car e)))
           (let ([c (cell-of w)])
             (or (not c) (not (weak-cell-dead? c)))))))

  ;; Kills cell c: marks it dead and clears it. Returns its Haskell
  ;; finalizer (or #f) and its C finalizers, for run-c-finalizers!.
  ;; Call it in a window. The order is GHC's: dead first, then C.
  (define (detach-cell! c)
    (let ([f (weak-cell-finalizer c)]
          [cs (weak-cell-c-finalizers c)])
      (weak-cell-dead?-set! c #t)
      (weak-cell-weak-set! c #f)
      (weak-cell-finalizer-set! c #f)
      (weak-cell-c-finalizers-set! c '())
      (values f cs)))

  ;; Runs the C finalizers cs of the dead cell c, newest first, after
  ;; the window. Each C call runs with interrupts off (Note [C
  ;; finalizers run atomically]). Then clears keep: the value lives
  ;; until the last C call is done (GHC #10904).
  (define (run-c-finalizers! c cs)
    (for-each (lambda (x)
                (call-c-finalizer (c-finalizer-fptr x) (c-finalizer-ptr x)
                                  (c-finalizer-flag x) (c-finalizer-eptr x)))
              cs)
    (weak-cell-keep-set! c #f))

  ;; The Haskell finalizers of the keys found dead since the last
  ;; call, in the order the guardian gives them. Kills their weaks and
  ;; runs their C finalizers. A cell that finalizeWeak# killed is
  ;; skipped, so a finalizer is handed out once. One window per cell,
  ;; its C finalizers after it. GHC's scheduleFinalizers: M4 runs the
  ;; list in one thread (runFinalizerBatch).
  (define (take-dead-weaks!)
    (let loop ([acc '()])
      (disable-interrupts)
      (let ([c (the-guardian)])
        (cond
          [(not c) (enable-interrupts) (reverse acc)]
          [(weak-cell-dead? c) (enable-interrupts) (loop acc)]
          [else
           (unlink-weak! (weak-cell-weak c))
           (let-values ([(f cs) (detach-cell! c)])
             (enable-interrupts)
             (run-c-finalizers! c cs)
             (loop (if f (cons f acc) acc)))]))))

  ;; A new cell of w with Haskell finalizer f (or #f). Registers k.
  (define (new-cell! k w f)
    (let ([c (make-weak-cell w f '() #f #f)])
      (the-guardian k c)
      (weak-finalizers-set! w (ephemeron-cons k c))
      c))

  ;;; Weak#

  ;; f is stored as it is, not forced.
  (define (prim:mkWeak^ k v f)
    (let ([w (make-weak (ephemeron-cons k v) #f)])
      (disable-interrupts)
      (new-cell! k w f)
      (add-weak! k w)
      (enable-interrupts)
      w))

  (define (prim:mkWeakNoFinalizer^ k v)
    (let ([w (make-weak (ephemeron-cons k v) #f)])
      (disable-interrupts)
      (add-weak! k w)
      (enable-interrupts)
      w))

  ;; A weak with no cell gets one now: the guardian must see the key.
  ;; One window: a finalizeWeak# in between would kill the cell, and
  ;; this one would return 1 for a C finalizer that never runs.
  (define (prim:addCFinalizerToWeak^ fptr ptr flag eptr w)
    (disable-interrupts)
    (let ([r (if (not (alive? w))
                 0
                 (let* ([e (weak-entry w)]
                        [c (or (cell-of w) (new-cell! (car e) w #f))])
                   (weak-cell-c-finalizers-set!
                    c (cons (make-c-finalizer fptr ptr flag eptr)
                            (weak-cell-c-finalizers c)))
                   (weak-cell-keep-set! c (cdr e))
                   1))])
      (enable-interrupts)
      r))

  ;; GHC gives w as the filler when dead; we give 0. A window: a
  ;; finalizeWeak# between alive? and the read clears the entry.
  (define (prim:deRefWeak^ w)
    (disable-interrupts)
    (let* ([live? (alive? w)]
           [v (if live? (cdr (weak-entry w)) 0)])
      (enable-interrupts)
      (if live? (values 1 v) (values 0 0))))

  ;; The check, the unlink and the detach are one window, so the
  ;; Haskell finalizer is handed out once. The C finalizers run after.
  (define (prim:finalizeWeak^ w)
    (disable-interrupts)
    (let* ([live? (alive? w)]
           [c (if live? (cell-of w) #f)])
      (cond
        [(not live?) (enable-interrupts) (values 0 0)]
        [(not c) (unlink-weak! w) (enable-interrupts) (values 0 0)]
        [else
         (unlink-weak! w)
         (let-values ([(f cs) (detach-cell! c)])
           (enable-interrupts)
           (run-c-finalizers! c cs)
           (if f (values 1 f) (values 0 0)))])))

  ;;; touch#, keepAlive#

  (define (prim:touch^ x)
    (keep-live x)
    (void))

  ;; One value, as GHC. A raise from k skips the keep-live: nothing
  ;; uses x after it.
  (define (prim:keepAlive^ x k)
    (let ([r (apply1 (whnf k) 0)])
      (keep-live x)
      r)))
