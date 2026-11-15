;;; call-thunk's result closes to one value at the end of its group,
;;; before it is generalized. So a later thunk can't return two values.
(library (tests checker fail type-values-thunk)
  (export call-thunk g)
  (import (chezscheme))

  (define (call-thunk f)
    (f))

  (define (g)
    (call-thunk (lambda () (values 1 2)))))
