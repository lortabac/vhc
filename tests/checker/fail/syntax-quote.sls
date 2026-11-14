;;; quote takes one datum, a vector literal is quoted, () is not an
;;; expression.
(library (tests checker fail syntax-quote)
  (export none-quoted two-quoted vec nil)
  (import (rnrs))

  (define (none-quoted) (quote))

  (define (two-quoted) (quote a b))

  (define (vec) #(1 2))

  (define (nil) ()))
