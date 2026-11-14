;;; cond: an else, last; a body in each clause; one receiver after =>.
(library (tests checker fail syntax-cond)
  (export no-else bare-test arrow else-first)
  (import (rnrs))

  (define (no-else x)
    (cond
      [(> x 0) 1]))

  (define (bare-test x)
    (cond
      [x]
      [else 0]))

  (define (arrow x)
    (cond
      [(assq x '((a . 1))) => cdr car]
      [else 0]))

  (define (else-first x)
    (cond
      [else 0]
      [(> x 0) 1])))
