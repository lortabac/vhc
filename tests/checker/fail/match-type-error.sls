;;; A pattern of the wrong type gives the type error only: the match
;;; is not checked for missing cases.
(library (tests checker fail match-type-error)
  (export top sub)
  (import (chezscheme) (vhc match) (prefix (ychr ground-types shapes) sh:))

  ;; () on a color.
  (define (top c)
    (match c
      [(sh:red) 0]
      [() 1]))

  ;; () on the center of a circle.
  (define (sub s)
    (match s
      [(sh:dot) 0]
      [(sh:circle () _) 1])))
