;;; The tests of when and unless are tests.
(library (tests checker fail type-when-test)
  (export f g)
  (import (chezscheme))

  (define (f)
    (when 1 (display "a")))

  (define (g)
    (unless "b" (display "c"))))
