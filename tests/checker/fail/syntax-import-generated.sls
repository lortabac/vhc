;;; A generated library is imported whole, with prefix only.
(library (tests checker fail syntax-import-generated)
  (export f)
  (import (chezscheme)
          (only (ychr ground-types shapes) make-point)
          (ychr ground-types sx))

  (define (f) 1))
