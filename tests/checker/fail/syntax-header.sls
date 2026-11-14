;;; Header errors: a version, a renamed export, an export twice.
(library (tests checker fail syntax-header (1))
  (export f (rename (f g)) f)
  (import (rnrs))

  (define (f) 1))
