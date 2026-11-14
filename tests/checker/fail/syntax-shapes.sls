;;; Forms with the wrong shape.
(library (tests checker fail syntax-shapes)
  (export a b c d e f g h i j l m n)
  (import (chezscheme))

  (define (a) (lambda))

  (define (b) (lambda (1) 1))

  (define (c) (let ([x]) x))

  (define (d) (let loop))

  (define (e) (let-values ([(1) 1]) 1))

  (define (f) (guard (1) 2))

  (define (g p) (parameterize ([p]) 1))

  (define (h x) (set! x))

  (define (i x) (assert x x))

  (define (j) (when))

  (define ((k x) y) y)

  (define l (case-lambda))

  (define (m) (let*))

  (define (n x) (set! 1 x)))
