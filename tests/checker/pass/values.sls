;;; Multiple values: helpers that return values, let-values at the
;;; callers, an error arm next to values arms.
(library (tests checker pass values)
  (export split-nums sum fold-args use two one-of count-down call-thunk
          thunk-user nothing)
  (import (chezscheme))

  ;; The negatives and the others. Recursive through let-values.
  (define (split-nums xs)
    (cond
      [(null? xs) (values '() '())]
      [else
       (let-values ([(negs others) (split-nums (cdr xs))])
         (if (< (car xs) 0)
             (values (cons (car xs) negs) others)
             (values negs (cons (car xs) others))))]))

  (define (sum xs)
    (if (null? xs) 0 (+ (car xs) (sum (cdr xs)))))

  ;; An error arm next to two values arms.
  (define (fold-args op xs)
    (let-values ([(negs others) (split-nums xs)])
      (case op
        [(add) (values (sum negs) (sum others))]
        [(count) (values (length negs) (length others))]
        [else (error 'fold-args "unknown op" op)])))

  ;; let*-values with two formals, one formal and none.
  (define (use xs)
    (let*-values ([(a b) (fold-args 'add xs)]
                  [(n) (length xs)]
                  [() (values)])
      (+ a b n)))

  (define (two)
    (values 1 "two"))

  ;; (values x) is x.
  (define (one-of x)
    (values x))

  ;; A named let that returns values.
  (define (count-down n)
    (let loop ([i n] [steps 0])
      (if (= i 0)
          (values i steps)
          (loop (- i 1) (+ steps 1)))))

  (define (call-thunk f)
    (f))

  ;; A later group: call-thunk takes a thunk of one value.
  (define (thunk-user)
    (call-thunk (lambda () (string-length "a"))))

  ;; (values) as the last expression of a body.
  (define (nothing x)
    (display x)
    (values)))
