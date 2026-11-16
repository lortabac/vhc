;;; A free tail after a dot is a datum, not a list.
(library (tests checker fail type-unquote-tail)
  (export f g)
  (import (chezscheme))

  (define (f xs) `(a . ,xs))

  (define (g) (f (list 'b))))
