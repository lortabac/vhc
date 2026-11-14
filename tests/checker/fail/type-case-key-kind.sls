;;; A string as a case key: keys are symbols, numbers or chars.
(library (tests checker fail type-case-key-kind)
  (export f)
  (import (chezscheme))

  (define (f s)
    (case s
      [("a") 1]
      [else 2])))
