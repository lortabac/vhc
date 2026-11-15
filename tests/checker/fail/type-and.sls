;;; The args of and are tests.
(library (tests checker fail type-and)
  (export f)
  (import (chezscheme))

  (define (f n)
    (+ n 1)
    (and n #t)))
