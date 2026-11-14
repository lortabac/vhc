;;; make-parameter takes one arg: no filter.
(library (tests checker fail type-make-parameter-filter)
  (export p)
  (import (chezscheme))

  (define p
    (make-parameter 0 (lambda (x) x))))
