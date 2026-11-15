;;; Three formals for two values.
(library (tests checker fail type-values-count)
  (export two f)
  (import (chezscheme))

  (define (two)
    (values 1 2))

  (define (f)
    (let-values ([(a b c) (two)])
      a)))
