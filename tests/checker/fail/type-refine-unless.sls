;;; (unless b (error ...)) doesn't refine b for what follows.
(library (tests checker fail type-refine-unless)
  (export f)
  (import (chezscheme) (vhc std))

  (define (f k al)
    (let ([b (assq k al)])
      (unless b (error 'f "missing key"))
      (snd b))))
