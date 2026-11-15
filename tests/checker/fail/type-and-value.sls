;;; An and as a value has the type of its last arg, which is a test: a
;;; string is not.
(library (tests checker fail type-and-value)
  (export name-of)
  (import (chezscheme) (vhc std))

  (define (name-of k al)
    ;; Only makes the values of al strings.
    (string-length (snd (car al)))
    (let ([p (assq k al)])
      (and p (snd p)))))
