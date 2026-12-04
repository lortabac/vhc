;;; The MVar# primops (spec §8.3, docs/runtime.md). One procedure per
;;; primop, named by Note [Primop names] in (vhc backend names):
;;; takeMVar# is prim:takeMVar^.
;;;
;;; An MVar# is a record with one slot. A private marker in the slot
;;; means empty. Payloads are stored as they are: never forced, and
;;; unlifted ones too.
;;;
;;; M3 has one thread, so an op that would block is a deadlock (D231):
;;; an empty takeMVar# or readMVar#, or a full putMVar#, raises
;;; BlockedIndefinitelyOnMVar at once. The raise comes before any
;;; write, so the MVar is unchanged. M4 replaces the raise with a
;;; queue of blocked threads, and the collector raises it (D103).
;;;
;;; A failed try gives 0 and the fixnum 0 as the value (GHC: a dummy).
;;; A fixnum is a valid lifted value, so a stray seq on it is fine.
;;;
;;; Breaks of STYLE.md:
;;; - the procedures have no comment each: the names are GHC's, and
;;;   primops.txt says what they do;
;;; - the names are not kebab-case and have `:` and `^` (Note [Primop
;;;   names] in (vhc backend names)).
;;;
;;; The source is the same in both variants.
(library (vhc runtime mvar)
  (export prim:newMVar^ prim:takeMVar^ prim:readMVar^ prim:putMVar^
          prim:tryTakeMVar^ prim:tryPutMVar^ prim:tryReadMVar^ prim:isEmptyMVar^)
  (import (chezscheme) (vhc runtime exception))

  ;; An MVar#: value is the payload, or empty. M4 adds the queue.
  (define-record-type mvar
    (fields (mutable value))
    (nongenerative vhc:mvar)
    (sealed #t))

  ;; The empty marker's type. Private, so no Haskell value is eq? to
  ;; the marker, and the marker never leaves this library.
  (define-record-type mvar-empty
    (nongenerative vhc:mvar-empty)
    (sealed #t))

  ;; The empty marker (GHC's END_TSO_QUEUE in the value).
  (define empty (make-mvar-empty))

  (define (prim:newMVar^) (make-mvar empty))

  ;; Clears the slot, as GHC: the MVar keeps no reference.
  (define (prim:takeMVar^ m)
    (let ([v (mvar-value m)])
      (when (eq? v empty) (raise-blocked-on-mvar))
      (mvar-value-set! m empty)
      v))

  (define (prim:readMVar^ m)
    (let ([v (mvar-value m)])
      (when (eq? v empty) (raise-blocked-on-mvar))
      v))

  (define (prim:putMVar^ m v)
    (unless (eq? (mvar-value m) empty) (raise-blocked-on-mvar))
    (mvar-value-set! m v))

  (define (prim:tryTakeMVar^ m)
    (let ([v (mvar-value m)])
      (if (eq? v empty)
          (values 0 0)
          (begin
            (mvar-value-set! m empty)
            (values 1 v)))))

  (define (prim:tryPutMVar^ m v)
    (if (eq? (mvar-value m) empty)
        (begin
          (mvar-value-set! m v)
          1)
        0))

  (define (prim:tryReadMVar^ m)
    (let ([v (mvar-value m)])
      (if (eq? v empty) (values 0 0) (values 1 v))))

  (define (prim:isEmptyMVar^ m) (if (eq? (mvar-value m) empty) 1 0)))
