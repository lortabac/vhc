;;; A library for the pages of an import (spec §5.4, §12): a name it
;;; defines, whose anchor is its definition, and a name it only exports,
;;; whose anchor is in the export list.
(library (nested base)
  (export twice missing)
  (import (chezscheme))

  ;; n doubled.
  (define (twice n) (* n 2)))
