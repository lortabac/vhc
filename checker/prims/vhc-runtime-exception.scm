;;; Types of (vhc runtime exception) (docs/runtime.md). The payload is
;;; any value: a placeholder symbol or string in M2. The raise never
;;; returns, so its result is a free variable, like error's.
;;; Format: Note [Signature tables] in (checker sigs).
(signatures (vhc runtime exception)
  (make-haskell-exception (a) -> condition)
  (haskell-exception? (condition) -> bool)
  ;; partial: test haskell-exception? first
  (haskell-exception-payload (condition) -> any)
  (raise-haskell-exception (a string) -> b)
  (raise-div-zero () -> a)
  (raise-overflow () -> a)
  (raise-underflow () -> a))
