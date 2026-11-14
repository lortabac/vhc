;;; Defines: not of an imported name, not twice, before the
;;; expressions, only where a body is.
(library (tests checker fail syntax-define)
  (export car f g h k m n)
  (import (rnrs))

  (define (car x) x)

  (define (f) 1)

  (define (f) 2)

  (define (g)
    (display "x")
    (define y 1)
    y)

  (define (h)
    (define y 1))

  (define k)

  (define (m x)
    (+ 1 (define y x)))

  (define (n x)
    (when x
      (define y 1)
      2)))
