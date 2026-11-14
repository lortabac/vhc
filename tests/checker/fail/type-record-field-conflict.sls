;;; Record fields used at two types.
(library (tests checker fail type-record-field-conflict)
  (export f g h)
  (import (chezscheme))

  (define-record-type job
    (fields id state)
    (sealed #t))

  ;; Fixes state as a symbol and id as a number.
  (define j (make-job 1 'new))

  ;; The field message, citing the constructor's arg.
  (define (f)
    (string-length (job-state j)))

  ;; A value read from a field, then used at another type: a plain
  ;; mismatch.
  (define (get-id k)
    (job-id k))

  (define (g)
    (string-length (get-id j)))

  (define-record-type task
    (fields name)
    (sealed #t))

  ;; The let links the field, string-length fixes it through s.
  (define (h t)
    (let ([s (task-name t)])
      (string-length s)))

  ;; The field message, citing the accessor in the let.
  (define (k)
    (+ (task-name (make-task "a")) 1)))
