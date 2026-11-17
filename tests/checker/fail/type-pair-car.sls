;;; car is on lists only: a pair is read with fst.
(library (tests checker fail type-pair-car)
  (export f)
  (import (chezscheme) (vhc std))

  (define (f)
    (car (pair 1 2))))
