;;; A library for shared-user.sls: multiple values, a case-lambda, a
;;; rest function, a record with a private record in a field, and
;;; error with guard.
(library (tests checker pass shared)
  (export split-sign area sum-all stack new-stack push! stack-items stack-size
          top-name safe-div check-name)
  (import (chezscheme))

  ;; The negative numbers and the others.
  (define (split-sign xs)
    (if (null? xs)
        (values '() '())
        (let-values ([(neg pos) (split-sign (cdr xs))])
          (if (< (car xs) 0)
              (values (cons (car xs) neg) pos)
              (values neg (cons (car xs) pos))))))

  (define area
    (case-lambda
      [(w) (* w w)]
      [(w h) (* w h)]))

  (define (sum-list ns)
    (if (null? ns) 0 (+ (car ns) (sum-list (cdr ns)))))

  (define (sum-all . ns)
    (sum-list ns))

  (define-record-type stack
    (fields (mutable items))
    (sealed #t))

  ;; Private: only in the type of stack's field.
  (define-record-type item
    (fields name size)
    (sealed #t))

  (define (new-stack)
    (make-stack '()))

  (define (push! s name size)
    (stack-items-set! s (cons (make-item name size) (stack-items s))))

  (define (total items)
    (if (null? items) 0 (+ (item-size (car items)) (total (cdr items)))))

  (define (stack-size s)
    (total (stack-items s)))

  (define (top-name s)
    (symbol->string (item-name (car (stack-items s)))))

  (define (safe-div a b)
    (guard (c [(error? c) 0])
      (if (= b 0)
          (error 'safe-div "division by zero" a)
          (/ a b))))

  (define (check-name s)
    (if (string=? s "")
        (error 'check-name "empty name")
        s)))
