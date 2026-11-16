;;; A test on a refined variable tests the refined type: x is an
;;; opt(number) where the outer test holds, and an opt of an opt is
;;; not allowed.
(library (tests checker fail type-refine-twice)
  (export f)
  (import (chezscheme))

  (define (f x)
    (if x (if x (+ x 1) 0) 0)))
