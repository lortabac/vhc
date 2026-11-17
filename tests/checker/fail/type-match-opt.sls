;;; match never tests #f: on an opt subject the first pattern is the
;;; error.
(library (tests checker fail type-match-opt)
  (export f)
  (import (chezscheme) (vhc match))

  (define (f k)
    (match (memq k '(a b))
      [(cons x _) x]
      [else 'none])))
