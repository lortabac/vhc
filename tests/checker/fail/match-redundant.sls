;;; Clauses that can never match, and an else that is never used.
(library (tests checker fail match-redundant)
  (export twice by-two nested many else-enum else-list dead-and-missing)
  (import (chezscheme) (vhc match) (prefix (ychr ground-types shapes) sh:))

  ;; The same clause twice.
  (define (twice c)
    (match c
      [(sh:red) 0]
      [(sh:red) 1]
      [(sh:green) 2]
      [(sh:blue) 3]))

  ;; The last clause is covered by the two above it together.
  (define (by-two xs)
    (match xs
      [() 0]
      [(cons _ ()) 1]
      [(cons _ (cons _ _)) 2]
      [(cons _ _) 3]))

  ;; A nested pattern covered by a wider one.
  (define (nested s)
    (match s
      [(sh:group _ items) (length items)]
      [(sh:group (sh:red) _) 1]
      [else 2]))

  ;; Several dead clauses in one match.
  (define (many c)
    (match c
      [(sh:red) 0]
      [(sh:green) 1]
      [(sh:blue) 2]
      [(sh:red) 3]
      [(sh:green) 4]))

  ;; An else after all the colors.
  (define (else-enum c)
    (match c
      [(sh:red) 0]
      [(sh:green) 1]
      [(sh:blue) 2]
      [else 3]))

  ;; An else after () and cons.
  (define (else-list xs)
    (match xs
      [() 0]
      [(cons _ _) 1]
      [else 2]))

  ;; A dead clause and a missing case in one match: both are errors.
  (define (dead-and-missing c)
    (match c
      [(sh:red) 0]
      [(sh:red) 1])))
