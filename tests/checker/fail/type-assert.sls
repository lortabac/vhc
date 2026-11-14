;;; The arg of assert is a bool.
(library (tests checker fail type-assert)
  (export f)
  (import (chezscheme))

  (define (f xs)
    (assert (length xs))))
