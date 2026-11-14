;;; A schema field of type type_name: the import says which names get
;;; no type. It is an error with --no-types too, and the library is not
;;; typed, so the use of ss:make-nt gives nothing more.
(library (tests checker fail type-schema-field)
  (export f)
  (import (chezscheme)
          (prefix (ychr ground-types sig_shapes) ss:))

  (define (f t)
    (ss:make-nt t)))
