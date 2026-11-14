;;; Nothing may come after the library form.
(library (tests checker fail syntax-read-trailing)
  (export f)
  (import (rnrs))

  (define (f) 1))

(define (g) 2)
