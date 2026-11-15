;;; The spec's known limit (§2.3, D127): f should not take a bool, so
;;; g should be an error, and it isn't. or's side condition is not kept
;;; in f's type.
(library (tests checker pass opt-limit)
  (export f g)
  (import (chezscheme) (vhc std))

  (define (f x d)
    (or (some x) d))

  (define (g)
    (f #f #t)))
