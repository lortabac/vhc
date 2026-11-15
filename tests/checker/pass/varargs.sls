;;; Argument counts: case-lambda, rest parameters, names with several
;;; signatures, and apply.
(library (tests checker pass varargs)
  (export area area-user sum-from count-all bind-local! bind-user strings->symbol
          sum-all show-all show-error add-pairs show-on rest-inside)
  (import (chezscheme))

  ;; One or two sides.
  (define area
    (case-lambda
      [(w) (* w w)]
      [(w h) (* w h)]))

  (define (area-user)
    (+ (area 2) (area 2 3)))

  (define (sum-from start . xs)
    (fold-left + start xs))

  (define (count-all)
    (let ([count-args (lambda xs (length xs))])
      (count-args 1 2 3)))

  ;; Forwards to a helper, with a default for the last arg.
  (define bind-local!
    (case-lambda
      [(table name loc kind) (bind-at! table name loc kind 'local)]
      [(table name loc kind scope) (bind-at! table name loc kind scope)]))

  (define (bind-at! table name loc kind scope)
    (hashtable-set! table name (list loc kind scope)))

  (define (bind-user)
    (let ([t (make-eq-hashtable)])
      (bind-local! t 'x 'here 'var)
      (bind-local! t 'y 'there 'var 'top)
      t))

  (define (strings->symbol . parts)
    (string->symbol (apply string-append parts)))

  (define (sum-all xs)
    (apply + 1 2 xs))

  (define (show-all xs)
    (apply format "~a: ~a" xs))

  (define (show-error e)
    (apply format (condition-message e) (condition-irritants e)))

  (define (add-pairs xs ys)
    (map (lambda (a b) (+ a b)) xs ys))

  (define (show-on x port)
    (display x port)
    (newline port))

  (define (rest-inside)
    (define (tail x . r) r)
    (tail 1 2 3)))
