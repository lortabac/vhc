;;; raise of something that is not a condition.
(library (tests checker fail type-raise-non-condition)
  (export f)
  (import (chezscheme))

  (define (f)
    (raise 'oops)))
