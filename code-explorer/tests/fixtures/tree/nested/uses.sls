;;; The page of a file that imports one (spec §5.4, §4.4): a local binder,
;;; a top-level definition used further down, a use of the library's
;;; definition, a use of the name it only exports, and a name that resolves
;;; to nothing. No (chezscheme) here: that library claims every name it
;;; doesn't, and then nothing on the page is left unresolved.
(library (nested uses)
  (export call)
  (import (nested base))

  ;; A local binder, used in its own body.
  (define (add-one n) n)

  ;; The kinds of use in one body: a local, a top-level definition, the
  ;; library's definition, the name it only exports, and one that resolves
  ;; to nothing.
  (define (call n)
    (let ([m (add-one n)])
      (twice m)
      missing
      ghost
      m)))
