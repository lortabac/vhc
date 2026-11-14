;;; Tests for the sample compiler's reader, (tests sample reader).
(import (chezscheme) (tests harness) (vhc match) (vhc std)
        (prefix (ychr ground-types sample_core) core:) (tests sample reader))

;;; Helpers

;; The data in text.
(define (data-of text)
  (let ([p (open-string-input-port text)])
    (let loop ([acc '()])
      (let ([x (read p)])
        (if (eof-object? x)
            (reverse acc)
            (loop (cons x acc)))))))

(define (show-op o)
  (match o
    [(core:add) '+]
    [(core:sub) '-]
    [(core:mul) '*]
    [(core:less) '<]
    [(core:num_eq) '=]))

;; An expr as an s-expression.
(define (show e)
  (match e
    [(core:lit (core:num n)) n]
    [(core:lit (core:str s)) s]
    [(core:lit (core:ch c)) c]
    [(core:lit (core:truth b)) b]
    [(core:lit (core:sym s)) (list 'quote s)]
    [(core:ref name _) name]
    [(core:prim o args) (cons (show-op o) (map show args))]
    [(core:app f args) (cons* 'call (show f) (map show args))]
    [(core:lam name params body) (list 'lambda (or name '-) params (show body))]
    [(core:branch a b c) (list 'if (show a) (show b) (show c))]
    [(core:local bs body)
     (list 'let
           (map (lambda (b) (list (core:binding-name b) (show (core:binding-value b))))
                bs)
           (show body))]
    [(core:seq es) (cons 'begin (map show es))]
    [(core:hole) 'hole]))

(define (read-text text)
  (read-program (data-of text)))

;; (defs main diags): defs is ((name shown form) ...), main is the shown
;; main or none-main, diags is ((form message) ...).
(define (run text)
  (let-values ([(prog diags) (read-text text)])
    (list (map (lambda (d)
                 (list (core:def-name d) (show (core:def-value d)) (core:def-form d)))
               (core:program-defs prog))
          (match (core:program-main prog)
            [(core:empty) 'none-main]
            [(core:full e) (show e)])
          (map (lambda (d) (list (core:diag-form d) (core:diag-message d))) diags))))

;; The main of text, which must read with no diagnostics.
(define (main-of text)
  (let ([r (run text)])
    (if (null? (caddr r)) (cadr r) (list 'diags (caddr r)))))

;; The diagnostics of text.
(define (diags-of text) (caddr (run text)))

;; The main expr itself, for looking at boxes.
(define (main-expr text)
  (let-values ([(prog diags) (read-text text)])
    (match (core:program-main prog)
      [(core:empty) core:hole]
      [(core:full e) e])))

;;; Forms

(check-equal! "number" 42 (main-of "42"))
(check-equal! "negative number" -3 (main-of "-3"))
(check-equal! "string" "hi" (main-of "\"hi\""))
(check-equal! "char" #\a (main-of "#\\a"))
(check-equal! "true" #t (main-of "#t"))
(check-equal! "false" #f (main-of "#f"))
(check-equal! "name" 'x (main-of "x"))
(check-equal! "ref box holds 0" 0
              (match (main-expr "x")
                [(core:ref _ uses) (unbox uses)]
                [else -1]))
(check! "two refs, two boxes"
        (match (main-expr "(f x x)")
          [(core:app _ (cons (core:ref _ b1) (cons (core:ref _ b2) ())))
           (not (eq? b1 b2))]
          [else #f]))
(check-equal! "quoted symbol" ''foo (main-of "'foo"))
(check-equal! "quote form" ''foo (main-of "(quote foo)"))
(check-equal! "quoted keyword is data" ''define (main-of "'define"))
(check-equal! "quoted vs plain" '(call f 'x x) (main-of "(f 'x x)"))
(check-equal! "lambda" '(lambda - (a b) a) (main-of "(lambda (a b) a)"))
(check-equal! "lambda, no params" '(lambda - () 1) (main-of "(lambda () 1)"))
(check-equal! "if" '(if #t 1 2) (main-of "(if #t 1 2)"))
(check-equal! "let" '(let ((x 1) (y 2)) (+ x y)) (main-of "(let ([x 1] [y 2]) (+ x y))"))
(check-equal! "let, no bindings" '(let () 1) (main-of "(let () 1)"))
(check-equal! "begin" '(begin 1 2) (main-of "(begin 1 2)"))
(check-equal! "begin, one" '(begin 1) (main-of "(begin 1)"))
(check-equal! "ops" '((+) (+ 1 2 3) (- 1) (* 2 3) (< 1 2) (= 1 1))
              (map main-of '("(+)" "(+ 1 2 3)" "(- 1)" "(* 2 3)" "(< 1 2)" "(= 1 1)")))
(check-equal! "op values" '(#t #t #t #t #t)
              (map (lambda (text pred)
                     (match (main-expr text)
                       [(core:prim o _) (pred o)]
                       [else #f]))
                   '("(+ 1)" "(- 1)" "(* 1)" "(< 1 2)" "(= 1 2)")
                   (list core:add? core:sub? core:mul? core:less? core:num_eq?)))
(check-equal! "call" '(call f 1 2) (main-of "(f 1 2)"))
(check-equal! "call, no args" '(call f) (main-of "(f)"))
(check-equal! "call of a lambda" '(call (lambda - (x) x) 1)
              (main-of "((lambda (x) x) 1)"))
(check-equal! "call of a literal" '(call 1 2) (main-of "(1 2)"))
(check-equal! "nested"
              '(let ((f (lambda - (n) (if (< n 1) 1 (* n (call f (- n 1)))))))
                 (call f 5))
              (main-of "(let ([f (lambda (n) (if (< n 1) 1 (* n (f (- n 1)))))]) (f 5))"))
(check-equal! "names with odd chars" '(call a-b? c_d! e/f<g>=h* x1)
              (main-of "(a-b? c_d! e/f<g>=h* x1)"))

;;; Defines and the program

(check-equal! "forms counts every top-level form" '(3 0)
              (map (lambda (text)
                     (let-values ([(prog diags) (read-text text)])
                       (core:program-forms prog)))
                   '("(define 5 1) 1.5 x" "")))

(check-equal! "define" '(((x 1 1)) none-main ()) (run "(define x 1)"))
(check-equal! "function define" '(((f (lambda f (a) a) 1)) none-main ())
              (run "(define (f a) a)"))
(check-equal! "function define, lam name" 'f
              (let-values ([(prog diags) (read-text "(define (f a) a)")])
                (match (core:program-defs prog)
                  [(cons d _)
                   (match (core:def-value d)
                     [(core:lam name _ _) name]
                     [else none])]
                  [() none])))
(check-equal! "form numbers" '(((a 1 1) (b 2 2) (c 3 3)) none-main ())
              (run "(define a 1) (define b 2) (define c 3)"))
(check-equal! "defines and main" '(((a 1 1)) (+ a 1) ()) (run "(define a 1) (+ a 1)"))
(check! "no main is empty"
        (let-values ([(prog diags) (read-text "(define a 1)")])
          (core:empty? (core:program-main prog))))
(check-equal! "empty program" '(() none-main ()) (run ""))

;;; Diagnostics

(check-equal! "not an integer" '((1 "not an integer: 1.5")) (diags-of "1.5"))
(check-equal! "not an integer, fraction" '((1 "not an integer: 1/2")) (diags-of "1/2"))
(check-equal! "keyword as value" '((1 "keyword + used as a value")) (diags-of "+"))
(check-equal! "keyword if as value" '((1 "keyword if used as a value"))
              (diags-of "(f if)"))
(check-equal! "bind a keyword"
              '((1 "can't bind the keyword if")
                (2 "can't bind the keyword lambda")
                (3 "can't bind the keyword +"))
              (diags-of "(define if 1) (define (f lambda) 1) (let ([+ 1]) 2)"))
(check-equal! "not a name"
              '((1 "not a name: 5") (2 "not a name: 1"))
              (diags-of "(define 5 1) (lambda (1) 1)"))
(check-equal! "bad names"
              '((1 "bad name \"\": it is empty")
                (2 "bad name \"1x\": it doesn't start with a letter")
                (3 "bad name \"-x\": it doesn't start with a letter")
                (4 "bad name \"x.1\": it has a dot (the renamer adds .1, .2, ...)")
                (5 "bad name \"a b\": it has #\\space in it"))
              (diags-of (string-append "(define || 1) (define 1x 1) (define -x 1)"
                                       " (define x.1 1) (define |a b| 1)")))
(check-equal! "empty begin" '((1 "empty begin")) (diags-of "(begin)"))
(check-equal! "wrong lengths"
              '((1 "wrong number of parts in if: has 2, wants 3")
                (2 "wrong number of parts in quote: has 0, wants 1")
                (3 "wrong number of parts in define: has 1, wants 2")
                (4 "wrong number of parts in lambda: has 3, wants 2")
                (5 "wrong number of parts in let: has 1, wants 2"))
              (diags-of (string-append "(define a (if 1 2)) (define b (quote)) (define x)"
                                       " (define c (lambda (x) a b)) (let ())")))
(check-equal! "only a symbol can be quoted"
              '((1 "only a symbol can be quoted: 5")
                (2 "only a symbol can be quoted: (1 2)")
                (3 "only a symbol can be quoted: (quote x)"))
              (diags-of "(define a '5) (define b '(1 2)) ''x"))
(check-equal! "define inside" '((1 "define is only for the top level"))
              (diags-of "(let ([x 1]) (define y 2))"))
(check-equal! "not a list"
              '((1 "not a list: (f . x)")
                (2 "not a list: x")
                (3 "not a list: (f . a)")
                (4 "not a list: (define x . 1)")
                (5 "not a list: x"))
              (diags-of (string-append "(define a (f . x)) (define b (lambda x 1))"
                                       " (define (f . a) 1) (define x . 1) (let x 1)")))
(check-equal! "()" '((1 "() is not an expression")) (diags-of "()"))
(check-equal! "vector" '((1 "a vector is not an expression: #(1 2)")) (diags-of "#(1 2)"))
(check-equal! "other datum" '((1 "not an expression: #&1")) (diags-of "#&1"))
(check-equal! "bad let bindings"
              '((1 "bad let binding: (x)")
                (1 "bad let binding: x")
                (1 "bad let binding: (x 1 2)"))
              (diags-of "(let ([x] x [x 1 2]) 1)"))
(check-equal! "bad let binding is dropped" '(let ((y 2)) y)
              (cadr (run "(let ([x] [y 2]) y)")))
(check-equal! "only the last form"
              '((1 "only the last form can be an expression")
                (2 "only the last form can be an expression"))
              (diags-of "1 2 (define a 1) 3"))
(check-equal! "expression before the last is still read"
              '((1 "only the last form can be an expression") (1 "not an integer: 1.5"))
              (diags-of "1.5 2"))
(check-equal! "hole in place" '(+ 1 hole) (cadr (run "(+ 1 1.5)")))
(check-equal! "bad main is a hole" 'hole (cadr (run "#(1)")))
(check-equal! "order in a call"
              '((1 "not an integer: 1.5") (1 "not an integer: 2.5"))
              (diags-of "(f 1.5 2.5)"))
(check-equal! "order in an if"
              '((1 "not an integer: 1.5")
                (1 "not an integer: 2.5")
                (1 "not an integer: 3.5"))
              (diags-of "(if 1.5 2.5 3.5)"))
(check-equal! "order in a prim"
              '((1 "not an integer: 1.5")
                (1 "not an integer: 2.5")
                (1 "not an integer: 3.5"))
              (diags-of "(+ 1.5 2.5 3.5)"))
(check-equal! "order across forms"
              '((1 "not an integer: 1.5") (3 "not an integer: 2.5"))
              (diags-of "(define a 1.5) (define b 1) (define c 2.5)"))
(check-equal! "order in a define"
              '((1 "can't bind the keyword if")
                (1 "bad name \"1x\": it doesn't start with a letter")
                (1 "not an integer: 1.5"))
              (diags-of "(define (if 1x) 1.5)"))
(check! "every diag is an error"
        (let-values ([(prog diags) (read-text "1.5 (define if 1) (begin)")])
          (and (= (length diags) 4)
               (for-all (lambda (d) (core:error? (core:diag-severity d))) diags))))
(check-equal! "non-symbol binder dropped" '(lambda - (a b) a)
              (cadr (run "(lambda (a 1 b) a)")))
;; 1x can't be written in an R6RS file.
(define one-x (string->symbol "1x"))

(check-equal! "bad symbol binder kept" `(lambda - (a ,one-x if) ,one-x)
              (cadr (run "(lambda (a 1x if) 1x)")))
(check-equal! "bad let name kept" '(let ((x.1 1)) 2) (cadr (run "(let ([x.1 1]) 2)")))
(check-equal! "define with a keyword name is kept" '((if 1 1))
              (car (run "(define if 1)")))
(check-equal! "define with a non-symbol name gives no def" '() (car (run "(define 5 1)")))
(check-equal! "function define with a bad name is kept"
              `((,one-x (lambda ,one-x (x) x) 1))
              (car (run "(define (1x x) x)")))
(check-equal! "function define with a non-symbol name gives no def" '()
              (car (run "(define (5 x) x)")))
(check-equal! "function define, no params" '(((f (lambda f () 1) 1)) none-main ())
              (run "(define (f) 1)"))
(check-equal! "order in a let"
              '((1 "bad name \"1x\": it doesn't start with a letter")
                (1 "not an integer: 1.5")
                (1 "can't bind the keyword if")
                (1 "not an integer: 2.5")
                (1 "not an integer: 3.5"))
              (diags-of "(let ([1x 1.5] [if 2.5]) 3.5)"))
(check-equal! "order in a lambda"
              '((1 "can't bind the keyword if")
                (1 "bad name \"1x\": it doesn't start with a letter")
                (1 "not an integer: 1.5"))
              (diags-of "(lambda (if 1x) 1.5)"))
(check-equal! "order in a begin"
              '((1 "not an integer: 1.5") (1 "not an integer: 2.5"))
              (diags-of "(begin 1.5 2.5)"))
(check-equal! "bad shape: parts not read" '((1 "not a list: (a . b)"))
              (diags-of "(lambda (a . b) 1.5)"))
