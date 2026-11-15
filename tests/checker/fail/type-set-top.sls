;;; set! of a top-level name: the value has the name's type.
(library (tests checker fail type-set-top)
  (export count reset!)
  (import (chezscheme))

  (define count 0)

  (define (reset!)
    (set! count 'none)))
