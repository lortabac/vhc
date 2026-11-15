;;; Two values bound by let.
(library (tests checker fail type-values-let)
  (export f)
  (import (chezscheme))

  (define (f)
    (let ([x (values 1 2)])
      x)))
