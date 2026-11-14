;;; Imports: a missing library, a library checked code can't import,
;;; and a clash.
(library (tests checker fail syntax-import)
  (export f)
  (import (rnrs) (rnrs nosuch) (ychr var) (rename (only (rnrs) car) (car cdr)))

  (define (f x) x))
