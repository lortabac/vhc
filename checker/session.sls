;;; Runs the CHR checker, (ychr generated checker), on one library.
(library (checker session)
  (export check-library)
  (import (chezscheme)
          (vhc std)
          (only (ychr runtime) make-var deep-deref ground?)
          (only (ychr generated checker) checker sigs:tell_sigs/1
                checker:check_library/4))

  ;; Checks the types of lib, an sx library term. groups: its groups,
  ;; from library-groups. facts: the sig facts of what it imports, the
  ;; untyped_lib ones included (Note [Signature facts] in sigs.chr).
  ;; Returns its diags, in report order, and its iface. Each call has
  ;; its own session. Raises if a result is not ground (a CHR bug).
  (define (check-library lib groups facts)
    (let* ([session (checker)]
           [diags-var (make-var session)]
           [iface-var (make-var session)])
      (sigs:tell_sigs/1 session facts)
      (checker:check_library/4 session lib groups diags-var iface-var)
      ;; Only the two results are deep-dereffed, not the whole store:
      ;; the results must be ground when they leave CHR (D80).
      (let ([diags (deep-deref diags-var)]
            [iface (deep-deref iface-var)])
        (unless (and (ground? diags) (ground? iface))
          (error 'check-library "results not ground" diags iface))
        ;; deep-deref gives any. The CHR side built a list(diag) and an
        ;; iface, so we cast.
        (values (unsafe-cast diags) (unsafe-cast iface))))))
