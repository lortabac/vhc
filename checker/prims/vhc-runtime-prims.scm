;;; Types of (vhc runtime prims) (spec §8.8). The checker can't tell
;;; a procedure or a record from other values, so these take any value
;;; (a type variable). A field value comes back as any. "Unchecked":
;;; a bad index, an r that is not a record or an f that is not a
;;; procedure is not caught.
;;; Format: Note [Signature tables] in (checker sigs).
(signatures (vhc runtime prims)
  (prims-variant : symbol)
  (arity-mask (a) -> number)
  ;; Records, by flat field index (parent fields first)
  (record-ref/unchecked (a number) -> any)
  (record-set!/unchecked (a number b) -> void)
  (record-cas!/unchecked (a number b c) -> bool)
  ;; Pinned bytevectors
  (make-pinned-bytevector (number) -> bytevector (number number) -> bytevector)
  (pinned-bytevector-address (bytevector) -> number)
  (pinned-bytevector? (bytevector) -> bool)
  (bytevector-shrink! (bytevector number) -> void)
  ;; Never returns, like error.
  (run-in-empty-continuation ((fun () a)) -> b)
  ;; Stack words: none (#f) in the portable variant.
  (current-stack-words () -> (opt number))
  (stack-words-reach? (number) -> bool)
  (exact-stack-words () -> (opt number))
  ;; limit, marks -> words (#f portable), the new marks or #f, hops
  (stack-walk (number (list a)) -> (values (opt number) (opt (list a)) number)))
