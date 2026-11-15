;;; A local function has one type: id can't take a number and a string.
(library (tests checker fail type-local-two-types)
  (export f)
  (import (chezscheme))

  (define (f)
    (let ([id (lambda (x) x)])
      (id 1)
      (id "a"))))
