;;; A local that is set! is tested, but never refined.
(library (tests checker fail type-refine-set)
  (export f)
  (import (chezscheme) (vhc std))

  (define (f k al)
    (let ([b (assq k al)])
      (set! b (assq k (cdr al)))
      (if b (snd b) 0))))
