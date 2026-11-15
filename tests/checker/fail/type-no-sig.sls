;;; set-car! is left out of the signature table: it has no type.
(library (tests checker fail type-no-sig)
  (export f)
  (import (chezscheme))

  (define (f xs)
    (set-car! xs 1)))
