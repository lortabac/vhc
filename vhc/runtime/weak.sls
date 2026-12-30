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
;;; The poll is in three steps, for (vhc runtime gc)'s collection
;;; step: drain-dead-cells! takes the cells the guardian handed back,
;;; kill-dead-cells! kills them and their weaks and gives the Haskell
;;; finalizers and the C work, and run-c-work! runs one piece of C
;;; work. gc runs the C work at the next collection, as GHC.
;;; take-dead-weaks! does the three at once, for the tests. At exit,
;;; detach-live-c-work! gives the C work of every live weak (GHC's
;;; runAllCFinalizers): gc runs it. When gc's step also got threads
;;; back, it decides the drained cells again: cells-undecided? and
;;; reregister-cells! (Note [Weak liveness], D295).
;;;
;;; finalizeWeak# runs the C finalizers at once and hands back the
;;; Haskell one, as GHC's stg_finalizzeWeakzh.
;;;
;;; Every primop here that reads and then writes a weak, a cell or
;;; key-table does it in an interrupt window, where GHC takes
;;; LOCK_CLOSURE (Note [RTS state windows] in (vhc runtime rts)). The
;;; drain takes one window per guardian read, the kill one per cell.
;;; C finalizers of the poll run after the window, as GHC runs them
;;; after unlockClosure. finalizeWeak#'s run inside it, as
;;; stg_finalizzeWeakzh: a switch between the detach and the call
;;; would lose them at exit. Each C call has its own window too, in
;;; call-c-finalizer: see Note [C finalizers run atomically]. A C
;;; finalizer that raises leaves the rest of its work, and the
;;; disable count up: gc guards each call and restores the count.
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
          drain-dead-cells! kill-dead-cells! run-c-work! detach-live-c-work!
          cells-undecided? reregister-cells!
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
  GHC gives 0. gc's collection step kills the cell right after the
  collection that hands it back. The kill also kills every other weak
  on that key, a weak with no cell too: their ephemerons stay intact
  while the cell keeps the key. So a program sees 0 for all the weaks
  on a dead key, as GHC. The kill only runs on cells found dead, so
  this holds after the re-decision below too (D295).

  One guardian, unordered, as GHC: a key reachable only from another
  dead weak's finalizer dies in the same collection (D108).

  The re-decision (D295). GHC decides the threads before the weaks:
  a key that an unreachable thread reaches is alive, since the thread
  is resurrected first. The thread guardian and this one report both
  at once. So when gc's step gets threads back and some drained cell
  still has its key (cells-undecided?), it registers every drained
  cell again (reregister-cells!), holds only the threads, and
  collects fully. A cell reported again is dead; one not reported is
  alive and stays registered. Two rules, both probed in Chez
  (tests/unit/rt-resurrect.ss pins them):

  - hold no cell across that collection. A held dead cell's finalizer
    (or its keep field) is a root then, and keeps other cells' keys alive: they
    would never be reported again. So a cell whose key is #!bwp is
    registered with itself as object: nothing else holds it, so it
    comes back;
  - a cell with a live key goes back with its key, as at mkWeak#.

  The collection is a full one: a cell the first collection promoted
  is not seen again by a collection of the same generation.

  A fixnum, char or nullary-constructor key never dies: the guardian
  never hands it back, and the table and the ephemeron keep it
  (D122).
  |#

  #| Note [C finalizers run atomically]

  call-c-finalizer (vhc runtime ffi) runs the C call with interrupts
  off (D289). The timer can't switch threads until C returns.

  finalizeWeak# calls its C finalizers inside the window that detached
  the cell (windows nest). A switch between the detach and the call
  would lose them: the cell is out of every list the exit reads.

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
  bad address) leaves the disable count up. call-c-finalizer's guard
  only fixes ffi's count of running C finalizers and raises again;
  the catch site restores the disable count. gc guards each call and
  restores the count (Note [C finalizers at the next collection] in
  (vhc runtime gc)). finalizeWeak# and take-dead-weaks! don't: a
  raise there leaves the count up, and a program exits through the
  internal-error path.

  A callback of (vhc runtime callback) from a C finalizer exits at
  once with GHC's error (call-c-finalizer counts the call, D307). A
  plain Chez callable can still yield# or block there: the other
  threads then run with interrupts off (the count leaks to them)
  until it gets back and finishes its C call. C finalizers run from
  gc's collection step (at the next collection, D292) and at exit
  (D293), always through call-c-finalizer; its fptr cache keeps the
  C call alone in the window (D293).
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
  ;; - dead?: set by finalizeWeak# or kill-dead-cells!.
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
  ;; finalizer (or #f) and its C finalizers, for run-c-work!.
  ;; Call it in a window. The order is GHC's: dead first, then C.
  (define (detach-cell! c)
    (let ([f (weak-cell-finalizer c)]
          [cs (weak-cell-c-finalizers c)])
      (weak-cell-dead?-set! c #t)
      (weak-cell-weak-set! c #f)
      (weak-cell-finalizer-set! c #f)
      (weak-cell-c-finalizers-set! c '())
      (values f cs)))

  ;; Runs one piece of C work, (c . cs) from kill-dead-cells!: the C
  ;; finalizers cs of the dead cell c, newest first, each through
  ;; (call fptr ptr flag eptr). call is call-c-finalizer, or gc's
  ;; guarded version. Then clears keep: the value lives until the
  ;; last C call is done (GHC #10904). Outside any window: each C
  ;; call has its own (Note [C finalizers run atomically]).
  (define (run-c-work! entry call)
    (let ([c (car entry)])
      (for-each (lambda (x)
                  (call (c-finalizer-fptr x) (c-finalizer-ptr x)
                        (c-finalizer-flag x) (c-finalizer-eptr x)))
                (cdr entry))
      (weak-cell-keep-set! c #f)))

  ;; The cells the guardian handed back since the last call, in its
  ;; order. One window per read: two drains must not interleave inside
  ;; the guardian. Kills nothing. A cell that is dead already
  ;; (finalizeWeak#) comes back too: kill-dead-cells! skips it.
  (define (drain-dead-cells!)
    (let loop ([acc '()])
      (disable-interrupts)
      (let ([c (the-guardian)])
        (enable-interrupts)
        (if c
            (loop (cons c acc))
            (reverse acc)))))

  ;; The key of cell c, or #f: dead (#!bwp), or c has no weak left.
  (define (cell-key c)
    (let* ([w (weak-cell-weak c)]
           [e (and w (weak-finalizers w))])
      (and e
           (let ([k (car e)])
             (and (not (bwp-object? k)) k)))))

  ;; Does some cell in cells (from drain-dead-cells!), not dead yet,
  ;; still have its key? Then the key may be one a resurrected thread
  ;; reaches (Note [Weak liveness]). For gc, at count 1 or more.
  (define (cells-undecided? cells)
    (exists (lambda (c) (and (not (weak-cell-dead? c)) (cell-key c) #t)) cells))

  ;; Registers each cell of cells again, for gc's re-decision: with
  ;; its key, or with itself when the key is dead. A dead cell is
  ;; skipped. The caller must not use cells after: a held cell would
  ;; keep other keys alive (Note [Weak liveness]). One window.
  (define (reregister-cells! cells)
    (disable-interrupts)
    (for-each (lambda (c)
                (unless (weak-cell-dead? c)
                  (let ([k (cell-key c)])
                    (if k (the-guardian k c) (the-guardian c c)))))
              cells)
    (enable-interrupts))

  ;; Kills w and every other weak on its key, when the key is still
  ;; there (the cell keeps it). Their cells, if any, are left to the
  ;; caller: they were handed back too. In a window.
  (define (kill-key-weaks! w)
    (let ([e (weak-entry w)])
      (when (and e (not (bwp-object? (car e))))
        (for-each unlink-weak! (hashtable-ref key-table (car e) '())))
      (unlink-weak! w)))

  ;; Kills the cells of drain-dead-cells! and their weaks, one window
  ;; per cell. A cell that is dead already is skipped, so a finalizer
  ;; is handed out once. The other weaks on the cell's key die too
  ;; (Note [Weak liveness]). Returns two lists, in the cells' order:
  ;; the Haskell finalizers, and the C work, (cell . C finalizers) for
  ;; each cell that has some, for run-c-work!. GHC's
  ;; scheduleFinalizers: gc runs the Haskell ones in one thread
  ;; (runFinalizerBatch).
  (define (kill-dead-cells! cells)
    (let loop ([cells cells] [fs '()] [work '()])
      (cond
        [(null? cells) (values (reverse fs) (reverse work))]
        [else
         (let ([c (car cells)])
           (disable-interrupts)
           (cond
             [(weak-cell-dead? c)
              (enable-interrupts)
              (loop (cdr cells) fs work)]
             [else
              (kill-key-weaks! (weak-cell-weak c))
              (let-values ([(f cs) (detach-cell! c)])
                (enable-interrupts)
                (loop (cdr cells)
                      (if f (cons f fs) fs)
                      (if (pair? cs) (cons (cons c cs) work) work)))]))])))

  ;; The C work of every live weak, for exit (GHC's runAllCFinalizers):
  ;; (cell . C finalizers) as in kill-dead-cells!, for each live cell
  ;; that has C finalizers. Each cell is detached, so its finalizers
  ;; never run twice. Its Haskell finalizer is dropped: it doesn't run
  ;; at exit. The order is the table's, not GHC's (D293). One window:
  ;; no thread changes the table meanwhile.
  (define (detach-live-c-work!)
    (disable-interrupts)
    (let-values ([(ks vss) (hashtable-entries key-table)])
      (let ([work
             (let entries ([vss (vector->list vss)] [work '()])
               (if (null? vss)
                   work
                   (entries (cdr vss)
                            (let weaks ([ws (car vss)] [work work])
                              (if (null? ws)
                                  work
                                  (let ([c (and (alive? (car ws)) (cell-of (car ws)))])
                                    (weaks (cdr ws)
                                           (if (and c (pair? (weak-cell-c-finalizers c)))
                                               (let-values ([(f cs) (detach-cell! c)])
                                                 (cons (cons c cs) work))
                                               work))))))))])
        (enable-interrupts)
        work)))

  ;; The Haskell finalizers of the keys found dead since the last
  ;; call, in the order the guardian gives them. Kills their weaks and
  ;; runs their C finalizers right away (not at the next collection).
  ;; For the tests: a program polls through gc's collection step.
  (define (take-dead-weaks!)
    (let-values ([(fs work) (kill-dead-cells! (drain-dead-cells!))])
      (for-each (lambda (entry) (run-c-work! entry call-c-finalizer)) work)
      fs))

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
           ;; The C work is inside the window (they nest), as GHC's
           ;; stg_finalizzeWeakzh: no switch between the detach and the
           ;; call, so the exit can't miss the finalizers.
           (run-c-work! (cons c cs) call-c-finalizer)
           (enable-interrupts)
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
