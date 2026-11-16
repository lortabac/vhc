;;; A schema field of type opt(bool) is rejected like any other
;;; opt(bool).
(library (tests checker fail type-schema-opt)
  (export f)
  (import (chezscheme) (prefix (ychr ground-types opt_shapes) os:))

  (define (f x)
    (os:make-flag x)))
