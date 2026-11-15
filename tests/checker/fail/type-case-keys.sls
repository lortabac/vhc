;;; The keys of case have one type: a symbol, then a number.
(library (tests checker fail type-case-keys)
  (export f)
  (import (chezscheme))

  (define (f x)
    (case x
      [(a) 1]
      [(2) 2]
      [else 3])))
