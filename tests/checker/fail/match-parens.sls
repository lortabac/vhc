;;; Patterns of the wrong shape: forgotten parens on a nullary
;;; constructor, and a wrong number of fields.
(library (tests checker fail match-parens)
  (export in-field whole arity)
  (import (chezscheme) (vhc match) (prefix (ychr ground-types shapes) sh:))

  ;; sh:red without parens would match any color.
  (define (in-field s)
    (match s
      [(sh:group sh:red _) 0]
      [else 1]))

  ;; A bare name as a whole clause.
  (define (whole c)
    (match c
      [sh:red 0]
      [else 1]))

  ;; circle has 2 fields.
  (define (arity s)
    (match s
      [(sh:circle c) 0]
      [else 1])))
