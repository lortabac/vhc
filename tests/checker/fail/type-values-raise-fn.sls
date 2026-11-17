;;; A project function that always raises can't stand next to values.
(library (tests checker fail type-values-raise-fn)
  (export fail f)
  (import (chezscheme))

  (define (fail)
    (error 'fail "no"))

  (define (f c)
    (if c (values 1 2) (fail))))
