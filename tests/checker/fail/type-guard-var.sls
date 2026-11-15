;;; The guard variable used as a number.
(library (tests checker fail type-guard-var)
  (export f)
  (import (chezscheme))

  (define (f)
    (guard (c [#t (+ c 1)])
      0)))
