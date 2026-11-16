;;; match patterns and clauses.
(library (tests checker fail syntax-match)
  (export bare wild else-first list-pat unknown twice no-clauses too-few too-many
          nullary-args)
  (import (rnrs) (vhc match) (prefix (ychr ground-types shapes) sh:))

  (define (bare s)
    (match s
      [x 1]))

  (define (wild s)
    (match s
      [_ 1]))

  (define (else-first s)
    (match s
      [else 0]
      [(sh:dot) 1]))

  (define (list-pat xs)
    (match xs
      [(list a b) a]
      [else 0]))

  (define (unknown s)
    (match s
      [(sh:triangle a) a]
      [else 0]))

  (define (twice p)
    (match p
      [(sh:point a a) a]))

  (define (no-clauses s)
    (match s))

  (define (too-few s)
    (match s
      [(sh:point a) a]))

  (define (too-many s)
    (match s
      [(sh:circle a b c) a]))

  (define (nullary-args s)
    (match s
      [(sh:dot x) x])))
