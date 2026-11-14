;;; case: an else, and keys in a list.
(library (tests checker fail syntax-case)
  (export no-else atom-key)
  (import (rnrs))

  (define (no-else x)
    (case x
      [(1) 'one]))

  (define (atom-key x)
    (case x
      [1 'one]
      [else 'other])))
