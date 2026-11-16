;;; [e => f] in cond needs an opt.
(library (tests checker fail type-cond-arrow)
  (export f)
  (import (chezscheme))

  (define (f xs)
    (cond
      [(null? xs) => (lambda (x) 1)]
      [else 0])))
