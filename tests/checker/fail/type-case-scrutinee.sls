;;; A list as the scrutinee of case: one error, not one per key.
(library (tests checker fail type-case-scrutinee)
  (export f)
  (import (chezscheme))

  (define (f xs)
    (length xs)
    (case xs
      [(a) 1]
      [(b c) 2]
      [else 3])))
