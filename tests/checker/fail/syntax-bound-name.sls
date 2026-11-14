;;; Names a binding can't reuse: forms, aux keywords, special
;;; primitives, constructors and C? for a constructor C (also as a
;;; pattern variable).
(library (tests checker fail syntax-bound-name)
  (export f g h shape-name test-name pattern-test wild arrow field-name match-name)
  (import (rnrs) (vhc match) (prefix (ychr ground-types shapes) sh:))

  (define (f when)
    (when 1 2))

  (define (g not)
    not)

  (define (h)
    (let ([else 1])
      else))

  (define (shape-name s)
    (match s
      [(sh:group sh:red items) items]
      [else '()]))

  (define (test-name sh:dot?)
    sh:dot?)

  (define (pattern-test s)
    (match s
      [(sh:group sh:red? items) items]
      [else '()]))

  (define (wild _) 1)

  (define (arrow =>) 1)

  (define (field-name fields) 1)

  (define (match-name)
    (let ([match 1])
      match)))
