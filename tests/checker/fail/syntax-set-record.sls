;;; The names a record makes can't be set!.
(library (tests checker fail syntax-set-record)
  (export f)
  (import (chezscheme))

  (define-record-type job
    (fields id)
    (sealed #t))

  (define (f)
    (set! job-id car)))
