;;; A library for deferred-user.sls: a lookup that gives an opt, a
;;; case-lambda, a list of symbols, a datum helper and an => clause.
(library (tests checker pass deferred)
  (export lookup area syms gen after-live)
  (import (chezscheme) (vhc std))

  ;; The first pair of al whose key is k.
  (define (lookup k al)
    (cond
      [(null? al) none]
      [(eq? (fst (car al)) k) (some (car al))]
      [else (lookup k (cdr al))]))

  (define area
    (case-lambda
      [(w) (* w w)]
      [(w h) (* w h)]))

  (define syms '(a b c))

  (define (gen v)
    `(unbox ,v))

  ;; The symbols after live, if live is in xs.
  (define (after-live xs)
    (cond
      [(memq 'live xs) => cdr]
      [else '()])))
