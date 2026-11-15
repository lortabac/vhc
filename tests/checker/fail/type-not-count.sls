;;; not takes one argument.
(library (tests checker fail type-not-count)
  (export f)
  (import (chezscheme))

  (define (f)
    (not 1 2)))
