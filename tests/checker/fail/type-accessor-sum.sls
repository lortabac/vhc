;;; A type with several constructors has no field accessors and no
;;; with-field copies: use match.
(library (tests checker fail type-accessor-sum)
  (export f g)
  (import (chezscheme) (prefix (ychr ground-types shapes) sh:))

  (define (f s)
    (sh:circle-r s))

  (define (g s)
    (sh:circle-with-r s 1)))
