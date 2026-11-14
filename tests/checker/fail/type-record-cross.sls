;;; Record names of another library at wrong types. An own record with
;;; the same name is another type, though both print as point.
(library (tests checker fail type-record-cross)
  (export f)
  (import (chezscheme) (prefix (tests checker pass records) r:))

  (define-record-type point
    (fields x)
    (sealed #t))

  (define p (make-point 1))

  (define (f)
    (r:make-pt "a" 2)
    (r:point-x p)
    (r:use! (r:new-session))))
