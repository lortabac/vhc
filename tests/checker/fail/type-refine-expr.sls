;;; A test on an expression that is not a variable refines nothing.
(library (tests checker fail type-refine-expr)
  (export f g)
  (import (chezscheme) (vhc std))

  (define (f xs)
    (if (car xs) (+ (car xs) 1) 0))

  (define (g k al)
    (if (assq k al) (snd (assq k al)) 0)))
