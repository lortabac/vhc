;;; parameterize of a name that is not a parameter.
(library (tests checker fail type-parameterize-not-param)
  (export n f)
  (import (chezscheme))

  (define n 0)

  (define (f)
    (parameterize ([n 1])
      2)))
