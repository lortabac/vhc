;;; A tiny library header: the fixture that proves a fixture .sls reaches
;;; neither make build nor the typed check (spec §12, §16).
#| Note [The file's own Note]

The Note a citation in another file finds by its title (spec §7): one title
in the fixture tree, so a citation of it with no `in` is the guess, and one
with `in (nested lib)` the link.
|#
#| And the fixture that proves a page marks a block comment, which can
   run over two lines, a string that does too, and the spaces a line
   ends with (spec §3, §4.3). |#
(library (code-explorer tests fixtures tree nested lib)
  (export twice label)
  (import (chezscheme))   

  ;; n doubled.
  (define (twice n) (* n 2))

  ;; A string and a number, for the page's other two classes, and a
  ;; string over two lines, which is one token. Its citation names a
  ;; file this tree has no Note of that title in, so it is plain and a
  ;; row of the report's third section (Note [A token crosses
  ;; lines] in (code-explorer scheme-markup), §7).
  (define (label)
    "twice
2"))
