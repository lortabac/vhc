;;; with-exception-handler and raise-continuable are not in the subset:
;;; use guard.
(library (tests checker fail type-no-handler)
  (export f g)
  (import (chezscheme))

  (define (f thunk)
    (with-exception-handler (lambda (c) 0) thunk))

  (define (g c)
    (raise-continuable c)))
