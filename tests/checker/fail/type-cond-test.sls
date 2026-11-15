;;; A number as the test of a cond clause.
(library (tests checker fail type-cond-test)
  (export f)
  (import (chezscheme))

  (define (f n)
    (cond
      [(+ n 1) 'a]
      [else 'b])))
