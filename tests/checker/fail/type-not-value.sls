;;; not as a value takes a test.
(library (tests checker fail type-not-value)
  (export f)
  (import (chezscheme))

  (define (f)
    (map not (list 1 2))))
