;;; An opt of a type that can be #f: an opt(bool), an opt(opt(…)).
(library (tests checker fail type-opt-bool)
  (export a lookup empty)
  (import (chezscheme) (vhc std))

  (define a (some #f))

  (define (lookup k al)
    (some (assq k al)))

  (define (empty xs)
    (some (null? xs))))
