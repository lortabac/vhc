;;; Some rnrs names are not the chezscheme ones (= is r6rs:=): importing
;;; both is a duplicate import, as in Chez. Only two rnrs names are
;;; imported, to keep the output short.
(library (tests checker fail syntax-import-both)
  (export f)
  (import (chezscheme) (only (rnrs) = case))

  (define (f) 1))
