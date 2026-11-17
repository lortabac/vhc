;;; A quote with a vector in it is not generalized: v has one type.
(library (tests checker fail type-vector-quote)
  (export v f)
  (import (chezscheme))

  (define v '#(()))

  (define (f)
    (cons 1 (vector-ref v 0))
    (cons "a" (vector-ref v 0))))
