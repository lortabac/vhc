;;; A project library for tests/unit/scope.ss and the scope goldens.
(library (tests unit data scope dep)
  (export f g)
  (import (chezscheme))

  (define (f x) x)

  (define g 1))
