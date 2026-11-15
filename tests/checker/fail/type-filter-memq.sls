;;; filter wants a bool predicate. memq gives an opt: wrap it in some?.
(library (tests checker fail type-filter-memq)
  (export live-only)
  (import (chezscheme))

  (define (live-only xs live)
    (filter (lambda (x) (memq x live)) xs)))
