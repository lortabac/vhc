;;; The arms of if have one result: two values, then one.
(library (tests checker fail type-values-arm)
  (export f)
  (import (chezscheme))

  (define (f c)
    (if c (values 1 2) 1)))
