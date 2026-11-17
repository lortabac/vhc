;;; Inside its group a name has one type: f calls itself at two types.
(library (tests checker fail type-group-one-type)
  (export f)
  (import (chezscheme))

  (define (f x)
    (f 1)
    (f "a")))
