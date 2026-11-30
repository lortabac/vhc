;;; Unquotes of types other than datum, symbol, number, string, char,
;;; bool and bytevector.
(library (tests checker fail type-unquote)
  (export a-list lists not-a-list tail-lists an-opt gen-ref caller)
  (import (chezscheme) (vhc std))

  (define (a-list) `(a ,(list 1 2)))

  (define (lists) `(a ,@(list (list 'b))))

  (define (not-a-list) `(a ,@1))

  ;; After a dot, the tail is one of those types or a list of them.
  (define (tail-lists) `(a . ,(list (list 1))))

  (define (an-opt k) `(a ,(memq k '(a b))))

  ;; A free unquote defaults to datum, so a symbol caller fails.
  (define (gen-ref v) `(unbox ,v))
  (define (caller) (gen-ref 'x)))
