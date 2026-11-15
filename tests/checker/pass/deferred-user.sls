;;; Uses deferred.sls: refines its opt, takes the or of two of its
;;; lookups, unquotes into its datum helper, and maps its case-lambda.
(library (tests checker pass deferred-user)
  (export value-of-key either quoted areas live-count)
  (import (chezscheme) (vhc std) (tests checker pass deferred))

  (define (value-of-key k al)
    (let ([p (lookup k al)])
      (if p (+ (snd p) 1) 0)))

  ;; From l, else from r, else the first of xs.
  (define (either xs l r)
    (or (lookup 'a l) (lookup 'b r) (and (pair? xs) (some (car xs)))))

  ;; A known symbol as is, any other one quoted.
  (define (quoted x)
    (if (memq x syms) (gen `,x) (gen `(quote ,x))))

  (define (areas ws)
    (map area ws))

  (define (live-count xs)
    (length (after-live xs))))
