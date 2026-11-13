;;; Runs the CHR checker, (ychr generated checker), on one library.
(library (checker session)
  (export check-library)
  (import (chezscheme)
          (only (ychr runtime) make-var deep-deref ground?)
          (only (ychr generated checker) checker checker:check_library/3))

  ;; Checks lib, an sx library term. Returns two values: the list of
  ;; check_diag diags and the interface (for now an int, the number of
  ;; top-level defines). Each call opens a fresh session.
  ;; Raises an error if a result is not ground: the CHR side has a bug,
  ;; or no rule fired.
  (define (check-library lib)
    (let* ([session (checker)]
           [diags-var (make-var session)]
           [iface-var (make-var session)])
      (checker:check_library/3 session lib diags-var iface-var)
      ;; Only the two results are deep-dereffed, not the whole store:
      ;; the results must be ground when they leave CHR (D80).
      (let ([diags (deep-deref diags-var)]
            [iface (deep-deref iface-var)])
        (unless (and (ground? diags) (ground? iface))
          (error 'check-library "results not ground" diags iface))
        (values diags iface)))))
