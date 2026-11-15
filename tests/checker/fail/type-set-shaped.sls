;;; set! of a name with several signatures: its new value can't be
;;; checked.
(library (tests checker fail type-set-shaped)
  (export f)
  (import (chezscheme))

  (define (f)
    (let ([g (case-lambda [(x) x] [(x y) y])])
      (set! g car)
      (g 1))))
