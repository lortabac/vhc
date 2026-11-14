;;; A paren is missing at the end.
(library (tests checker fail syntax-read-unbalanced)
  (export f)
  (import (rnrs))

  (define (f x)
    (+ x 1))
