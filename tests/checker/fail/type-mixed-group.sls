;;; f and g are one group. g is not generalized (its value is a
;;; variable), so f is not generalized over the variable it shares with
;;; g: f has one arg type.
(library (tests checker fail type-mixed-group)
  (export h)
  (import (chezscheme))

  (define (f xs)
    (if (null? xs) 0 (g (cdr xs))))

  (define g f)

  (define (h)
    (f (list 1))
    (f (list "a"))))
