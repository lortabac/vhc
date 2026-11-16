;;; apply: not of values, and the fixed args come before the list.
(library (tests checker fail type-apply-values)
  (export f g h)
  (import (chezscheme))

  (define (f xs)
    (apply values xs))

  (define (g a . more)
    (cons a more))

  (define (h xs)
    (apply g xs)))
