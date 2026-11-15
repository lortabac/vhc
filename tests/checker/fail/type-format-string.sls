;;; format whose first arg is not a string. The #f port form of Chez
;;; is rejected on purpose: only the format string comes first.
(library (tests checker fail type-format-string)
  (export f g)
  (import (chezscheme))

  (define (f)
    (format 'x 1))

  (define (g n)
    (format #f "~a" n)))
