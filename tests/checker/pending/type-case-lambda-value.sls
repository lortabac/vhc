;;; A case-lambda used as a value takes the clause that fits (value-of).
;;; Used as a value it is a hole for now, so this file types. It moves to
;;; fail/, with its .expected, once value-of is typed.
(library (tests checker pending type-case-lambda-value)
  (export area f)
  (import (chezscheme))

  (define area
    (case-lambda
      [(w) (* w w)]
      [(w h) (* w h)]))

  ;; No clause of area takes a string.
  (define (f)
    (map area (list "a"))))
