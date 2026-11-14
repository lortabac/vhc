;;; Forms out of the subset.
(library (tests checker fail syntax-unknown-form)
  (export loop-do lazy rec-star)
  (import (chezscheme))

  (define-syntax swap
    (syntax-rules ()
      [(_ a b) (let ([t a]) (set! a b) (set! b t))]))

  (define (loop-do n)
    (do ([i 0 (+ i 1)]) ((= i n) i)))

  (define (lazy x)
    (delay x))

  (define (rec-star)
    (letrec* ([a 1] [b a]) b)))
