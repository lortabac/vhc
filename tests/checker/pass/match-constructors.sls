;;; match on constructors, and an else in a match (on purpose: it is
;;; here to be covered). match is a hole for now, so this types; it
;;; must still type once match is typed.
(library (tests checker pass match-constructors)
  (export shape-size color-name)
  (import (chezscheme)
          (vhc match)
          (prefix (ychr ground-types shapes) sh:))

  ;; Matches on constructors.
  (define (shape-size s)
    (match s
      [(sh:dot) 0]
      [(sh:circle (sh:point x _) r) (+ x r)]
      [(sh:square _ side) side]
      [(sh:rect _ w h) (* w h)]
      [(sh:group _ items) (length items)]))

  (define (color-name c)
    (match c
      [(sh:red) "red"]
      [else "other"])))
