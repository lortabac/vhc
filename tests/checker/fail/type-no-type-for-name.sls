;;; list? has no type: one diag, at the first use.
(library (tests checker fail type-no-type-for-name)
  (export f)
  (import (chezscheme))

  (define (f x y)
    (and (list? x) (list? y))))
