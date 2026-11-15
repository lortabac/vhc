;;; A case-lambda called with a count no clause takes.
(library (tests checker fail type-case-lambda-count)
  (export area f)
  (import (chezscheme))

  (define area
    (case-lambda
      [(w) (* w w)]
      [(w h) (* w h)]))

  (define (f)
    (area 1 2 3)))
