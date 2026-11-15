;;; apply of a function with no rest parameter.
(library (tests checker fail type-apply-fixed)
  (export two f)
  (import (chezscheme))

  (define (two a b)
    (+ a b))

  (define (f xs)
    (apply two xs)))
