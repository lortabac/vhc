;;; A rest formal in let-values.
(library (tests checker fail type-values-rest)
  (export f)
  (import (chezscheme))

  (define (f)
    (let-values ([(a . r) (values 1 2 3)])
      a)))
