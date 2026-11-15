;;; The arms of if have one type.
(library (tests checker fail type-if-arms)
  (export f)
  (import (chezscheme))

  (define (f c)
    (if c 1 "a")))
