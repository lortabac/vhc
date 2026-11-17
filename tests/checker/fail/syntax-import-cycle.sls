;;; A library that imports itself is an import cycle. Its syntax is
;;; still checked, but it is never typed: g has a type error that is
;;; not reported.
(library (tests checker fail syntax-import-cycle)
  (export)
  (import (chezscheme) (tests checker fail syntax-import-cycle))

  (define (f) (if 1))

  (define (g) (string-length 1)))
