;;; A tiny library header: the fixture that proves a fixture .sls reaches
;;; neither make build nor the typed check (spec §12, §16).
#| And the fixture that proves a page marks a block comment, which can
   run over two lines, a string that does too, and the spaces a line
   ends with (spec §3, §4.3). |#
(library (code-explorer tests fixtures tree nested lib)
  (export twice label)
  (import (chezscheme))   

  ;; n doubled.
  (define (twice n) (* n 2))

  ;; A string and a number, for the page's other two classes, and a
  ;; string over two lines, which is one token (Note [A token crosses
  ;; lines] in (code-explorer scheme-markup)).
  (define (label)
    "twice
2"))
