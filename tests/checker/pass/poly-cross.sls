;;; Uses the names of another library at two types. Record names are
;;; holes for now: no diag.
(library (tests checker pass poly-cross)
  (export f)
  (import (chezscheme) (tests checker pass cross-lib))

  (define (f)
    (map2 string-length (list "a"))
    (map2 (lambda (n) (+ n 1)) (list 1))
    (string-length (ident "a"))
    (+ (ident 1) count)
    (hashtable-set! table 'b 2)
    (+ 1 (hashtable-ref table 'a 0))
    (bump!)
    (point-y-set! (make-point 1 2) 3)
    (point-x (make-point 1 2))))
