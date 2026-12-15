;;; Types of the umbrella (vhc runtime) (docs/runtime.md), for the
;;; tools that run compiled code (vhc-run). Only the names they use:
;;; any other name of the umbrella has no type in checked code. A
;;; Haskell value is any. Exceptions come from the (vhc runtime
;;; exception) table: import them from there.
;;; Format: Note [Signature tables] in (checker sigs).
(signatures (vhc runtime)
  ;; v in WHNF: forces a thunk, else gives v
  (whnf (a) -> any)
  ;; For vhc-run's printer, (vhc backend show)
  ;; the 0-based tag of a data value, forced first
  (data->tag (a) -> number)
  ;; field i of a con record in WHNF, written back
  (force-field! (a number) -> any)
  ;; the car and cdr of a pair in WHNF, written back
  (force-car! (a) -> any)
  (force-cdr! (a) -> any)
  ;; x if it is a number, else an error
  (value->number (a) -> number)
  ;; For vhc-run's catcher (the tool rule, docs/runtime.md)
  ;; reset-haskell-state!: no frame, head #f, unmasked, no transaction
  (reset-haskell-state! () -> void)
  ;; stop payload message: each thunk on the update list above stop
  ;; raises payload again; a tool passes stop #f
  (re-raise-update! (a b string) -> void)
  ;; displayException payload when base is loaded, else #f; runs
  ;; Haskell code
  (display-exception-text (a) -> (opt string))
  ;; For vhc-run's base-exception-handler: c fallback. A forked
  ;; thread's uncaught Haskell exception ends it; else (fallback c)
  (handle-uncaught! (a (fun (a) b)) -> b)
  ;; For vhc-run --main: runs the program (natives argv main-sym who),
  ;; never returns (vhc runtime entry)
  (hs-main ((list string) (opt (list string)) symbol string) -> a))
