;;; make-vector needs its fill: the table has only the two-argument
;;; form.
(library (tests checker fail type-make-vector)
  (export f)
  (import (chezscheme))

  (define (f)
    (make-vector 3)))
