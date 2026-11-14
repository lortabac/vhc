;;; Quasiquote errors.
(library (tests checker fail syntax-quasiquote)
  (export nested vec splice-tail splice-whole unquote-args)
  (import (rnrs))

  (define (nested x) `(a `(b ,x)))

  (define (vec x) `(a #(b ,x)))

  (define (splice-tail xs) `(a . ,@xs))

  (define (splice-whole xs) `,@xs)

  (define (unquote-args x) `(a (unquote x x))))
