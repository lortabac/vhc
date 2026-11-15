;;; Names with several signatures or a rest one, used as values: the
;;; use's count picks the signature.
(library (tests checker pass value-of)
  (export sum sorted show-all area areas firsts add total table appended
          pick plus-two)
  (import (chezscheme))

  ;; + at fold-left's 2-arg function.
  (define (sum xs) (fold-left + 0 xs))

  (define (sorted xs) (sort < xs))

  ;; display's 1-arg signature.
  (define (show-all xs) (for-each display xs))

  (define area
    (case-lambda
      [(w) (* w w)]
      [(w h) (* w h)]))

  (define (areas ws) (map area ws))

  ;; A local case-lambda as a value.
  (define (firsts xs)
    (let ([h (case-lambda [(x) x] [(x y) y])])
      (map h xs)))

  (define (add . xs) (apply + xs))

  ;; The rest lambda add at 2 args.
  (define (total xs) (fold-left add 0 xs))

  ;; string=? at 2 args.
  (define (table) (make-hashtable string-hash string=?))

  (define (appended xss) (fold-right append '() xss))

  (define (pick c) ((if c + -) 1 2))

  (define (plus-two) (let ([plus +]) (plus 1 2))))
