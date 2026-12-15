;;; Haskell exceptions and panics as Scheme conditions
;;; (docs/runtime.md).
;;;
;;; raise-haskell-exception is the one funnel for every Haskell
;;; exception (spec §8.6): raise#, raiseIO#, <<loop>> and the
;;; arithmetic raises all go through it. With a catch# frame on the
;;; current thread, it jumps to the frame's escape with a thrown
;;; record (thread.sls). control.sls does the rest. With no frame (a
;;; tool forcing a value, a test), it raises a &haskell-exception, with
;;; a &message.
;;;
;;; The runtime's own raises give base's values by name
;;; (raise-base-exception): the value of the mangled top-level symbol
;;; when base is loaded, else a placeholder symbol (NonTermination,
;;; divZero, ...). The payload is never forced here.
;;;
;;; A &haskell-panic is a different condition (stg_paniczh,
;;; stg_absentErrorzh). It is a plain Scheme raise: catch# never sees
;;; it, as GHC's barf can't be caught.
;;;
;;; It imports thread: so thread must never import this library.
;;;
;;; It is a trusted library (spec §2.3, Scope): define-condition-type
;;; is not in the checked subset. The checker uses only the header and
;;; types the exports from checker/prims/vhc-runtime-exception.scm.
;;; Keep the two in step. Exports are procedures or constants, never
;;; macros.
(library (vhc runtime exception)
  (export make-haskell-exception haskell-exception? haskell-exception-payload
          raise-haskell-exception raise-base-exception raise-non-termination
          raise-div-zero raise-overflow raise-underflow
          raise-blocked-on-mvar raise-blocked-on-stm raise-nested-atomically
          runtime-roots display-exception-name some-exception-dict-name
          flush-std-handles-name
          make-haskell-panic haskell-panic? haskell-panic-message
          raise-haskell-panic)
  (import (chezscheme) (vhc runtime thread))

  ;; &haskell-exception, a serious condition with a payload:
  ;; make-haskell-exception builds one, haskell-exception? tests for
  ;; one, haskell-exception-payload reads the payload.
  (define-condition-type &haskell-exception &serious
    make-haskell-exception haskell-exception?
    (payload haskell-exception-payload))

  ;; Raises the Haskell exception payload. message is the text a
  ;; Scheme-level catcher prints. With a catch# frame, jumps to the
  ;; innermost one. Else raises a &haskell-exception with a &message.
  ;; Never returns.
  (define (raise-haskell-exception payload message)
    (let ([frames (thread-handlers (current-thread))])
      (if (null? frames)
          (raise (condition (make-haskell-exception payload)
                            (make-message-condition message)))
          (let ([frame (car frames)])
            ((handler-frame-escape frame) (make-thrown frame payload message))))))

  ;; Raises base's value named name (a mangled symbol, Note [Mangled
  ;; names] in (vhc backend names)) when it is bound, else
  ;; placeholder. Looked up at each raise: a raise is rare.
  (define (raise-base-exception name placeholder message)
    (raise-haskell-exception
     (if (top-level-bound? name) (top-level-value name) placeholder)
     message))

  ;; base's names the runtime uses. Literals: the runtime can't
  ;; import the backend. tests/unit/names.ss checks them.
  (define non-termination-name
    'ghc-internal:GHC.Internal.Control.Exception.Base.nonTermination)
  (define div-zero-name 'ghc-internal:GHC.Internal.Exception.Type.divZeroException)
  (define overflow-name 'ghc-internal:GHC.Internal.Exception.Type.overflowException)
  (define underflow-name 'ghc-internal:GHC.Internal.Exception.Type.underflowException)
  (define nested-atomically-name
    'ghc-internal:GHC.Internal.Control.Exception.Base.nestedAtomically)
  (define blocked-mvar-name
    'ghc-internal:GHC.Internal.IO.Exception.blockedIndefinitelyOnMVar)
  (define blocked-stm-name
    'ghc-internal:GHC.Internal.IO.Exception.blockedIndefinitelyOnSTM)

  ;; The class op displayException (its selector) and the Exception
  ;; SomeException dictionary. control.sls looks up their values to
  ;; print an uncaught exception.
  (define display-exception-name
    'ghc-internal:GHC.Internal.Exception.Type.displayException)
  (define some-exception-dict-name
    'ghc-internal:GHC.Internal.Exception.Type.$fExceptionSomeException)

  ;; base's IO action that flushes stdout and stderr. rts's
  ;; flush-std-handles! runs it at exit.
  (define flush-std-handles-name
    'ghc-internal:GHC.Internal.TopHandler.flushStdHandles)

  ;; The mangled names the runtime looks up, for the roots (D99,
  ;; S05.T06). In load order: the closure loads their modules in this
  ;; order (D247 (2)).
  (define runtime-roots
    (list nested-atomically-name non-termination-name
          some-exception-dict-name display-exception-name
          div-zero-name overflow-name underflow-name
          blocked-mvar-name blocked-stm-name flush-std-handles-name))

  ;; Raises NonTermination: <<loop>>, a thunk forced while it runs.
  (define (raise-non-termination)
    (raise-base-exception non-termination-name 'NonTermination "<<loop>>"))

  ;; Raises the divide-by-zero exception: message "divide by zero".
  ;; The primops' quot and rem raise it.
  (define (raise-div-zero)
    (raise-base-exception div-zero-name 'divZero "divide by zero"))

  ;; Raises the overflow exception: message "arithmetic overflow"
  ;; (GHC's show of Overflow). raiseOverflow# calls it.
  (define (raise-overflow)
    (raise-base-exception overflow-name 'overflow "arithmetic overflow"))

  ;; Raises the underflow exception: message "arithmetic underflow".
  ;; raiseUnderflow# calls it.
  (define (raise-underflow)
    (raise-base-exception underflow-name 'underflow "arithmetic underflow"))

  ;; Raises BlockedIndefinitelyOnMVar. Unused now: MVar ops block
  ;; (D272). Deadlock detection will raise it (D272 (7)).
  (define (raise-blocked-on-mvar)
    (raise-base-exception blocked-mvar-name 'BlockedIndefinitelyOnMVar
                          "thread blocked indefinitely in an MVar operation"))

  ;; Raises BlockedIndefinitelyOnSTM: a retry# that reaches atomically#.
  (define (raise-blocked-on-stm)
    (raise-base-exception blocked-stm-name 'BlockedIndefinitelyOnSTM
                          "thread blocked indefinitely in an STM transaction"))

  ;; Raises NestedAtomically: atomically# inside a transaction.
  (define (raise-nested-atomically)
    (raise-base-exception nested-atomically-name 'NestedAtomically
                          "Control.Concurrent.STM.atomically was nested"))

  ;; &haskell-panic, serious, with a message (a string). Not a
  ;; &haskell-exception: catch# lets it through.
  (define-condition-type &haskell-panic &serious
    make-haskell-panic haskell-panic?
    (message haskell-panic-message))

  ;; Raises a &haskell-panic with message, and a &message with the
  ;; same text. Never looks at the frames. Never returns.
  (define (raise-haskell-panic message)
    (raise (condition (make-haskell-panic message)
                      (make-message-condition message)))))
