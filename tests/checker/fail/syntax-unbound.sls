;;; Unbound names, syntax as a value, a misplaced else, set! of an
;;; import.
(library (tests checker fail syntax-unbound)
  (export f g h k)
  (import (rnrs))

  (define (f x)
    (+ (frob x) (frob x)))

  (define (g xs)
    (map if xs))

  (define (h x)
    (else x))

  (define (k)
    (set! car cdr)))
