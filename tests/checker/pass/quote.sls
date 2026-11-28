;;; Quotes typed by their data, and quasiquote templates with unquotes.
(library (tests checker pass quote)
  (export sym nil symbols alist dotted improper numbers strings nested
          gen-ref tagged splice-free splice-syms tail gen-call rest-lambda to-datum
          empty quote-bytes)
  (import (chezscheme) (vhc std))

  ;; Quotes, by shape.
  (define sym 'a)
  (define nil '())
  (define symbols '(a b c))
  (define alist '((a . 1) (b . 2)))
  (define dotted '(1 . 2))
  (define improper '(a b . c))
  (define numbers '#(1 2 3))
  (define strings '#("a" "b"))
  (define nested '(() (1)))

  ;; A free unquote is a datum.
  (define (gen-ref v) `(unbox ,v))

  ;; A symbol unquoted.
  (define (tagged s)
    (symbol->string s)
    `(tag ,s))

  ;; Splices: free, and of a list of symbols.
  (define (splice-free xs) `(a ,@xs))
  (define (splice-syms) `(a ,@symbols))

  ;; After a dot: a list, a datum, or a symbol (an improper list).
  (define (tail xs)
    (map symbol->string xs)
    `(a . ,xs))
  (define (gen-call head args) `(,head . ,args))
  (define (rest-lambda r)
    (symbol->string r)
    (gen-call `lambda `((a . ,r) a)))

  ;; A symbol to a datum.
  (define (to-datum x)
    (symbol->string x)
    `,x)

  ;; The empty datum.
  (define empty `())

  ;; A bytevector unquoted: a quoted constant.
  (define (quote-bytes n) `(quote ,(make-bytevector n 0))))
