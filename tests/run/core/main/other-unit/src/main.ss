;;; The source of tests/run/core/main/other-unit/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. It is main/normal with Main moved to
;;; hello-0.1-inplace-hello, the kind of unit cabal gives an exe.
;;; GHC's :Main.main stays in unit main (its rOOT_MAIN). main writes
;;; "hello". Exit 0.
(import (chezscheme) (tests core-src))

(define unit "hello-0.1-inplace-hello")

;; x with the header and main:Main's names moved to unit. equal?, not
;; string=?: x is any datum, and a part may be no string.
(define (move x)
  (cond
    [(not (pair? x)) x]
    [(and (eq? (car x) 'header) (equal? (cadr x) "main"))
     (cons 'header (cons unit (map move (cddr x))))]
    [(and (eq? (car x) 'e) (equal? (cadr x) "main") (equal? (caddr x) "Main"))
     (cons 'e (cons unit (cddr x)))]
    [else (map move x)]))

(move
 (main-module '()
   (list
    ;; main = \s -> putBuf "hello\n"# s
    (main-top (lambda () (io-lam (lambda (s) (put-buf "hello\n" s)))))
    run-main-top)))
