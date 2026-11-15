;;; guard clauses, else and body with different types. The first
;;; clause fixes the result.
(library (tests checker fail type-guard-arms)
  (export f)
  (import (chezscheme))

  (define (f thunk)
    (guard (c [(error? c) "failed"]
              [else 'other])
      (thunk)
      1)))
