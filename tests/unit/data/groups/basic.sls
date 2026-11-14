;;; Top-level groups: forward refs, a cycle, a record, set! and a
;;; top-level expression.
(library (tests unit data groups basic)
  (export area make-point point-x point-y ev? od? push! total)
  (import (rnrs))

  ;; Uses a later function and the record.
  (define (area p)
    (* (side p) (point-y p)))

  (define (side p)
    (point-x p))

  (define-record-type point
    (fields x y)
    (sealed #t))

  ;; Mutual recursion.
  (define (ev? n)
    (if (= n 0) #t (od? (- n 1))))

  (define (od? n)
    (if (= n 0) #f (ev? (- n 1))))

  ;; A variable set from a function and from the top level.
  (define acc '())

  (define (push! x)
    (set! acc (cons x acc)))

  (define (total)
    (length acc))

  (push! 1)

  (set! acc '()))
