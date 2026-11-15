;;; Code the typechecker types now: no conditionals that matter, each
;;; own function used at one type.
(library (tests checker pass mono)
  (export
    ;; Prims with rest args
    inc greeting
    ;; Higher-order
    twice apply-to-one compose-add
    ;; Binding forms
    total countdown scaled
    ;; Quasiquote, '(), none and a schema maker
    gen-call empty-list no-value origin)
  (import (chezscheme)
          (vhc std)
          (prefix (ychr ground-types shapes) sh:))

  ;; Prims with rest args.
  (define (inc n)
    (+ n 1))

  (define (greeting name)
    (string-append "hello, " name "!"))

  ;; Higher-order: calls of a parameter, and lambdas as arguments.
  (define (twice f x)
    (f (f x)))

  (define (apply-to-one f)
    (f 1))

  (define (compose-add n)
    (twice (lambda (k) (inc k)) (apply-to-one (lambda (k) (+ k n)))))

  ;; let, let* and letrec.
  (define (total a b)
    (let ([x (* a 2)] [y (* b 3)])
      (let* ([s (+ x y)] [t (* s s)])
        (letrec ([sq (lambda (k) (* k k))])
          (+ t (sq s))))))

  ;; A named let and an internal define.
  (define (countdown n)
    (define step 1)
    (let loop ([i n] [acc '()])
      (if (= i 0)
          acc
          (loop (- i step) (cons i acc)))))

  ;; An internal define that uses another one.
  (define (scaled x)
    (define (double y) (* y 2))
    (define (quad y) (double (double y)))
    (quad (string-length x)))

  ;; Quasiquote with an unquote and a splice.
  (define (gen-call f args)
    `(call ,f ,@args))

  ;; '() and none. A top-level none would be an opt(α) never solved.
  (define empty-list '())

  (define (no-value) none)

  ;; A schema maker.
  (define (origin)
    (sh:make-point 0 0)))
