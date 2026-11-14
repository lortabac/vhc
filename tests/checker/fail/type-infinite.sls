;;; A function applied to itself has an infinite type.
(library (tests checker fail type-infinite)
  (export self-apply)
  (import (chezscheme))

  (define (self-apply x)
    (x x)))
