;;; error with a string who, and with a symbol message.
(library (tests checker fail type-error-who)
  (export f g)
  (import (chezscheme))

  (define (f)
    (error "f" "bad"))

  (define (g)
    (error 'g 'bad)))
