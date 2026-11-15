;;; Rest args of two types: a rest parameter is a list, so they have
;;; one type. A top-level name and a local.
(library (tests checker fail type-rest-mixed)
  (export f g h)
  (import (chezscheme))

  (define (f . xs)
    xs)

  (define (g)
    (f 1 "a"))

  (define (h)
    (let ([k (lambda xs xs)])
      (k 'a 1))))
