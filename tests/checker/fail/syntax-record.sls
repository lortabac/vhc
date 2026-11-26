;;; define-record-type: only at the top level, only fields, sealed,
;;; nongenerative and parent, once each, (sealed BOOLEAN),
;;; (nongenerative [UID]), no parent in a typed check, good field and
;;; name specs, no field twice. A record name is not a value.
(library (tests checker fail syntax-record)
  (export make-point make-node make-twice make-dup inner name-value make-sealed2
          make-sealed-num make-bad-field)
  (import (rnrs))

  (define-record-type point
    (fields x y)
    (protocol (lambda (new) (lambda (x) (new x x)))))

  (define-record-type node
    (parent point)
    (fields z))

  (define-record-type twice
    (fields a)
    (fields b))

  (define-record-type dup
    (fields a (mutable a)))

  (define (inner)
    (define-record-type local (fields v))
    1)

  (define (name-value) point)

  (define-record-type sealed2
    (fields a)
    (sealed #t)
    (sealed #t))

  (define-record-type sealed-num
    (fields a)
    (sealed 1))

  (define-record-type bad-field
    (fields (mutable a b) (other c) 1))

  (define-record-type (bad-name make-bad-name)
    (fields a))

  (define-record-type nongen-twice
    (fields a)
    (nongenerative)
    (nongenerative u))

  (define-record-type nongen-bad
    (fields a)
    (nongenerative "u"))

  (define-record-type nongen-two
    (fields a)
    (nongenerative u v)))
