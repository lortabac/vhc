;;; Tests for the sample compiler's renamer, (tests sample rename).
(import (chezscheme) (tests harness) (vhc match) (vhc std)
        (prefix (ychr ground-types sample_core) core:)
        (tests sample reader) (tests sample rename))

;;; Helpers

(define (data-of text)
  (let ([p (open-string-input-port text)])
    (let loop ([acc '()])
      (let ([x (read p)])
        (if (eof-object? x)
            (reverse acc)
            (loop (cons x acc)))))))

;; Reads and renames text, which must read with no diagnostics.
(define (rename-text text)
  (let-values ([(prog diags) (read-program (data-of text))])
    (unless (null? diags)
      (error 'rename-text "reader diagnostics" text))
    (rename-program! (new-session) prog)))

(define (show-op o)
  (match o
    [(core:add) '+]
    [(core:sub) '-]
    [(core:mul) '*]
    [(core:less) '<]
    [(core:num_eq) '=]))

;; An expr as an s-expression, with the new names.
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

(define (severity-word d)
  (if (core:error? (core:diag-severity d)) 'error 'warning))

;; (defs main diags): defs is ((name shown) ...), main the shown main
;; or none-main, diags ((severity form message) ...).
(define (run text)
  (let-values ([(prog diags) (rename-text text)])
    (list (map (lambda (d) (list (core:def-name d) (show (core:def-value d))))
               (core:program-defs prog))
          (match (core:program-main prog)
            [(core:empty) 'none-main]
            [(core:full e) (show e)])
          (map (lambda (d)
                 (list (severity-word d) (core:diag-form d) (core:diag-message d)))
               diags))))

(define (main-of text) (cadr (run text)))

(define (diags-of text) (caddr (run text)))

;; The renamed main expr itself, for looking at boxes.
(define (main-expr text)
  (let-values ([(prog diags) (rename-text text)])
    (match (core:program-main prog)
      [(core:empty) core:hole]
      [(core:full e) e])))

;;; Names and scope

(check-equal! "define and ref" '(((x.1 1)) x.1 ()) (run "(define x 1) x"))
(check! "two refs share a box holding 2"
        (match (main-expr "(define x 1) (+ x x)")
          [(core:prim _ (cons (core:ref _ b1) (cons (core:ref _ b2) ())))
           (and (eq? b1 b2) (= (unbox b1) 2))]
          [else #f]))
(check! "two binders, two boxes"
        (match (main-expr "(define x 1) (define y 2) (+ x y)")
          [(core:prim _ (cons (core:ref _ b1) (cons (core:ref _ b2) ())))
           (not (eq? b1 b2))]
          [else #f]))
(check-equal! "shadowing" '(let ((x.1 1)) (let ((x.2 2)) x.2))
              (main-of "(let ([x 1]) (let ([x 2]) x))"))
(check-equal! "let scope ends" '(+ (let ((x.2 1)) x.2) x.1)
              (main-of "(define x 0) (+ (let ([x 1]) x) x)"))
(check-equal! "let values are outside" '(let ((x.1 1)) (let ((x.2 x.1)) x.2))
              (main-of "(let ([x 1]) (let ([x x]) x))"))
(check-equal! "param shadows define" '(lambda - (x.2) x.2)
              (main-of "(define x 0) (lambda (x) x)"))
(check-equal! "defines see later defines" '((f.1 (lambda f () (call g.2))) (g.2 1))
              (car (run "(define (f) (g)) (define g 1)")))
(check-equal! "counter order: defines, then locals"
              '(((f.1 (lambda f (a.3) a.3)) (g.2 (lambda g (b.4) b.4))) none-main ())
              (run "(define (f a) a) (define (g b) b)"))
(check-equal! "session-counter counts binders" 3
              (let-values ([(prog diags)
                            (read-program (data-of "(define (f a) (let ([b a]) b)) f"))])
                (let ([s (new-session)])
                  (rename-program! s prog)
                  (session-counter s))))
(check! "new-session gives a session" (session? (new-session)))
(check-error! "a session renames one program"
              (lambda ()
                (let-values ([(prog diags) (read-program (data-of "(define x 1)"))])
                  (let ([s (new-session)])
                    (rename-program! s prog)
                    (rename-program! s prog)))))
(check-equal! "lam keeps the source name" '(lambda f () 1)
              (cadr (caar (run "(define (f) 1)"))))
(check-equal! "forms is kept" 3
              (let-values ([(prog diags) (rename-text "(define x 1) (define y 2) 3")])
                (core:program-forms prog)))
(check-equal! "a reader hole goes through" '(hole ())
              (let-values ([(prog diags) (read-program (data-of "(+ 1 (begin))"))])
                (let-values ([(out diags2) (rename-program! (new-session) prog)])
                  (list (match (core:program-main out)
                          [(core:full (core:prim _ (cons _ (cons (core:hole) ())))) 'hole]
                          [else 'other])
                        diags2))))
(check-equal! "literals are kept" '(begin 1 "s" #\c #t 'q)
              (main-of "(begin 1 \"s\" #\\c #t 'q)"))
(check-equal! "if and begin" '(if x.1 (begin x.1) x.1)
              (main-of "(define x 1) (if x (begin x) x)"))

;;; Diagnostics

(check-equal! "unbound name" '(hole ((error 2 "unbound name y")))
              (cdr (run "(define x 1) y")))
(check-equal! "prim arity"
              '((error 1 "- takes at least one argument, got 0")
                (error 1 "< takes 2 arguments, got 1")
                (error 1 "= takes 2 arguments, got 3"))
              (diags-of "(begin (-) (< 1) (= 1 2 3))"))
(check-equal! "+ and * take any count" '() (diags-of "(begin (+) (*) (+ 1 2 3))"))
(check-equal! "duplicate parameter"
              '((error 1 "duplicate parameter: x") (warning 1 "x is never used"))
              (diags-of "(lambda (x x) x)"))
(check-equal! "duplicate let name"
              '((error 1 "duplicate let name: a") (warning 1 "a is never used"))
              (diags-of "(let ([a 1] [a 2]) a)"))
(check-equal! "duplicate define"
              '(((x.1 1) (x.2 2)) x.2 ((error 2 "x is already defined in form 1")))
              (run "(define x 1) (define x 2) x"))
(check-equal! "calling a number" '((error 1 "can't call a literal: it is a number"))
              (diags-of "(1 2)"))
(check-equal! "calling a string" '((error 1 "can't call a literal: it is a string"))
              (diags-of "(\"s\")"))
(check-equal! "calling a non-function" '((error 2 "can't call x: it is a number"))
              (diags-of "(define x 1) (x)"))
(check-equal! "function arity" '((error 2 "f takes 2 arguments, got 1"))
              (diags-of "(define (f a b) (+ a b)) (f 1)"))
(check-equal! "let alias arity" '((error 2 "g takes one argument, got 2"))
              (diags-of "(define (f a) a) (let ([g f]) (g 1 2))"))
(check-equal! "lambda arity" '((error 1 "lambda takes one argument, got 0"))
              (diags-of "((lambda (a) a))"))
(check-equal! "calling an op's result" '((error 1 "can't call a number"))
              (diags-of "((+ 1 2))"))
(check-equal! "calling a comparison" '((error 1 "can't call a boolean"))
              (diags-of "((< 1 2))"))
(check-equal! "a param takes any count" '() (diags-of "(lambda (f) (f 1 2 3))"))
(check-equal! "unused param" '((warning 1 "b is never used"))
              (diags-of "(lambda (a b) a)"))
(check-equal! "unused define: no warning" '() (diags-of "(define x 1) (define y 2) y"))
(check-equal! "sorted by form, errors first"
              '((error 1 "unbound name z")
                (warning 1 "b is never used")
                (error 2 "x is already defined in form 1")
                (error 3 "unbound name q"))
              (diags-of "(define (x b) z) (define x 2) q"))
(check-equal! "warnings sorted by name"
              '((warning 1 "a is never used") (warning 1 "b is never used")
                (warning 1 "c is never used"))
              (diags-of "(lambda (a b c) 1)"))
(check-equal! "walk order inside an app"
              '((warning 1 "b is never used")
                (error 2 "unbound name g") (error 2 "unbound name h"))
              (diags-of "(define (f a b) a) (f (g) (h))"))
(check-equal! "every diag form is set" '(2 2)
              (map cadr (diags-of "(define x 1) (begin (x) y)")))
(check-equal! "warnings by new name as a string" '("a is never used" "b is never used")
              (map caddr (diags-of "(lambda (b a) 1)")))
(check-equal! "alias of a name defined twice: no arity error"
              '((error 3 "f is already defined in form 1") (warning 3 "b is never used"))
              (diags-of "(define (f a) a) (define g f) (define (f a b) a) (g 1 2)"))
(check-error! "a session with diagnostics is used"
              (lambda ()
                (let ([s (new-session)])
                  (let-values ([(prog diags) (read-program (data-of "y"))])
                    (rename-program! s prog)
                    (rename-program! s prog)))))

;;; More cases

(check! "renamer boxes are not the reader's"
        (let-values ([(prog diags) (read-program (data-of "(define x 1) x"))])
          (let ([before (match (core:program-main prog)
                          [(core:full (core:ref _ u)) (some u)]
                          [else none])])
            (let-values ([(out diags2) (rename-program! (new-session) prog)])
              (match (core:program-main out)
                [(core:full (core:ref _ u)) (and before (not (eq? u before)))]
                [else #f])))))
(check-equal! "a use in a closure counts" '((warning 1 "y is never used"))
              (diags-of "(lambda (x) (lambda (y) x))"))
(check-equal! "a use in a let value counts" '((warning 1 "y is never used"))
              (diags-of "(lambda (x) (let ([y x]) 1))"))
(check-equal! "calling a let-bound literal" '((error 1 "can't call x: it is a number"))
              (diags-of "(let ([x 1]) (x))"))
(check-equal! "calling a char, a boolean, a symbol"
              '((error 1 "can't call a literal: it is a char")
                (error 1 "can't call a literal: it is a boolean")
                (error 1 "can't call a literal: it is a symbol"))
              (diags-of "(begin (#\\a) (#t) ('s))"))
(check-equal! "a literal call's args are renamed"
              '((call 1 hole) ((error 1 "can't call a literal: it is a number")
                               (error 1 "unbound name y")))
              (cdr (run "(1 y)")))
(check-equal! "(- 1) is fine" '() (diags-of "(- 1)"))
(check-equal! "duplicate define and a body error in one form"
              '((error 2 "x is already defined in form 1") (error 2 "unbound name y"))
              (diags-of "(define x 1) (define x y)"))
(check-equal! "counter order with a let in a let value"
              '(let ((a.2 (let ((b.1 1)) b.1))) a.2)
              (main-of "(let ([a (let ([b 1]) b)]) a)"))
(check-equal! "a duplicate check comes before the values"
              '((error 1 "duplicate let name: a") (error 1 "unbound name y")
                (warning 1 "a is never used"))
              (diags-of "(let ([a (y)] [a 2]) a)"))
