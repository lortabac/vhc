;;; A tiny library header: the fixture that proves a fixture .sls reaches
;;; neither make build nor the typed check (spec §12, §16).
(library (code-explorer tests fixtures tree nested lib)
  (export twice)
  (import (chezscheme))

  ;; n doubled.
  (define (twice n) (* n 2)))
