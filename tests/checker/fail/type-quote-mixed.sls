;;; Quotes whose items have different types, and quotes where another
;;; type is expected.
(library (tests checker fail type-quote-mixed)
  (export alist-of-lists mixed vec two-lists many in-cons nil-datum)
  (import (chezscheme) (vhc std))

  ;; (a 1 2) is (a . (1 2)): a list of a symbol and numbers.
  (define alist-of-lists '((a 1 2)))

  (define mixed '(a "b"))

  (define vec '#(1 a))

  (define two-lists '((a) (1)))

  ;; One error, at the 1.
  (define many '(a 1 2 3))

  (define (in-cons) (cons 1 '(a)))

  ;; '() is a list, not a datum: write `().
  (define (nil-datum) (datum-null? '())))
