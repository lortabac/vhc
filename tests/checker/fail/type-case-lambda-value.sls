;;; A case-lambda used as a value takes the clause its use's count
;;; picks. map's α → β picks area's 1-arg clause, number → number, so a
;;; list of strings is an error.
(library (tests checker fail type-case-lambda-value)
  (export area f)
  (import (chezscheme))

  (define area
    (case-lambda
      [(w) (* w w)]
      [(w h) (* w h)]))

  (define (f)
    (map area (list "a"))))
