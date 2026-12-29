;;; killThread# (spec §8.2, §8.6, docs/runtime.md): GHC's throwTo.
;;; The delivery itself is sched's (Note [Delivery] in (vhc runtime
;;; sched)). Here are GHC's rules for the thrower's side
;;; (rts/Exception.cmm stg_killThreadzh, rts/RaiseAsync.c throwTo and
;;; throwToMsg): see Note [Throwing].
;;;
;;; Breaks of STYLE.md:
;;; - names with `:` and `^` (Note [Primop names] in (vhc backend
;;;   names)).
;;; The source is the same in both variants.
(library (vhc runtime async)
  (export prim:killThread^)
  (import (chezscheme)
          (vhc runtime thread)
          (only (vhc runtime sched)
                throw-to-self! raise-in! queue-throwto! block!
                interruptible-now? has-handler-frame?))

  #| Note [Throwing]

  A port of GHC 9.14.1's throwToMsg (rts/RaiseAsync.c, check_target),
  with one capability. One window per call, GHC's cases in order:

  1. The target is the current thread: throw-to-self! (stg_killMyself).
  2. It finished or died: 0.
  3. Its first entry is raised (Note [Delivery] in (vhc runtime
     sched)): GHC raised already, so the target is masked now, or dead
     if it has no frame. No frame (STM frames don't count: GHC's
     raise aborted the transaction): 0. Else as 6.
  4. A safe or interruptible C call (10, 11): the entry goes in the
     target's pending and the thrower blocks, as 6, whatever the mask
     (RaiseAsync.c: BlockedOnCCall; without THREADED_RTS
     BlockedOnCCall_Interruptible is the same). The target's leave
     hook delivers it when the call returns, if the target is
     unmasked then (Note [Safe calls] in (vhc runtime sched)). An
     unknown status (7, 13): a Chez error.
  5. It can take the exception now (sched's interruptible-now?: mask
     0, or mask 2 and an interruptible block; inside a transaction
     too, which the delivery aborts): raise-in!, 0. A blackhole wait
     is interruptible at mask 0 only (RaiseAsync.c:
     BlockedOnBlackHole). A retry wait (6) is interruptible as an
     MVar op: stm's hook takes the thread off its TVar queues.
  6. Else (mask 1; mask 2 and runnable or on a blackhole): the entry
     goes in the target's pending, and the thrower blocks on it with
     status 12 (blockedThrowTo, stg_block_throwto). It is held only
     by that entry (D103).

  A blocked thrower wakes with 0 when the target takes its entry
  (deliver-pending!) or ends (thread-exit!). It can itself be killed
  while blocked (12 is interruptible): the hook takes its entry out of
  the target's pending. If it is resumed (a frozen thunk forced
  again), its resume runs killThread# again, as stg_block_throwto's frame does.
  |#

  ;; The text a Scheme-level catcher prints, as control's raise#.
  (define kill-message "Haskell exception")

  ;; killThread# t e s: raises e in t (Note [Throwing]). e is not
  ;; forced (GHC doesn't enter it). Gives 0. Count 0 at entry.
  (define (prim:killThread^ target e)
    (if (eq? target (current-thread))
        (throw-to-self! e kill-message)
        (begin
          (disable-interrupts)
          (let ([status (thread-status target)])
            (cond
              [(or (= status status-finished) (= status status-died))
               (enable-interrupts)
               0]
              [(raised-first? target)
               (if (not (has-handler-frame? target))
                   (begin (enable-interrupts) 0)
                   (block-thrower! target e))]
              [(not (known-status? status))
               (all-interrupts-on!)
               (error 'prim:killThread^ "throwTo a thread in an unknown state"
                      (thread-id target) status)]
              [(or (= status status-blocked-on-foreign-call)
                   (= status status-blocked-on-foreign-call-interruptible))
               (block-thrower! target e)]
              [(interruptible-now? target status)
               (raise-in! target (current-thread) e kill-message)
               (enable-interrupts)
               0]
              [else (block-thrower! target e)])))))

  ;; Is the first pending entry of t raised?
  (define (raised-first? t)
    (let ([pending (thread-pending t)])
      (and (pair? pending) (throwto-msg-raised? (car pending)))))

  ;; The statuses throwTo handles (thread's status-* codes): running,
  ;; the MVar ops, a blackhole, read, write, delay, STM, a C call,
  ;; throwTo.
  (define (known-status? status)
    (case status
      [(0 1 2 3 4 5 6 10 11 12 14) #t]
      [else #f]))

  ;; Cases 4 and 6: queues e for target and blocks the current thread
  ;; on the entry, status 12. Count 1 (the window of prim:killThread^).
  ;; Gives block!'s value: 0 when woken. resume runs killThread# again
  ;; (stg_block_throwto).
  (define (block-thrower! target e)
    (let ([entry (queue-throwto! target (current-thread) e kill-message)])
      (block! entry status-blocked-on-msg-throw-to
              (lambda () (prim:killThread^ target e))))))
