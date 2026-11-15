;;; set! of a local: the value has the local's type.
(library (tests checker fail type-set-local)
  (export f)
  (import (chezscheme))

  (define (f)
    (let ([n 0])
      (set! n "a")
      n)))
