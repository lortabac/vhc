;;; Datum labels are read errors.
(library (tests checker fail syntax-read-label)
  (export f)
  (import (rnrs))

  (define (f) '#0=(a . #0#)))
