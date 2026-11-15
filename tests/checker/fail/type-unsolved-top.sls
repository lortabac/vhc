;;; A top-level box that nothing uses: its element type is never
;;; solved.
(library (tests checker fail type-unsolved-top)
  (export)
  (import (chezscheme))

  (define seen (box '())))
