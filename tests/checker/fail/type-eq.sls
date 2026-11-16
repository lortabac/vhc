;;; eq? takes two values of one type.
(library (tests checker fail type-eq)
  (export f)
  (import (chezscheme))

  (define (f x)
    (eq? x 'a)
    (eq? x 1)))
