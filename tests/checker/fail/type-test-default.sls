;;; A test with nothing else to say is a bool: opt->list takes a bool,
;;; and the caller with an opt is the error.
(library (tests checker fail type-test-default)
  (export opt->list f)
  (import (chezscheme))

  (define (opt->list x)
    (if x (list x) '()))

  (define (f k al)
    (opt->list (assq k al))))
