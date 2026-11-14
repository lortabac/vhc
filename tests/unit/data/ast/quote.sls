;;; Quoted data by shape, and quasiquote templates.
(library (tests unit data ast quote)
  (export q qq)
  (import (rnrs))

  (define (q)
    (list 'a 1 "s" #\c #t '(1 2) '(a . b) '(a b . c) '#(1 x) '()))

  (define (qq x xs)
    (list `,x `(a b) `(a ,x) `(a ,@xs b) `(a . ,x) `(quote ,x) `(a (b ,x) . c))))
