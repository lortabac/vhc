;;; Record names called with a wrong number of arguments.
(library (tests checker fail type-record-ctor-count)
  (export f)
  (import (chezscheme))

  (define-record-type job
    (fields id state)
    (sealed #t))

  (define (f j)
    (make-job 1)
    (make-job 1 'a 2)
    (job-id j j)
    (job?)
    (make-job 1 'a)))
