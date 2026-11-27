;;; Haskell exceptions as Scheme conditions (docs/runtime.md).
;;;
;;; A &haskell-exception is serious and holds a payload. The runtime
;;; raises it with a &message too, so the text shows up in
;;; display-condition. M2 payloads are placeholders:
;;;   NonTermination   <<loop>> (a thunk forced while it runs)
;;;   divZero overflow underflow   arithmetic
;;;   a string         a panic message
;;;
;;; It is a trusted library (spec §2.3, Scope): define-condition-type
;;; is not in the checked subset. The checker uses only the header and
;;; types the exports from checker/prims/vhc-runtime-exception.scm.
;;; Keep the two in step. Exports are procedures, never macros.
(library (vhc runtime exception)
  (export make-haskell-exception haskell-exception? haskell-exception-payload
          raise-haskell-exception raise-div-zero raise-overflow raise-underflow)
  (import (chezscheme))

  ;; &haskell-exception, a serious condition with a payload:
  ;; make-haskell-exception builds one, haskell-exception? tests for
  ;; one, haskell-exception-payload reads the payload.
  (define-condition-type &haskell-exception &serious
    make-haskell-exception haskell-exception?
    (payload haskell-exception-payload))

  ;; Raises a &haskell-exception with payload, and a &message with
  ;; message. Never returns.
  (define (raise-haskell-exception payload message)
    (raise (condition (make-haskell-exception payload)
                      (make-message-condition message))))

  ;; Raises the divide-by-zero exception: payload divZero, message
  ;; "divide by zero". The primops' quot and rem raise it.
  (define (raise-div-zero)
    (raise-haskell-exception 'divZero "divide by zero"))

  ;; Raises the overflow exception: payload overflow, message
  ;; "arithmetic overflow" (GHC's show of Overflow). raiseOverflow#
  ;; calls it.
  (define (raise-overflow)
    (raise-haskell-exception 'overflow "arithmetic overflow"))

  ;; Raises the underflow exception: payload underflow, message
  ;; "arithmetic underflow". raiseUnderflow# calls it.
  (define (raise-underflow)
    (raise-haskell-exception 'underflow "arithmetic underflow")))
