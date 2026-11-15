;;; Record fields with no type at the end of the library.
(library (tests checker fail type-record-field-free)
  (export make-job job-tags tag-name)
  (import (chezscheme))

  ;; tags only gets '().
  (define-record-type job
    (fields id tags)
    (sealed #t))

  ;; Never made: name is never fixed.
  (define-record-type tag
    (fields name)
    (sealed #t))

  (define (f)
    (job-tags (make-job 1 '()))))
