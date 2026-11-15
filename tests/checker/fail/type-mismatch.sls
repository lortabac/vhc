;;; An argument of the wrong type.
(library (tests checker fail type-mismatch)
  (export f)
  (import (chezscheme))

  (define (f)
    (string-length 5)))
