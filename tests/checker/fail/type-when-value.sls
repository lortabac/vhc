;;; when gives void, not a number.
(library (tests checker fail type-when-value)
  (export f)
  (import (chezscheme))

  (define (f c)
    (+ 1 (when c 2))))
