;;; Generalized top-level names, each used at two types in later
;;; groups.
(library (tests checker pass poly)
  (export map2 ident twice none-yet len len-acc k uses)
  (import (chezscheme))

  ;; A map with an inner named let.
  (define (map2 f xs)
    (let loop ([xs xs] [acc '()])
      (if (null? xs)
          (reverse acc)
          (loop (cdr xs) (cons (f (car xs)) acc)))))

  (define (ident x)
    x)

  (define (twice f x)
    (f (f x)))

  ;; A quoted constant.
  (define none-yet '())

  ;; Two polymorphic functions that call each other.
  (define (len xs)
    (len-acc xs 0))

  (define (len-acc xs n)
    (if (null? xs) n (len-acc (cdr xs) (+ n 1))))

  ;; Not generalized: a number.
  (define k 1)

  (define (uses)
    (map2 string-length (list "a" "bc"))
    (map2 (lambda (n) (+ n k)) (list 1 2))
    (string-length (ident "a"))
    (+ (ident 1) 2)
    (twice (lambda (n) (* n 2)) 3)
    (twice (lambda (s) (string-append s "!")) "a")
    (cons 1 none-yet)
    (cons "a" none-yet)
    (+ (len (list 1)) (len (list "a")))))
