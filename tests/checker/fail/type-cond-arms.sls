;;; The clauses of cond have one type.
(library (tests checker fail type-cond-arms)
  (export f)
  (import (chezscheme))

  (define (f n)
    (cond
      [(= n 0) 1]
      [else "a"])))
