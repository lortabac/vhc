;;; A library that other fixtures import: generalized functions, a
;;; table solved by a later use, a set! target, a record, case-lambdas
;;; and a rest function.
(library (tests checker pass cross-lib)
  (export map2 ident table count bump! point make-point point-x point-y-set! pick
          over join-all)
  (import (chezscheme))

  (define (map2 f xs)
    (if (null? xs) '() (cons (f (car xs)) (map2 f (cdr xs)))))

  (define (ident x)
    x)

  ;; Not generalized: solved by the expression below.
  (define table (make-eq-hashtable))

  (hashtable-set! table 'a 1)

  ;; A set! target: not generalized.
  (define count 0)

  (define (bump!)
    (set! count (+ count 1)))

  (define-record-type point
    (fields x (mutable y))
    (sealed #t))

  ;; Fixes the fields of point.
  (define origin (make-point 0 0))

  ;; The last of one or two args.
  (define pick
    (case-lambda
      [(x) x]
      [(x y) y]))

  ;; The first, or the rest after it.
  (define over
    (case-lambda
      [(x) x]
      [(x . r) r]))

  (define (join-all . strs)
    (apply string-append strs)))
