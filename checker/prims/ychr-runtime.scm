;;; Types of the (ychr runtime) names that checked code uses. A
;;; session's results come back as any: (checker session) casts them.
;;; Format: Note [Signature tables] in (checker sigs).
(signatures (ychr runtime)
  (opaque session var)
  (make-var (session) -> var)
  (deep-deref (var) -> any)
  (ground? (a) -> bool))
