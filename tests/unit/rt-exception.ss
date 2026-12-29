;;; Tests for (vhc runtime exception). An rt- test: make test runs it
;;; against both variants (it uses nothing from prims).
(import (chezscheme) (tests harness) (tests rt-util) (only (tests unit-util) contains?)
        (vhc runtime exception)
        (only (vhc runtime thread) thread-handlers thread-handlers-set! current-thread
              thread-mask thread-mask-set! make-handler-frame thrown?
              thrown-payload mask-frame-tag))

;;; Exports

(define exports (environment-symbols (environment '(vhc runtime exception))))

;; The list is a contract: checker/prims/vhc-runtime-exception.scm has
;; a type for each name.
(check-equal! "exports"
              (sort-symbols
               '(make-haskell-exception haskell-exception? haskell-exception-payload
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
                 atomically-frame-tag catch-stm-frame-tag catch-retry-frame-tag
                 stm-frame? stm-rerun-mark))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

(check-equal! "no export is a keyword" '()
              (filter (lambda (x)
                        (guard (e [else #t])
                          (eval x (environment '(vhc runtime exception)))
                          #f))
                      exports))

;;; raise-haskell-exception
;;; With no catch# frame (the case here), it is a Scheme raise.
;;; rt-control.ss tests it with frames.

(check-equal! "no catch# frame here" '() (thread-handlers (current-thread)))

(define nonterm (raised (lambda () (raise-haskell-exception 'NonTermination "<<loop>>"))))

(check! "raise: condition?" (condition? nonterm))
(check! "raise: haskell-exception?" (haskell-exception? nonterm))
(check! "raise: serious-condition?" (serious-condition? nonterm))
(check! "raise: message-condition?" (message-condition? nonterm))
(check! "raise: not an error?" (not (error? nonterm)))
(check-equal! "raise: message" "<<loop>>" (condition-message nonterm))
(check-equal! "raise: payload" 'NonTermination (haskell-exception-payload nonterm))

(check! "display-condition shows the message"
        (contains? (call-with-string-output-port
                    (lambda (p) (display-condition nonterm p)))
                   "<<loop>>"))

;; A string payload, as a panic gives.
(let ([c (raised (lambda () (raise-haskell-exception "boom" "panic: boom")))])
  (check-equal! "raise: a string payload" "boom" (haskell-exception-payload c))
  (check-equal! "raise: its message" "panic: boom" (condition-message c)))

;; guard catches it, as the runner will.
(check-equal! "guard: haskell-exception?" 'NonTermination
              (guard (c [(haskell-exception? c) (haskell-exception-payload c)])
                (raise-haskell-exception 'NonTermination "<<loop>>")))

;; With a frame: the mask is written before the escape (D278 (4)),
;; 2 for a saved 0 or 2, 1 for a saved 1. The escape here records the
;; mask it sees. Not for an STM frame (a tag as handler, D285): the
;; mask is kept. above: frames put on top of the frame (mask frames:
;; the funnel passes them, D302).
(define (mask-at-escape handler saved . above)
  (let* ([t (current-thread)]
         [r (call/1cc
             (lambda (k)
               (thread-handlers-set!
                t (append above
                          (list (make-handler-frame
                                 handler #f saved
                                 ;; The funnel escapes at count 1.
                                 (lambda (th)
                                   (let ([on? (interrupts-on?)])
                                     (enable-interrupts)
                                     (k (list (thread-mask t) (thrown? th)
                                              (thrown-payload th) on?))))
                                 0 '()))))
               (raise-haskell-exception 'boom "boom")))])
    (thread-handlers-set! t '())
    (thread-mask-set! t 0)
    r))

(check-equal! "raise: frame saved 0: mask 2 at the escape" '(2 #t boom #f)
              (mask-at-escape 'h 0))
(check-equal! "raise: frame saved 2: mask 2 at the escape" '(2 #t boom #f)
              (mask-at-escape 'h 2))
(check-equal! "raise: frame saved 1: mask 1 at the escape" '(1 #t boom #f)
              (mask-at-escape 'h 1))
(check-equal! "raise: atomically#'s frame: mask kept" '(0 #t boom #f)
              (mask-at-escape atomically-frame-tag 2))
(check-equal! "raise: catchSTM#'s frame: mask kept" '(0 #t boom #f)
              (mask-at-escape catch-stm-frame-tag 2))
(check-equal! "raise: catchRetry#'s frame: mask kept" '(0 #t boom #f)
              (mask-at-escape catch-retry-frame-tag 2))
(define (a-mask-frame) (make-handler-frame mask-frame-tag #f 1 #f 0 '()))
(check-equal! "raise: a mask frame on top is passed" '(2 #t boom #f)
              (mask-at-escape 'h 0 (a-mask-frame) (a-mask-frame)))
(check-clean! "raise with a frame")

;; Only mask frames: the Scheme raise, as with no frame.
(let ([c (raised (lambda ()
                   (thread-handlers-set! (current-thread) (list (a-mask-frame)))
                   (raise-haskell-exception 'boom "boom")))])
  (check-equal! "raise: only a mask frame: a Scheme raise" '(#t boom #t)
                (list (haskell-exception? c) (haskell-exception-payload c)
                      (interrupts-on?)))
  (thread-handlers-set! (current-thread) '()))
(check-clean! "raise with only a mask frame")

;;; take-landing-window!

;; Opens open windows, calls it, gives the count it left and turns
;; interrupts fully on again.
(define (count-after-landing open)
  (let loop ([i 0])
    (when (< i open)
      (disable-interrupts)
      (loop (+ i 1))))
  (take-landing-window!)
  (let ([c (- (disable-interrupts) 1)])
    (let loop ()
      (when (> (enable-interrupts) 0) (loop)))
    c))

(check-equal! "take-landing-window!: count 1 from 0 and from 1" '(1 1)
              (map count-after-landing '(0 1)))
(check! "take-landing-window!: interrupts on after" (interrupts-on?))

;;; stm-frame?

(define (frame-with handler) (make-handler-frame handler #f 0 #f 0 '()))

(check-equal! "stm-frame?: the tags" '(#t #t #t)
              (map (lambda (h) (stm-frame? (frame-with h)))
                   (list atomically-frame-tag catch-stm-frame-tag catch-retry-frame-tag)))
(check-equal! "stm-frame?: other handlers" '(#f #f #f)
              (map (lambda (h) (stm-frame? (frame-with h)))
                   (list 'h (lambda (x s) x) #f)))
(check! "the tags differ"
        (not (or (eq? atomically-frame-tag catch-stm-frame-tag)
                 (eq? atomically-frame-tag catch-retry-frame-tag)
                 (eq? catch-stm-frame-tag catch-retry-frame-tag))))
(check! "the re-run marker is no tag and no frame's handler"
        (not (or (memq stm-rerun-mark (list atomically-frame-tag catch-stm-frame-tag
                                            catch-retry-frame-tag))
                 (stm-frame? (frame-with stm-rerun-mark)))))

;;; make-haskell-exception

(let ([c (make-haskell-exception 'divZero)])
  (check! "make: haskell-exception?" (haskell-exception? c))
  (check! "make: serious-condition?" (serious-condition? c))
  (check! "make: no message" (not (message-condition? c)))
  (check-equal! "make: payload" 'divZero (haskell-exception-payload c)))

;;; Other conditions

(let ([c (raised (lambda () (error 'f "not haskell")))])
  (check! "error: not haskell-exception?" (not (haskell-exception? c))))

(check! "a non-condition: not haskell-exception?" (not (haskell-exception? 'x)))

;;; raise-div-zero

(let ([c (raised raise-div-zero)])
  (check! "div-zero: haskell-exception?" (haskell-exception? c))
  (check-equal! "div-zero: payload" 'divZero (haskell-exception-payload c))
  (check-equal! "div-zero: message" "divide by zero" (condition-message c)))

;;; raise-overflow, raise-underflow

(let ([c (raised raise-overflow)])
  (check! "overflow: haskell-exception?" (haskell-exception? c))
  (check-equal! "overflow: payload" 'overflow (haskell-exception-payload c))
  (check-equal! "overflow: message" "arithmetic overflow" (condition-message c)))

(let ([c (raised raise-underflow)])
  (check! "underflow: haskell-exception?" (haskell-exception? c))
  (check-equal! "underflow: payload" 'underflow (haskell-exception-payload c))
  (check-equal! "underflow: message" "arithmetic underflow" (condition-message c)))

;;; raise-non-termination

(let ([c (raised raise-non-termination)])
  (check! "non-termination: haskell-exception?" (haskell-exception? c))
  (check-equal! "non-termination: payload" 'NonTermination (haskell-exception-payload c))
  (check-equal! "non-termination: message" "<<loop>>" (condition-message c)))

;;; raise-blocked-on-mvar, raise-blocked-on-stm, raise-nested-atomically

(let ([c (raised raise-blocked-on-mvar)])
  (check! "blocked-on-mvar: haskell-exception?" (haskell-exception? c))
  (check-equal! "blocked-on-mvar: payload" 'BlockedIndefinitelyOnMVar
                (haskell-exception-payload c))
  (check-equal! "blocked-on-mvar: message"
                "thread blocked indefinitely in an MVar operation" (condition-message c)))

(let ([c (raised raise-blocked-on-stm)])
  (check! "blocked-on-stm: haskell-exception?" (haskell-exception? c))
  (check-equal! "blocked-on-stm: payload" 'BlockedIndefinitelyOnSTM
                (haskell-exception-payload c))
  (check-equal! "blocked-on-stm: message"
                "thread blocked indefinitely in an STM transaction"
                (condition-message c)))

;;; The values gc throws to unreachable threads (D295): the
;;; placeholders here (base is not loaded), and the raises' messages.

(check-equal! "values: placeholders"
              '(BlockedIndefinitelyOnMVar BlockedIndefinitelyOnSTM NonTermination)
              (list (blocked-on-mvar-value) (blocked-on-stm-value)
                    (non-termination-value)))
(check-equal! "values: the messages"
              (list "thread blocked indefinitely in an MVar operation"
                    "thread blocked indefinitely in an STM transaction"
                    "<<loop>>")
              (list blocked-on-mvar-message blocked-on-stm-message
                    non-termination-message))

(let ([c (raised raise-nested-atomically)])
  (check! "nested-atomically: haskell-exception?" (haskell-exception? c))
  (check-equal! "nested-atomically: payload" 'NestedAtomically
                (haskell-exception-payload c))
  (check-equal! "nested-atomically: message"
                "Control.Concurrent.STM.atomically was nested" (condition-message c)))

;;; raise-base-exception
;;; A made-up name, so no other test sees it bound.

(define fake 'ghc-internal:Tests.Fake.x)

(let ([c (raised (lambda () (raise-base-exception fake 'placeholder "fake")))])
  (check-equal! "base: unbound gives the placeholder" 'placeholder
                (haskell-exception-payload c))
  (check-equal! "base: message" "fake" (condition-message c)))

(define fake-value (list 'the 'value))
(define-top-level-value fake fake-value)

(let ([c (raised (lambda () (raise-base-exception fake 'placeholder "fake")))])
  (check! "base: bound gives the value (eq?)"
          (eq? fake-value (haskell-exception-payload c))))

;;; runtime-roots

(check-equal! "runtime-roots: the 17 names, sorted"
              '(ghc-internal:GHC.Internal.Conc.Signal.runHandlersPtr
                ghc-internal:GHC.Internal.Control.Exception.Base.nestedAtomically
                ghc-internal:GHC.Internal.Control.Exception.Base.noMatchingContinuationPrompt
                ghc-internal:GHC.Internal.Control.Exception.Base.nonTermination
                ghc-internal:GHC.Internal.Exception.Type.$fExceptionSomeException
                ghc-internal:GHC.Internal.Exception.Type.displayException
                ghc-internal:GHC.Internal.Exception.Type.divZeroException
                ghc-internal:GHC.Internal.Exception.Type.overflowException
                ghc-internal:GHC.Internal.Exception.Type.underflowException
                ghc-internal:GHC.Internal.IO.Exception.allocationLimitExceeded
                ghc-internal:GHC.Internal.IO.Exception.blockedIndefinitelyOnMVar
                ghc-internal:GHC.Internal.IO.Exception.blockedIndefinitelyOnSTM
                ghc-internal:GHC.Internal.IO.Exception.stackOverflow
                ghc-internal:GHC.Internal.TopHandler.flushStdHandles
                ghc-internal:GHC.Internal.TopHandler.runIO
                ghc-internal:GHC.Internal.TopHandler.runNonIO
                ghc-internal:GHC.Internal.Weak.Finalize.runFinalizerBatch)
              runtime-roots)

(check-equal! "runtime-roots: the named constants"
              (list stack-overflow-name allocation-limit-exceeded-name
                    run-finalizer-batch-name run-handlers-ptr-name
                    no-matching-continuation-prompt-name run-io-name run-non-io-name)
              '(ghc-internal:GHC.Internal.IO.Exception.stackOverflow
                ghc-internal:GHC.Internal.IO.Exception.allocationLimitExceeded
                ghc-internal:GHC.Internal.Weak.Finalize.runFinalizerBatch
                ghc-internal:GHC.Internal.Conc.Signal.runHandlersPtr
                ghc-internal:GHC.Internal.Control.Exception.Base.noMatchingContinuationPrompt
                ghc-internal:GHC.Internal.TopHandler.runIO
                ghc-internal:GHC.Internal.TopHandler.runNonIO))

(check-equal! "runtime-roots: sorted" (sort-symbols runtime-roots) runtime-roots)

;;; &haskell-panic

(let ([c (raised (lambda () (raise-haskell-panic "boom")))])
  (check! "panic: haskell-panic?" (haskell-panic? c))
  (check! "panic: not haskell-exception?" (not (haskell-exception? c)))
  (check! "panic: serious-condition?" (serious-condition? c))
  (check! "panic: not an error?" (not (error? c)))
  (check-equal! "panic: haskell-panic-message" "boom" (haskell-panic-message c))
  (check-equal! "panic: message" "boom" (condition-message c)))

(let ([c (make-haskell-panic "p")])
  (check! "make panic: haskell-panic?" (haskell-panic? c))
  (check! "make panic: no message condition" (not (message-condition? c))))

(check! "a haskell exception: not haskell-panic?"
        (not (haskell-panic? (make-haskell-exception 'x))))
