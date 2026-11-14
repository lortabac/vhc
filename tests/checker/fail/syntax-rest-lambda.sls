;;; A case-lambda or a rest lambda only as the value of a define, let,
;;; let* or letrec binding.
(library (tests checker fail syntax-rest-lambda)
  (export as-argument named-let-init let-values-init returned)
  (import (rnrs))

  (define (as-argument)
    (map (lambda xs xs) '(1 2)))

  (define (named-let-init)
    (let loop ([f (lambda (x . more) x)] [n 0])
      (if (= n 0) n (loop f (- n 1)))))

  (define (let-values-init)
    (let-values ([(f) (case-lambda [(x) x] [(x y) y])])
      (f 1)))

  (define (returned)
    (lambda (x . more) x)))
