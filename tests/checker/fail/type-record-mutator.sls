;;; Mutators: a wrong value, a wrong record, the result used.
(library (tests checker fail type-record-mutator)
  (export f g h)
  (import (chezscheme))

  (define-record-type a
    (fields (mutable n))
    (sealed #t))

  (define-record-type b
    (fields m)
    (sealed #t))

  (define x (make-a 1))

  (define y (make-b 2))

  ;; The field message, at the value.
  (define (f)
    (a-n-set! x "one"))

  ;; A b is not an a.
  (define (g)
    (a-n-set! y 3))

  ;; The result is void.
  (define (h)
    (+ (a-n-set! x 4) 1)))
