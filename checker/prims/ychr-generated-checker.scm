;;; Types of the (ychr generated checker) names that (checker session)
;;; uses. Format: Note [Signature tables] in (checker sigs).
(signatures (ychr generated checker)
  (checker () -> session)
  (sigs:tell_sigs/1 (session (list sigs:sig_fact)) -> void)
  (checker:check_library/4 (session sx:library (list sx:group) var var) -> void))
