;;; The args of an or but the last must be a bool or an opt that fits
;;; the last arg.
(library (tests checker fail type-or-arg)
  (export empty-or-zero name-or-default first-or-d)
  (import (chezscheme))

  ;; A bool, the last a number.
  (define (empty-or-zero s)
    (or (null? s) 0))

  ;; A string, the last a string.
  (define (name-or-default x)
    (string-length x)
    (or x "none"))

  ;; A number, the last of any type.
  (define (first-or-d d)
    (or 1 d)))
