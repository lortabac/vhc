;;; A missing library hides the unbound names of the file (frob may
;;; come from it), but the body is still checked.
(library (tests checker fail syntax-missing-import)
  (export f)
  (import (rnrs) (tests checker fail nosuch))

  (define (f x)
    (if (frob x) 1)))
