;;; A renamed if is still if, and if is then unbound.
(library (tests checker fail syntax-renamed)
  (export f g)
  (import (rename (rnrs) (if iff)))

  (define (f x)
    (iff x 1))

  (define (g x)
    (if x 1 2)))
