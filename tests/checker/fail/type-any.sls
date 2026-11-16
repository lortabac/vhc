;;; any is an opaque type: an irritant is not a number.
(library (tests checker fail type-any)
  (export f)
  (import (chezscheme))

  (define (f c)
    (+ 1 (car (condition-irritants c)))))
