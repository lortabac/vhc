;;; A set! target is not generalized: acc has one type, and push-n! and
;;; push-s! share it (its element type is in the environment).
(library (tests checker fail type-set-generalize)
  (export push-n! push-s!)
  (import (chezscheme))

  (define acc '())

  (define (push-n! x)
    (set! acc (cons x acc)))

  (define (push-s! s)
    (set! acc (cons s acc)))

  (push-n! 1)
  (push-s! "a"))
