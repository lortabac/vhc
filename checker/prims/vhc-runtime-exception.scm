;;; Types of (vhc runtime exception) (docs/runtime.md). The payload is
;;; any value: base's value, or a placeholder symbol. The raises never
;;; return, so their result is a free variable, like error's.
;;; Format: Note [Signature tables] in (checker sigs).
(signatures (vhc runtime exception)
  ;; The STM frame tags: a handler-frame's handler slot (stm.sls).
  (opaque stm-frame-tag)
  ;; The re-run marker's type (stm.sls, sched.sls).
  (opaque stm-rerun)
  (make-haskell-exception (a) -> condition)
  (haskell-exception? (condition) -> bool)
  ;; partial: test haskell-exception? first
  (haskell-exception-payload (condition) -> any)
  (raise-haskell-exception (a string) -> b)
  (raise-haskell-exception-in-window (a string) -> b)
  (take-landing-window! () -> void)
  (raise-base-exception (symbol symbol string) -> a)
  (raise-non-termination () -> a)
  (raise-div-zero () -> a)
  (raise-overflow () -> a)
  (raise-underflow () -> a)
  (raise-blocked-on-mvar () -> a)
  (raise-blocked-on-stm () -> a)
  (raise-nested-atomically () -> a)
  (runtime-roots : (list symbol))
  (display-exception-name : symbol)
  (some-exception-dict-name : symbol)
  (flush-std-handles-name : symbol)
  (stack-overflow-name : symbol)
  (allocation-limit-exceeded-name : symbol)
  (run-finalizer-batch-name : symbol)
  (run-handlers-ptr-name : symbol)
  (no-matching-continuation-prompt-name : symbol)
  (make-haskell-panic (string) -> condition)
  (haskell-panic? (condition) -> bool)
  ;; partial: test haskell-panic? first
  (haskell-panic-message (condition) -> string)
  (raise-haskell-panic (string) -> a)
  (atomically-frame-tag : stm-frame-tag)
  (catch-stm-frame-tag : stm-frame-tag)
  (catch-retry-frame-tag : stm-frame-tag)
  (stm-frame? (any) -> bool)
  (stm-rerun-mark : stm-rerun))
