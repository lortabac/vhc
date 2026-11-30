;;; Types of the umbrella (vhc runtime) (docs/runtime.md), for the
;;; tools that run compiled code (vhc-run). Only the names they use:
;;; any other name of the umbrella has no type in checked code. A
;;; Haskell value is any. Exceptions come from the (vhc runtime
;;; exception) table: import them from there.
;;; Format: Note [Signature tables] in (checker sigs).
(signatures (vhc runtime)
  ;; v in WHNF: forces a thunk, else gives v
  (whnf (a) -> any))
