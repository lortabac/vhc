;;; Small primops with no other home: the arithmetic raises, pointer
;;; equality, dataToTag, the stubs by policy and one RTS entry (spec
;;; §8.3, docs/runtime.md). One procedure
;;; per primop, named by Note [Primop names] in (vhc backend names):
;;; raiseDivZero# is prim:raiseDivZero^.
;;;
;;; State# is erased (docs/runtime.md, The contract): the raises take
;;; no argument and never return.
;;;
;;; reallyUnsafePtrEquality# is eq?. It differs from GHC both ways:
;;; - write-back can swap one of two references to a thunk for its
;;;   value, so it can say 0 where GHC says 1. GHC allows that;
;;; - two equal fixnum values (I# 5, C# 'a', a nullary constructor)
;;;   give 1, where GHC usually says 0. Harmless: they are equal
;;;   immutable values.
;;;
;;; dataToTagSmall# and dataToTagLarge# are data->tag (aliases), so
;;; codegen can use the name rule with no special case.
;;;
;;; delay#, waitRead# and waitWrite# are the one-thread versions: they
;;; block the whole process (M4's scheduler replaces them). The two
;;; waits call libc poll through foreign-call. POLLIN, POLLOUT and
;;; EINTR come from (vhc runtime platform).
;;;
;;; The stubs by policy do what GHC's non-profiling, non-threaded RTS
;;; does: no cost centres, no eventlog, no IPE table. See the section
;;; below.
;;;
;;; Breaks of STYLE.md:
;;; - the procedures have no comment each: the names are GHC's, and
;;;   primops.txt says what they do;
;;; - the names are not kebab-case and have `:` and `^` (Note [Primop
;;;   names] in (vhc backend names)).
;;;
;;; The source is the same in both variants.
(library (vhc runtime primops-misc)
  (export
    ;; Raises
    prim:raiseDivZero^ prim:raiseOverflow^ prim:raiseUnderflow^
    ;; Pointer equality
    prim:reallyUnsafePtrEquality^
    ;; Tags
    prim:dataToTagSmall^ prim:dataToTagLarge^
    ;; Stubs by policy
    prim:getCCSOf^ prim:getCurrentCCS^ prim:clearCCS^
    prim:traceEvent^ prim:traceMarker^ prim:traceBinaryEvent^
    prim:whereFrom^ prim:annotateStack^
    prim:prefetchByteArray0^ prim:prefetchByteArray1^
    prim:prefetchByteArray2^ prim:prefetchByteArray3^
    prim:prefetchMutableByteArray0^ prim:prefetchMutableByteArray1^
    prim:prefetchMutableByteArray2^ prim:prefetchMutableByteArray3^
    prim:prefetchAddr0^ prim:prefetchAddr1^
    prim:prefetchAddr2^ prim:prefetchAddr3^
    prim:prefetchValue0^ prim:prefetchValue1^
    prim:prefetchValue2^ prim:prefetchValue3^
    ;; Delay and wait
    prim:delay^ prim:waitRead^ prim:waitWrite^
    ;; RTS entries
    rts:reallyUnsafePtrEqualityUpToTag)
  (import (chezscheme)
          (vhc runtime exception)
          (vhc runtime data)
          (only (vhc runtime ffi) foreign-call current-errno set-current-errno!)
          (only (vhc runtime apply) apply1)
          (only (vhc runtime thunk) whnf)
          (only (vhc runtime platform) pollin pollout const-eintr))

  ;;; Raises

  (define (prim:raiseDivZero^) (raise-div-zero))
  (define (prim:raiseOverflow^) (raise-overflow))
  (define (prim:raiseUnderflow^) (raise-underflow))

  ;;; Pointer equality

  (define (prim:reallyUnsafePtrEquality^ a b) (if (eq? a b) 1 0))

  ;;; Tags

  (define prim:dataToTagSmall^ data->tag)
  (define prim:dataToTagLarge^ data->tag)

  ;;; Stubs by policy
  ;;; Each does what GHC's non-profiling, non-threaded RTS does.
  ;;; - No cost centres: getCCSOf# and getCurrentCCS# give NULL (0).
  ;;;   base reads NULL as an empty stack.
  ;;; - No eventlog: the trace ops do nothing.
  ;;; - No IPE table: whereFrom# gives 0 and writes nothing.
  ;;; - Prefetch is a cache hint: nothing to do.
  ;;; primops.txt marks some of these no_effect: a duplicated or dropped
  ;;; one changes nothing visible.

  (define (prim:getCCSOf^ x) 0)
  (define (prim:getCurrentCCS^ x) 0)

  ;; Tail call of io, so its one value goes straight up. io is forced
  ;; first: lowering never forces the lifted args of a primop.
  (define (prim:clearCCS^ io) (apply1 (whnf io) 0))

  (define (prim:traceEvent^ addr) (void))
  (define (prim:traceMarker^ addr) (void))
  (define (prim:traceBinaryEvent^ addr n) (void))

  (define (prim:whereFrom^ x addr) 0)

  ;; Pushes no frame: b is ignored and never forced. Tail call, as
  ;; clearCCS#.
  (define (prim:annotateStack^ b io) (apply1 (whnf io) 0))

  (define (prim:prefetchByteArray0^ ba i) (void))
  (define (prim:prefetchByteArray1^ ba i) (void))
  (define (prim:prefetchByteArray2^ ba i) (void))
  (define (prim:prefetchByteArray3^ ba i) (void))
  (define (prim:prefetchMutableByteArray0^ mba i) (void))
  (define (prim:prefetchMutableByteArray1^ mba i) (void))
  (define (prim:prefetchMutableByteArray2^ mba i) (void))
  (define (prim:prefetchMutableByteArray3^ mba i) (void))
  (define (prim:prefetchAddr0^ a i) (void))
  (define (prim:prefetchAddr1^ a i) (void))
  (define (prim:prefetchAddr2^ a i) (void))
  (define (prim:prefetchAddr3^ a i) (void))
  (define (prim:prefetchValue0^ x) (void))
  (define (prim:prefetchValue1^ x) (void))
  (define (prim:prefetchValue2^ x) (void))
  (define (prim:prefetchValue3^ x) (void))

  ;;; Delay and wait
  ;;; One thread: each call blocks the process until it is done.

  ;; Sleeps us microseconds. Zero or less returns at once, as GHC's.
  ;; It sleeps until a deadline on the monotonic clock: after an early
  ;; wake-up (a signal) it sleeps again for the rest.
  (define (prim:delay^ us)
    (when (> us 0)
      (let ([deadline (add-duration (current-time 'time-monotonic)
                                    (make-time 'time-duration
                                               (* 1000 (remainder us 1000000))
                                               (quotient us 1000000)))])
        (let loop ()
          (let ([now (current-time 'time-monotonic)])
            (when (time<? now deadline)
              (sleep (time-difference deadline now))
              (loop)))))))

  (define c-poll (foreign-call "poll" '(unlifted word int32) 'int32))

  ;; Waits until fd is ready for events (POLLIN or POLLOUT). No
  ;; timeout. A negative fd raises a Chez error (GHC exits). Retries
  ;; on EINTR only. Any other error returns: poll can't wait on that
  ;; fd, and the next read or write reports it.
  ;;
  ;; poll goes through foreign-call, so its errno lands in the cache
  ;; (Note [errno] in (vhc runtime ffi)). The cache is read right
  ;; after poll, in a window (Note [Interrupt windows] in (vhc runtime
  ;; primops-bytearray)): else a handler that makes a foreign call
  ;; could replace it first. The lazy lookups are done before, by a
  ;; poll of no fds that returns at once. The loop is outside the
  ;; window, so handlers run between two tries. The caller's errno is
  ;; restored at the end: in GHC the scheduler's poll doesn't touch
  ;; the thread's errno. A raise from a handler between two tries
  ;; skips the restore, so the cache keeps poll's EINTR. Fine in M3
  ;; (no handler raises); M4's scheduler replaces this anyway.
  (define (wait-fd fd events)
    (when (< fd 0)
      (assertion-violation 'wait-fd "negative file descriptor" fd))
    (let ([pfd (make-bytevector 8 0)]
          [saved (current-errno)])
      (bytevector-s32-native-set! pfd 0 fd)
      (bytevector-u16-native-set! pfd 4 events)
      (c-poll pfd 0 0)
      (let loop ()
        (disable-interrupts)
        (let ([retry? (and (< (c-poll pfd 1 -1) 0)
                           (= (current-errno) const-eintr))])
          (enable-interrupts)
          (when retry? (loop))))
      (set-current-errno! saved)))

  (define (prim:waitRead^ fd) (wait-fd fd pollin))
  (define (prim:waitWrite^ fd) (wait-fd fd pollout))

  ;;; RTS entries

  ;; Pointer equality that ignores the tag bits: the same as eq? here.
  ;; Called by primcall from GHC.Internal.Heap.Closures.
  (define (rts:reallyUnsafePtrEqualityUpToTag a b) (if (eq? a b) 1 0)))
