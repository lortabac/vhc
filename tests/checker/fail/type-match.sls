;;; The typing of match: patterns of the wrong type, and arms.
(library (tests checker fail type-match)
  (export after-nil on-point arms field)
  (import (chezscheme) (vhc match) (prefix (ychr ground-types shapes) sh:))

  ;; () makes x a list: the constructor pattern is the error.
  (define (after-nil x)
    (match x
      [() 0]
      [(sh:dot) 1]))

  ;; A list pattern on a point.
  (define (on-point)
    (match (sh:make-point 1 2)
      [(cons a _) a]))

  ;; The arms have one type.
  (define (arms s)
    (match s
      [(sh:dot) 0]
      [else "a"]))

  ;; A sub-pattern of the wrong type: r is a number.
  (define (field s)
    (match s
      [(sh:circle _ ()) 0]
      [else 1])))
