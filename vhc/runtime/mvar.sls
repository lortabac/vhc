;;; The MVar# primops (spec §8.3, docs/runtime.md). One procedure per
;;; primop, named by Note [Primop names] in (vhc backend names):
;;; takeMVar# is prim:takeMVar^.
;;;
;;; An MVar# is a record with one slot and a queue of blocked threads.
;;; A private marker in the slot means empty. Payloads are stored as
;;; they are: never forced, and unlifted ones too.
;;;
;;; An op that can't go on blocks the thread (sched's block!): GHC's
;;; protocol, see Note [MVar queue]. A deadlock is not found here:
;;; with nothing left to run, sched raises a Chez error (D272).
;;;
;;; A failed try gives 0 and the fixnum 0 as the value (GHC: a dummy).
;;; A fixnum is a valid lifted value, so a stray seq on it is fine.
;;;
;;; Breaks of STYLE.md:
;;; - the procedures have no comment each: the names are GHC's, and
;;;   primops.txt says what they do;
;;; - the names are not kebab-case and have `:` and `^` (Note [Primop
;;;   names] in (vhc backend names));
;;; - mutable fields that hold a record or #f (head, tail, next, the
;;;   waiter's thread and value): the queue is intrusive, as GHC's;
;;; - a symbol tag in the waiter's kind ('take, 'read, 'put): it is
;;;   GHC's why_blocked plus the op, and a record per kind would cost
;;;   an allocation at each block (as thread.sls's blocked-on tags);
;;; - work at load: it gives sched remove-from-mvar-queue! (Note [MVar
;;;   queue]).
;;;
;;; The source is the same in both variants.
(library (vhc runtime mvar)
  (export prim:newMVar^ prim:takeMVar^ prim:readMVar^ prim:putMVar^
          prim:tryTakeMVar^ prim:tryPutMVar^ prim:tryReadMVar^ prim:isEmptyMVar^
          ;; For throwTo
          remove-from-mvar-queue!
          ;; For the tests
          mvar-queue-length)
  (import (chezscheme)
          (vhc runtime thread)
          (only (vhc runtime sched) block! wake! set-mvar-remove-hook!))

  #| Note [MVar queue]

  A port of GHC 9.14.1's protocol (rts/PrimOps.cmm, stg_takeMVarzh
  and friends). Each MVar has one FIFO queue of waiters (GHC's
  StgMVarTSOQueue). A waiter has the thread, what it does (take,
  read, put) and, for a put, the value.

  - An empty MVar's queue holds readers and takers, readers first. A
    full MVar's queue holds putters.
  - readMVar# on empty pushes its waiter at the front, as GHC does. So
    readers wake newest first. This is GHC's order: don't make it
    FIFO.
  - A take on a full MVar does the first putter's put: the MVar gets
    its value and stays full, and the putter is woken.
  - A put on an empty MVar wakes every reader at the head with the
    value, then hands it to the first taker: the MVar stays empty. With
    no taker, the value is stored.
  - Woken threads go to the back of the run queue. The waker keeps
    running (GHC's tryWakeupThread). A woken thread got its value
    already: it never competes for the MVar again (no barging).

  A blocked thread's blocked-on is its own waiter (GHC's _link). A
  waiter is live while its thread's blocked-on is still that waiter.
  A waiter that is not live is stale: the walks skip and drop it. A
  stale waiter comes from the tool reset only: reset-scheduler!
  clears main's blocked-on and leaves its waiter in the queue.

  remove-from-mvar-queue! is GHC's removeFromMVarBlockedQueue, for
  throwTo (Note [Removing a blocked thread] in (vhc runtime sched)).
  It unlinks a live waiter for real, so no tombstone keeps the thread
  reachable through a live MVar (D103), and a timeout loop on a
  never-filled MVar doesn't grow the queue. sched calls it through a
  hook that this library sets at load (set-mvar-remove-hook!): sched
  can't import mvar, mvar imports sched. block!'s entry uses it to
  take back a waiter it has just queued (Note [Delivery] in (vhc
  runtime sched)).

  Each blocking op passes block! a resume that runs the op again, as
  GHC's stg_block_takemvar, stg_block_readmvar and stg_block_putmvar
  return frames do. An async exception takes the thread off the queue
  (its put's value is dropped with the waiter), and a resumed thread
  must then do the op from the start (D278 (1)).

  Windows: the body of each primop that writes is one disable/enable
  pair (D109, D236 (2)); tryReadMVar# and isEmptyMVar# read one field
  and need none. Nothing in a window raises: making a waiter only
  defers a collect request, and wake! only sees live waiters. block!
  is called in tail position with the count at exactly 1 (Note
  [Windows in sched]), the waiter already queued. So the caller's
  count must be 0.

  D103: only the MVar's queue holds a blocked thread (thread ->
  waiter -> MVar is a cycle the collector can drop whole). The run
  queue never holds a blocked thread, and main is held weakly.
  |#

  ;; An MVar#: value is the payload, or empty. head and tail are the
  ;; first and last waiter, #f when the queue is empty.
  (define-record-type mvar
    (fields (mutable value) (mutable head) (mutable tail))
    (nongenerative vhc:mvar-2)
    (sealed #t))

  ;; A blocked op on an MVar. thread is #f once removed by the hook.
  ;; kind is 'take, 'read or 'put. value is the put's value, else #f.
  ;; next is the next waiter, or #f.
  (define-record-type waiter
    (fields (mutable thread) mvar kind (mutable value) (mutable next))
    (nongenerative vhc:mvar-waiter)
    (sealed #t))

  ;; The empty marker's type. Private, so no Haskell value is eq? to
  ;; the marker, and the marker never leaves this library.
  (define-record-type mvar-empty
    (nongenerative vhc:mvar-empty)
    (sealed #t))

  ;; The empty marker (GHC's END_TSO_QUEUE in the value).
  (define empty (make-mvar-empty))

  ;;; The queue
  ;;; All of these run with interrupts off.

  ;; Is w still waited on? See Note [MVar queue].
  (define (live? w)
    (let ([t (waiter-thread w)])
      (and t (eq? (thread-blocked-on t) w))))

  (define (push-back! m w)
    (let ([old-tail (mvar-tail m)])
      (if old-tail
          (waiter-next-set! old-tail w)
          (mvar-head-set! m w))
      (mvar-tail-set! m w)))

  (define (push-front! m w)
    (let ([old-head (mvar-head m)])
      (waiter-next-set! w old-head)
      (mvar-head-set! m w)
      (unless old-head (mvar-tail-set! m w))))

  ;; Unlinks waiters from the head until a live one, and gives it. #f
  ;; if none is left. A loop, not a recursion in the caller's frames.
  (define (pop-live! m)
    (let ([w (mvar-head m)])
      (and w
           (let ([next (waiter-next w)])
             (mvar-head-set! m next)
             (unless next (mvar-tail-set! m #f))
             (waiter-next-set! w #f)
             (if (live? w) w (pop-live! m))))))

  ;; Queues the current thread on m with push!, and blocks it. The
  ;; wake value is the primop's result. Count exactly 1 at entry.
  ;; resume runs the primop again (Note [MVar queue]).
  (define (block-on! m kind v status push! resume)
    (let ([w (make-waiter (current-thread) m kind v #f)])
      (push! m w)
      (block! w status resume)))

  ;; After a take: the first putter's put, else empty.
  (define (refill! m)
    (let ([w (pop-live! m)])
      (if w
          (begin
            (mvar-value-set! m (waiter-value w))
            (waiter-value-set! w #f)
            (wake! (waiter-thread w) 0))
          (mvar-value-set! m empty))))

  ;; A put of v on empty m: every reader at the head, then the first
  ;; taker, gets v. With no taker, m holds v.
  (define (deliver! m v)
    (let loop ()
      (let ([w (pop-live! m)])
        (cond
          [(not w) (mvar-value-set! m v)]
          [else
           (wake! (waiter-thread w) v)
           (when (eq? (waiter-kind w) 'read) (loop))]))))

  ;; Unlinks w from m's queue, and fixes the tail.
  (define (unlink! m w)
    (let loop ([prev #f] [p (mvar-head m)])
      (cond
        [(not p) (void)]
        [(eq? p w)
         (if prev
             (waiter-next-set! prev (waiter-next w))
             (mvar-head-set! m (waiter-next w)))
         (when (eq? (mvar-tail m) w) (mvar-tail-set! m prev))
         (waiter-next-set! w #f)]
        [else (loop p (waiter-next p))])))

  ;;; Primops

  (define (prim:newMVar^) (make-mvar empty #f #f))

  ;; Clears the slot, as GHC: the MVar keeps no reference.
  (define (prim:takeMVar^ m)
    (disable-interrupts)
    (let ([v (mvar-value m)])
      (if (eq? v empty)
          (block-on! m 'take #f status-blocked-on-mvar push-back!
                     (lambda () (prim:takeMVar^ m)))
          (begin
            (refill! m)
            (enable-interrupts)
            v))))

  (define (prim:readMVar^ m)
    (disable-interrupts)
    (let ([v (mvar-value m)])
      (if (eq? v empty)
          (block-on! m 'read #f status-blocked-on-mvar-read push-front!
                     (lambda () (prim:readMVar^ m)))
          (begin
            (enable-interrupts)
            v))))

  ;; Gives 0, the State#-only result.
  (define (prim:putMVar^ m v)
    (disable-interrupts)
    (if (eq? (mvar-value m) empty)
        (begin
          (deliver! m v)
          (enable-interrupts)
          0)
        (block-on! m 'put v status-blocked-on-mvar push-back!
                   (lambda () (prim:putMVar^ m v)))))

  (define (prim:tryTakeMVar^ m)
    (disable-interrupts)
    (let ([v (mvar-value m)])
      (if (eq? v empty)
          (begin
            (enable-interrupts)
            (values 0 0))
          (begin
            (refill! m)
            (enable-interrupts)
            (values 1 v)))))

  (define (prim:tryPutMVar^ m v)
    (disable-interrupts)
    (if (eq? (mvar-value m) empty)
        (begin
          (deliver! m v)
          (enable-interrupts)
          1)
        (begin
          (enable-interrupts)
          0)))

  (define (prim:tryReadMVar^ m)
    (let ([v (mvar-value m)])
      (if (eq? v empty) (values 0 0) (values 1 v))))

  (define (prim:isEmptyMVar^ m) (if (eq? (mvar-value m) empty) 1 0))

  ;;; For throwTo and the tests

  ;; GHC's removeFromMVarBlockedQueue. If t waits in an MVar's queue
  ;; (a live waiter), unlinks it and gives #t: t stays blocked, and
  ;; the caller wakes it. Else #f: the op already committed (t was
  ;; woken with its value), or t is not blocked on an MVar. For a put,
  ;; the value is dropped. Call it with interrupts off. See Note
  ;; [Removing a blocked thread] in (vhc runtime sched).
  (define (remove-from-mvar-queue! t)
    (let ([w (thread-blocked-on t)])
      (if (and (waiter? w) (eq? (waiter-thread w) t))
          (begin
            (unlink! (waiter-mvar w) w)
            (waiter-thread-set! w #f)
            (waiter-value-set! w #f)
            #t)
          #f)))

  ;; The number of waiters in m's queue, stale ones too.
  (define (mvar-queue-length m)
    (let loop ([w (mvar-head m)] [n 0])
      (if w (loop (waiter-next w) (+ n 1)) n)))

  ;;; At load

  (set-mvar-remove-hook! remove-from-mvar-queue!))
