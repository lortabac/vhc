;;; A keyword of a trusted library is not in the subset.
(library (tests checker fail syntax-trusted-keyword)
  (export f)
  (import (chezscheme) (ychr runtime))

  (define (f x)
    (compound3 x)))
