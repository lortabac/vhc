;;; Types of the (ychr generated checker) names that (checker session)
;;; uses. Format: Note [Signature tables] in (checker sigs).
(signatures (ychr generated checker)
  (checker () -> session)
  (checker:check_library/3 (session sx:library var var) -> void))
