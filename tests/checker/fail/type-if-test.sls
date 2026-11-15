;;; A number as the test of if: a test is a bool or an opt.
(library (tests checker fail type-if-test)
  (export f)
  (import (chezscheme))

  (define (f)
    (if 1 'a 'b)))
