;;; if needs both arms.
(library (tests checker fail syntax-if)
  (export f g)
  (import (rnrs))

  (define (f x)
    (if x 1))

  (define (g x)
    (if x 1 2 3)))
