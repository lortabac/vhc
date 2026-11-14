;;; Every kind of import set and origin, and a top-level expression.
(library (tests unit data ast imports)
  (export f)
  (import (only (rnrs) define car display)
          (except (rnrs lists) assq)
          (prefix (vhc std) s:)
          (rename (only (chezscheme) cdr) (cdr tail))
          (prefix (ychr ground-types shapes) sh:)
          (only (checker keywords) runtime-keywords))

  (define (f x)
    (s:pair (car (tail x)) sh:dot))

  (display runtime-keywords))
