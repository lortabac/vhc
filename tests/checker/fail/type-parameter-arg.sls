;;; A parameter is called with no args.
(library (tests checker fail type-parameter-arg)
  (export p f)
  (import (chezscheme))

  (define p (make-parameter 0))

  (define (f)
    (p 1)))
