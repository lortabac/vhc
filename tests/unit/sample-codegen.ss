;;; Tests for the sample compiler's code generator, (tests sample codegen).
(import (chezscheme) (tests harness)
        (prefix (ychr ground-types sample_core) core:)
        (tests sample reader) (tests sample rename) (tests sample codegen))

;;; Helpers

(define (num n) (core:make-lit (core:make-num n)))

(define (ref name) (core:make-ref name (box 1)))

(define (prim o . args) (core:make-prim o args))

(define (data-of text)
  (let ([p (open-string-input-port text)])
    (let loop ([acc '()])
      (let ([x (read p)])
        (if (eof-object? x)
            (reverse acc)
            (loop (cons x acc)))))))

;; Reads, renames and generates text, which must have no errors.
(define (code-of text)
  (let-values ([(prog diags) (read-program (data-of text))])
    (unless (null? diags)
      (error 'code-of "reader diagnostics" text diags))
    (let-values ([(out diags2) (rename-program! (new-session) prog)])
      (unless (for-all (lambda (d) (core:warning? (core:diag-severity d))) diags2)
        (error 'code-of "renamer errors" text))
      (program->datum out))))

(define (run text) (eval (code-of text) (environment '(chezscheme))))

;;; Literals and names

(check-equal! "number" 42 (expr->datum (num 42)))
(check-equal! "string" "hi" (expr->datum (core:make-lit (core:make-str "hi"))))
(check-equal! "char" #\a (expr->datum (core:make-lit (core:make-ch #\a))))
(check-equal! "true" #t (expr->datum (core:make-lit (core:make-truth #t))))
(check-equal! "false" #f (expr->datum (core:make-lit (core:make-truth #f))))
(check-equal! "symbol" ''a (expr->datum (core:make-lit (core:make-sym 'a))))
(check-equal! "ref" 'x.1 (expr->datum (ref 'x.1)))

;;; Prims

(check-equal! "+" '(+ x.1 y.2) (expr->datum (prim core:add (ref 'x.1) (ref 'y.2))))
(check-equal! "-" '(- x.1) (expr->datum (prim core:sub (ref 'x.1))))
(check-equal! "* with no args" '(*) (expr->datum (prim core:mul)))
(check-equal! "<" '(< a.1 b.2) (expr->datum (prim core:less (ref 'a.1) (ref 'b.2))))
(check-equal! "=" '(= a.1 b.2) (expr->datum (prim core:num_eq (ref 'a.1) (ref 'b.2))))
(check-equal! "+ folds" '(+ x.1 3)
              (expr->datum (prim core:add (num 1) (ref 'x.1) (num 2))))
(check-equal! "* folds to a number" 6 (expr->datum (prim core:mul (num 2) (num 3))))
(check-equal! "* folds, other args stay" '(* x.1 6)
              (expr->datum (prim core:mul (num 2) (ref 'x.1) (num 3))))
(check-equal! "folding keeps the order of the other args" '(+ x.1 y.2 3)
              (expr->datum (prim core:add (ref 'x.1) (num 1) (ref 'y.2) (num 2))))
(check-equal! "one literal: no fold" '(+ 1 x.1)
              (expr->datum (prim core:add (num 1) (ref 'x.1))))
(check-equal! "- doesn't fold" '(- 1 2) (expr->datum (prim core:sub (num 1) (num 2))))

;;; Other expressions

(check-equal! "app" '(f.1 1 x.2)
              (expr->datum (core:make-app (ref 'f.1) (list (num 1) (ref 'x.2)))))
(check-equal! "app with no args" '(f.1) (expr->datum (core:make-app (ref 'f.1) '())))
(check-equal! "lambda" '(lambda (x.1 y.2) x.1)
              (expr->datum (core:make-lam #f '(x.1 y.2) (ref 'x.1))))
(check-equal! "lambda with no params" '(lambda () 1)
              (expr->datum (core:make-lam #f '() (num 1))))
(check-equal! "if" '(if x.1 1 2)
              (expr->datum (core:make-branch (ref 'x.1) (num 1) (num 2))))
(check-equal! "let" '(let ([x.1 1] [y.2 2]) x.1)
              (expr->datum (core:make-local (list (core:make-binding 'x.1 (num 1))
                                                  (core:make-binding 'y.2 (num 2)))
                                            (ref 'x.1))))
(check-equal! "empty let" '(let () 1) (expr->datum (core:make-local '() (num 1))))
(check-equal! "begin" '(begin 1 2) (expr->datum (core:make-seq (list (num 1) (num 2)))))
(check-equal! "empty begin" '(void) (expr->datum (core:make-seq '())))
(check-equal! "hole" '(error 'mini "this part of the program has an error")
              (expr->datum core:hole))

;;; Programs

(check-equal! "defines"
              '(let () (define (f.1 x.2) x.2) (define g.3 (lambda (y.4) y.4))
                 (define z.5 1) (f.1 z.5))
              (program->datum
               (core:make-program
                (list (core:make-def 'f.1 (core:make-lam 'f '(x.2) (ref 'x.2)) 1)
                      (core:make-def 'g.3 (core:make-lam #f '(y.4) (ref 'y.4)) 2)
                      (core:make-def 'z.5 (num 1) 3))
                (core:make-full (core:make-app (ref 'f.1) (list (ref 'z.5))))
                4)))
(check-equal! "no main" '(let () (define x.1 1) (void))
              (program->datum
               (core:make-program (list (core:make-def 'x.1 (num 1) 1)) core:empty 1)))
(check-equal! "no defines" '(let () 42)
              (program->datum (core:make-program '() (core:make-full (num 42)) 1)))
(check-error! "defines out of form order"
              (lambda ()
                (program->datum
                 (core:make-program (list (core:make-def 'x.1 (num 1) 2)
                                          (core:make-def 'y.2 (num 2) 1))
                                    core:empty 2))))
(check-equal! "factorial code"
              '(let () (define (fact.1 n.2) (if (< n.2 1) 1 (* n.2 (fact.1 (- n.2 1)))))
                 (fact.1 5))
              (code-of "(define (fact n) (if (< n 1) 1 (* n (fact (- n 1))))) (fact 5)"))

(check-equal! "define with no params" '(let () (define (f.1) 1) (void))
              (code-of "(define (f) 1)"))

;;; Running the code

(check-equal! "a define calls a later one" 1 (run "(define (f) (g)) (define (g) 1) (f)"))
(check-equal! "= and unary -" '(#t -5) (list (run "(= 2 2)") (run "(- 5)")))

(check-equal! "factorial runs" 120
              (run "(define (fact n) (if (< n 1) 1 (* n (fact (- n 1))))) (fact 5)"))
(check-equal! "closures and shadowing" 13
              (run "(define (adder n) (lambda (x) (+ x n)))
                    (define x 10)
                    (let ([x 3] [add (adder x)]) (add x))"))
(check-equal! "string, char, symbol" '("hi" #\a sym)
              (list (run "\"hi\"") (run "#\\a") (run "'sym")))
(check-equal! "folding keeps the value" 6 (run "(define x 3) (+ 1 x 2)"))
(check-equal! "begin runs the last" 2 (run "(begin 1 2)"))
(check-error! "a hole raises"
              (lambda ()
                (eval (expr->datum core:hole) (environment '(chezscheme)))))
(check! "no main gives void" (eq? (void) (run "(define x 1)")))
(check-equal! "no capture of Chez names" 5 (run "(define (list x) x) (list 5)"))
