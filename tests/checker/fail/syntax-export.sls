;;; Exports: defined here, and no re-exports.
(library (tests checker fail syntax-export)
  (export f missing car)
  (import (rnrs))

  (define (f) 1))
