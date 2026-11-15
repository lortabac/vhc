;;; apply with a list of the wrong element type.
(library (tests checker fail type-apply-list)
  (export f)
  (import (chezscheme))

  (define (f)
    (apply string-append (list 1 2))))
