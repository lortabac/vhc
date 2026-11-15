;;; An imported case-lambda called with a count no clause takes, and
;;; applied where a fixed clause could run.
(library (tests checker fail type-cross-count)
  (export f g)
  (import (chezscheme) (tests checker pass cross-lib))

  (define (f)
    (pick 1 2 3))

  (define (g xs)
    (apply over xs)))
