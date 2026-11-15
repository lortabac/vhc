;;; A name with several signatures, or a rest one, used where the count
;;; is never known: an error, no default. f's use is open at its group
;;; end. g is mono, so its use waits for the library end, then g's type
;;; is not solved either.
(library (tests checker fail type-value-of-ambiguous)
  (export area f g)
  (import (chezscheme))

  (define area
    (case-lambda
      [(w) (* w w)]
      [(w h) (* w h)]))

  (define (f) area)

  (define g +))
