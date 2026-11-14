;;; parameterize: the value has the parameter's type.
(library (tests checker fail type-parameterize)
  (export p f)
  (import (chezscheme))

  (define p (make-parameter 0))

  (define (f)
    (parameterize ([p "a"])
      1)))
