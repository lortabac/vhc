;;; The smallest library: one function.
(library (tests checker pass hello)
  (export hello)
  (import (rnrs))

  (define (hello) "hello"))
