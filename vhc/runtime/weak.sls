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
;;; M4: finalizeWeak#, addCFinalizerToWeak# and take-dead-weaks! need
;;; an interrupt guard (GHC's LOCK_CLOSURE). Use disable-interrupts,
;;; not with-interrupts-disabled (a dynamic-wind). A C finalizer that
;;; raises leaves the rest of its cell and of the queue: M4's handler
;;; guards each cell.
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

  ;; Kills cell c: marks it dead, runs its C finalizers (newest
  ;; first), clears it. Returns its Haskell finalizer or #f. The order
  ;; is GHC's: dead first, then C.
  (define (kill-cell! c)
    (let ([f (weak-cell-finalizer c)]
          [cs (weak-cell-c-finalizers c)])
      (weak-cell-dead?-set! c #t)
      (weak-cell-weak-set! c #f)
      (weak-cell-finalizer-set! c #f)
      (weak-cell-c-finalizers-set! c '())
      (for-each (lambda (x)
                  (call-c-finalizer (c-finalizer-fptr x) (c-finalizer-ptr x)
                                    (c-finalizer-flag x) (c-finalizer-eptr x)))
                cs)
      (weak-cell-keep-set! c #f)
      f))

  ;; The Haskell finalizers of the keys found dead since the last
  ;; call, in the order the guardian gives them. Kills their weaks and
  ;; runs their C finalizers. A cell that finalizeWeak# killed is
  ;; skipped, so a finalizer is handed out once. GHC's
  ;; scheduleFinalizers: M4 runs the list in one thread
  ;; (runFinalizerBatch).
  (define (take-dead-weaks!)
    (let loop ([acc '()])
      (let ([c (the-guardian)])
        (cond
          [(not c) (reverse acc)]
          [(weak-cell-dead? c) (loop acc)]
          [else
           (unlink-weak! (weak-cell-weak c))
           (let ([f (kill-cell! c)])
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
      (new-cell! k w f)
      (add-weak! k w)
      w))

  (define (prim:mkWeakNoFinalizer^ k v)
    (let ([w (make-weak (ephemeron-cons k v) #f)])
      (add-weak! k w)
      w))

  ;; A weak with no cell gets one now: the guardian must see the key.
  (define (prim:addCFinalizerToWeak^ fptr ptr flag eptr w)
    (if (not (alive? w))
        0
        (let* ([e (weak-entry w)]
               [c (or (cell-of w) (new-cell! (car e) w #f))])
          (weak-cell-c-finalizers-set!
           c (cons (make-c-finalizer fptr ptr flag eptr) (weak-cell-c-finalizers c)))
          (weak-cell-keep-set! c (cdr e))
          1)))

  ;; GHC gives w as the filler when dead; we give 0.
  (define (prim:deRefWeak^ w)
    (if (alive? w)
        (values 1 (cdr (weak-entry w)))
        (values 0 0)))

  (define (prim:finalizeWeak^ w)
    (if (not (alive? w))
        (values 0 0)
        (let ([c (cell-of w)])
          (unlink-weak! w)
          (let ([f (and c (kill-cell! c))])
            (if f (values 1 f) (values 0 0))))))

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
