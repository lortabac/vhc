;;; An own function called with too many arguments.
(library (tests checker fail type-arg-count)
  (export g h)
  (import (chezscheme))

  (define (g x)
    (+ x 1))

  (define (h)
    (g 1 2)))
