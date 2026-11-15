;;; values is not a value.
(library (tests checker fail type-special-value)
  (export f)
  (import (chezscheme))

  (define (f xs)
    (map values xs)))
