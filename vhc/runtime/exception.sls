;;; Haskell exceptions and panics as Scheme conditions
;;; (docs/runtime.md).
;;;
;;; raise-haskell-exception is the one funnel for every Haskell
;;; exception (spec §8.6): raise#, raiseIO#, <<loop>> and the
;;; arithmetic raises all go through it. With a catch# frame on the
;;; current thread, it writes the frame's mask, then jumps to the
;;; frame's escape with a thrown record (thread.sls). control.sls
;;; does the rest. With no frame (a tool forcing a value, a test), it
;;; raises a &haskell-exception, with a &message.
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
          raise-haskell-exception raise-haskell-exception-in-window
          take-landing-window!
          raise-base-exception raise-non-termination
          raise-div-zero raise-overflow raise-underflow
          raise-blocked-on-mvar raise-blocked-on-stm raise-nested-atomically
          blocked-on-mvar-value blocked-on-stm-value non-termination-value
          blocked-on-mvar-message blocked-on-stm-message non-termination-message
          runtime-roots display-exception-name some-exception-dict-name
          flush-std-handles-name stack-overflow-name allocation-limit-exceeded-name
          run-finalizer-batch-name run-handlers-ptr-name
          no-matching-continuation-prompt-name run-io-name run-non-io-name
          make-haskell-panic haskell-panic? haskell-panic-message
          raise-haskell-panic
          atomically-frame-tag catch-stm-frame-tag catch-retry-frame-tag stm-frame?
          stm-rerun-mark)
  (import (chezscheme) (vhc runtime thread))

  ;; The STM frame tags (stm.sls). atomically#, catchSTM# and
  ;; catchRetry# push a handler-frame with one of these in the handler
  ;; slot, as GHC has ATOMICALLY_FRAME, CATCH_STM_FRAME and
  ;; CATCH_RETRY_FRAME. A private record, so no handler (a Haskell
  ;; value, a tool's lambda or symbol) is eq? to a tag. name is for
  ;; printing only.
  (define-record-type stm-frame-tag
    (fields name)
    (nongenerative vhc:stm-frame-tag)
    (sealed #t))

  (define atomically-frame-tag (make-stm-frame-tag 'atomically))
  (define catch-stm-frame-tag (make-stm-frame-tag 'catch-stm))
  (define catch-retry-frame-tag (make-stm-frame-tag 'catch-retry))

  ;; Is frame (a handler-frame) one of the STM frames?
  (define (stm-frame? frame)
    (stm-frame-tag? (handler-frame-handler frame)))

  ;; The re-run marker's type. Private, as stm-frame-tag.
  (define-record-type stm-rerun
    (nongenerative vhc:stm-rerun)
    (sealed #t))

  ;; What sched's restart-transaction! passes to the atomically
  ;; frame's escape: run the transaction again (GHC's stg_atomically
  ;; closure, #5866). The landing tests it first and reads none of
  ;; its own state (Note [STM frames] in (vhc runtime stm)). Here, not
  ;; in stm or sched: sched sends it, stm tests it, and sched can't
  ;; import stm.
  (define stm-rerun-mark (make-stm-rerun))

  ;; &haskell-exception, a serious condition with a payload:
  ;; make-haskell-exception builds one, haskell-exception? tests for
  ;; one, haskell-exception-payload reads the payload.
  (define-condition-type &haskell-exception &serious
    make-haskell-exception haskell-exception?
    (payload haskell-exception-payload))

  ;; Raises the Haskell exception payload. message is the text a
  ;; Scheme-level catcher prints. With a catch# frame, jumps to the
  ;; innermost one. Else raises a &haskell-exception with a &message.
  ;; Never returns. Mask frames (thread.sls) are passed: they are
  ;; never a target. The landing's pop drops them (GHC's unwind). GHC
  ;; writes the flags as it passes them; the catch frame's saved mask
  ;; gives the same state (Note [Mask frames] in (vhc runtime
  ;; control)).
  ;;
  ;; Before the jump it writes the handler's mask (1 stays 1, else 2),
  ;; in one window with the read of the frame, as GHC's stg_raisezh
  ;; does at a catch frame. Else an async exception could land
  ;; between catch#'s pop and handle's own write, at the old mask
  ;; (D278 (4)). Not for an STM frame (stm-frame?): GHC's stg_raisezh
  ;; only touches the mask at a CATCH_FRAME. ATOMICALLY_FRAME and
  ;; CATCH_RETRY_FRAME pass the exception on, and CATCH_STM_FRAME runs
  ;; its handler at the mask it has (D285).
  ;;
  ;; The escape happens at count 1: the window goes on into the
  ;; landing, which takes it over (take-landing-window!). So nothing
  ;; runs between the raise and the landing's walk: no delivery, and
  ;; no restart of a transaction (D288), which ignores the mask.
  ;; GHC's raise is atomic in the RTS. sched's deliver-pending!
  ;; escapes at count 1 too. Count 0 at entry.
  (define (raise-haskell-exception payload message)
    (disable-interrupts)
    (raise-haskell-exception-in-window payload message))

  ;; raise-haskell-exception for a caller whose window is open already
  ;; (disable count 1): nothing can run between the caller's last
  ;; write and the escape, nor between the escape and the landing.
  ;; With no frame, interrupts go on before the Scheme raise.
  ;; stm.sls's atomically# and catchRetry# landings use it, so no
  ;; async exception comes between the transaction's end (or the
  ;; level's abort) and the re-raise (GHC's raise walks past
  ;; ATOMICALLY_FRAME and CATCH_RETRY_FRAME in one go).
  (define (raise-haskell-exception-in-window payload message)
    (let ([t (current-thread)])
      (let loop ([frames (thread-handlers t)])
        (cond
          [(null? frames)
           (enable-interrupts)
           (raise (condition (make-haskell-exception payload)
                             (make-message-condition message)))]
          [(mask-frame? (car frames)) (loop (cdr frames))]
          [else
           (let ([frame (car frames)])
             (unless (stm-frame? frame)
               (thread-mask-set! t (if (= (handler-frame-mask frame) 1) 1 2)))
             ;; Count 1: the landing takes the window over.
             ((handler-frame-escape frame) (make-thrown frame payload message)))]))))

  ;; The first form of every landing: catch#'s (control.sls),
  ;; atomically#'s, catchRetry#'s and catchSTM#'s (stm.sls). The raise
  ;; funnel and deliver-pending! escape at count 1 (their window goes
  ;; on here); a retry, the restart's re-run marker and a normal
  ;; return come at 0. Either way the count is exactly 1 after this,
  ;; and the landing pops its frame and does its work in that window.
  ;; Chez inlines this small procedure at each call (cp0, also across
  ;; libraries), so no interrupt check comes before the disable. One
  ;; there would run with the frame not popped yet and its escape
  ;; shot.
  (define (take-landing-window!)
    (when (> (disable-interrupts) 1) (enable-interrupts)))

  ;; Raises base's value named name (a mangled symbol, Note [Mangled
  ;; names] in (vhc backend names)) when it is bound, else
  ;; placeholder. Looked up at each raise: a raise is rare.
  (define (raise-base-exception name placeholder message)
    (raise-haskell-exception (base-exception-value name placeholder) message))

  ;; base's value named name when it is bound, else placeholder.
  (define (base-exception-value name placeholder)
    (if (top-level-bound? name) (top-level-value name) placeholder))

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

  ;; The payloads of the runtime's own async exceptions (S02): a
  ;; stack overflow (-K) and an allocation limit. Thrown to the thread
  ;; itself, so there is no raise helper: the payload is the value by
  ;; name, or the placeholder StackOverflow or AllocationLimitExceeded.
  (define stack-overflow-name 'ghc-internal:GHC.Internal.IO.Exception.stackOverflow)
  (define allocation-limit-exceeded-name
    'ghc-internal:GHC.Internal.IO.Exception.allocationLimitExceeded)

  ;; base's code the runtime runs: weak pointer finalizers (S04),
  ;; signal handlers (S04), and the exception of a control0# with no
  ;; matching prompt (S05). Roots now, so those stages don't touch
  ;; the list.
  (define run-finalizer-batch-name
    'ghc-internal:GHC.Internal.Weak.Finalize.runFinalizerBatch)
  (define run-handlers-ptr-name 'ghc-internal:GHC.Internal.Conc.Signal.runHandlersPtr)
  (define no-matching-continuation-prompt-name
    'ghc-internal:GHC.Internal.Control.Exception.Base.noMatchingContinuationPrompt)

  ;; base's wrappers around a callback (D307): runIO for an IO
  ;; result, runNonIO for a pure one. callback runs the callback's
  ;; application under them, as GHC's C stub.
  (define run-io-name 'ghc-internal:GHC.Internal.TopHandler.runIO)
  (define run-non-io-name 'ghc-internal:GHC.Internal.TopHandler.runNonIO)

  ;; The mangled names the runtime looks up, for the roots (D99,
  ;; S05). In load order: the closure loads their modules in this
  ;; order (D247 (2)). Sorted (tests/unit/rt-exception.ss checks it).
  (define runtime-roots
    (list run-handlers-ptr-name
          nested-atomically-name no-matching-continuation-prompt-name
          non-termination-name
          some-exception-dict-name display-exception-name
          div-zero-name overflow-name underflow-name
          allocation-limit-exceeded-name blocked-mvar-name blocked-stm-name
          stack-overflow-name flush-std-handles-name run-io-name run-non-io-name
          run-finalizer-batch-name))

  ;; The messages of NonTermination, BlockedIndefinitelyOnMVar and
  ;; BlockedIndefinitelyOnSTM: what a Scheme-level catcher prints.
  (define non-termination-message "<<loop>>")
  (define blocked-on-mvar-message "thread blocked indefinitely in an MVar operation")
  (define blocked-on-stm-message "thread blocked indefinitely in an STM transaction")

  ;; The payloads of the same three, by name, with placeholders: gc
  ;; throws them to unreachable threads (D295). They are procedures,
  ;; so base's value is looked up at each call.
  (define (non-termination-value)
    (base-exception-value non-termination-name 'NonTermination))
  (define (blocked-on-mvar-value)
    (base-exception-value blocked-mvar-name 'BlockedIndefinitelyOnMVar))
  (define (blocked-on-stm-value)
    (base-exception-value blocked-stm-name 'BlockedIndefinitelyOnSTM))

  ;; Raises NonTermination: <<loop>>, a thunk forced while it runs.
  (define (raise-non-termination)
    (raise-base-exception non-termination-name 'NonTermination non-termination-message))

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
  ;; (D272), and gc throws the value to the blocked thread (D295).
  (define (raise-blocked-on-mvar)
    (raise-base-exception blocked-mvar-name 'BlockedIndefinitelyOnMVar
                          blocked-on-mvar-message))

  ;; Raises BlockedIndefinitelyOnSTM: a retry# that reaches atomically#.
  (define (raise-blocked-on-stm)
    (raise-base-exception blocked-stm-name 'BlockedIndefinitelyOnSTM
                          blocked-on-stm-message))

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
