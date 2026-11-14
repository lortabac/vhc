;;; A record type name from another library is not a value.
(library (tests checker fail type-record-name-value)
  (export f)
  (import (chezscheme) (tests checker pass cross-lib))

  (define (f)
    (point 1 2)))
