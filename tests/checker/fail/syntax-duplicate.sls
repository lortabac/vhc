;;; A name bound twice in one group.
(library (tests checker fail syntax-duplicate)
  (export f g h k)
  (import (rnrs))

  (define (f x x) x)

  (define (g)
    (let ([a 1] [a 2]) a))

  (define (h)
    (let-values ([(a b) (values 1 2)] [(a) (values 3)]) a))

  (define (k)
    (define a 1)
    (define a 2)
    a))
