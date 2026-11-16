;;; The literal #f is a bool, not none.
(library (tests checker fail type-false-not-opt)
  (export f)
  (import (chezscheme))

  (define (f k al)
    (if (null? al) #f (assq k al))))
