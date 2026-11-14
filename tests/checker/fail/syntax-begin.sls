;;; begin: no definitions in it (top level or body), and not empty.
(library (tests checker fail syntax-begin)
  (export f g)
  (import (rnrs))

  (begin
    (define a 1)
    (define b 2))

  (define (f) (begin))

  (define (g)
    (begin
      (define x 1)
      x)))
