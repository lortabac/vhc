;;; Tests on opt values, used only as tests (the arms don't use the
;;; content), the not form, and a test that defaults to bool.
(library (tests checker pass opt-tests)
  (export live? count-hits has-key? describe nonempty? first-in? parse-or-zero negate-all
          flag-count check-live)
  (import (chezscheme) (vhc std))

  ;; if and when on memq and assq.
  (define (live? x live)
    (if (memq x live) 1 0))

  (define (count-hits k al n)
    (when (assq k al)
      (set-box! n (+ (unbox n) 1))))

  ;; not of a predicate and of an opt.
  (define (has-key? k al)
    (not (not (assq k al))))

  (define (describe xs)
    (cond
      [(not (null? xs)) 'some]
      [else 'none]))

  (define (nonempty? xs)
    (not (null? xs)))

  ;; An opt as an and arg, in a test.
  (define (first-in? xs ys)
    (if (and (pair? xs) (memq (car xs) ys)) #t #f))

  ;; cond's => on string->number.
  (define (parse-or-zero s)
    (cond
      [(string->number s) => (lambda (n) n)]
      [else 0]))

  ;; not as a value.
  (define (negate-all bs)
    (map not bs))

  ;; Nothing fixes flag: it is a bool by default.
  (define (flag-count flag)
    (if flag 1 0))

  ;; assert on an opt.
  (define (check-live x live)
    (assert (memq x live))
    x))
