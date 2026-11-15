;;; Uses the names of another library at wrong types. The errors are in
;;; this file only.
(library (tests checker fail type-cross-mismatch)
  (export f)
  (import (chezscheme) (tests checker pass cross-lib))

  (define (f)
    (+ (ident 1) 1)
    (string-length (ident 1))
    (hashtable-set! table "k" 1)))
