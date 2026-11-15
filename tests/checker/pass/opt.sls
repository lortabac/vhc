;;; opt values used as values: or with a default, or of two lookups,
;;; and with a some, and the STYLE.md examples of "#f as nothing".
(library (tests checker pass opt)
  (export first-even port-or-default lookup-value lookup-either search live-only
          count-or-zero bump-or-zero second-of positive-or-none?)
  (import (chezscheme) (vhc std))

  ;; A builder with some and none.
  (define (first-even xs)
    (cond
      [(null? xs) none]
      [(even? (car xs)) (some (car xs))]
      [else (first-even (cdr xs))]))

  ;; or with a default.
  (define (port-or-default s)
    (or (string->number s) 8080))

  ;; The STYLE.md let: or with an error.
  (define (lookup-value k env)
    (let ([b (or (assq k env) (error 'lookup-value "unbound" k))])
      (snd b)))

  ;; or of two lookups: an opt.
  (define (lookup-either a b al)
    (or (assq a al) (assq b al)))

  ;; A recursive or of lookups.
  (define (search keys al)
    (if (pair? keys)
        (or (assq (car keys) al) (search (cdr keys) al))
        none))

  ;; some? as a filter predicate.
  (define (live-only xs live)
    (filter (lambda (x) (some? (memq x live))) xs))

  ;; hashtable-lookup, tested and with a default.
  (define (count-or-zero h k)
    (let ([v (hashtable-lookup h k)])
      (if v (+ v 1) 0)))

  (define (bump-or-zero h k)
    (+ (or (hashtable-lookup h k) 0) 1))

  ;; and with a some last.
  (define (second-of p)
    (and p (some (snd p))))

  ;; or with not: the later args see x as not #f.
  (define (positive-or-none? x)
    (or (not x) (> x 0))))
