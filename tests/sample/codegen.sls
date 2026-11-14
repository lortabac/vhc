;;; The code generator of the sample compiler. Turns a renamed program
;;; into one Scheme datum, a (let () (define ...) ... main) form.
(library (tests sample codegen)
  (export
    ;; Code
    expr->datum program->datum)
  (import (chezscheme)
          (vhc match)
          (prefix (ychr ground-types sample_core) core:)
          (tests sample util))

  #| Note [Generated names]

  Codegen wants the renamer's output: every binder is x.N. A name with
  a dot can't come from mini, so a mini name never shadows a Chez name
  that the code uses (+, error, void, let, ...). On the reader's output
  a name like list would mean Chez's list.

  The code is meant to run in (environment '(chezscheme)), not (rnrs),
  because of void. A program with no main gives (void). A hole gives an
  error call and an empty seq gives (void), but only for callers of
  expr->datum: the driver never compiles a program with errors.
  |#

  ;;; Operators

  ;; The Chez name of each op, in the order of op in the schema. A match
  ;; would do too: the vector is here so the sample has a quoted vector.
  (define op-names '#(+ - * < =))

  (define (op-index o)
    (match o
      [(core:add) 0]
      [(core:sub) 1]
      [(core:mul) 2]
      [(core:less) 3]
      [(core:num_eq) 4]))

  (define (op-datum o) `,(vector-ref op-names (op-index o)))

  ;;; Small pieces

  (define (gen-lit l)
    (match l
      [(core:num n) `,n]
      [(core:str s) `,s]
      [(core:ch c) `,c]
      [(core:truth b) `,b]
      [(core:sym s) `(quote ,s)]))

  ;; A call of head with the list args.
  (define (gen-call head args) `(,head . ,args))

  (define (gen-list es) `(,@(map expr->datum es)))

  ;;; Constant folding
  ;; The number literals in the args of + and * are added up (or
  ;; multiplied) into one, which goes last: (+ 1 x 2) is (+ x 3).

  (define (num-lit? e)
    (match e
      [(core:lit (core:num _)) #t]
      [else #f]))

  ;; The numbers of the number literals in es, and the other exprs.
  (define (split-nums es)
    (match es
      [() (values '() '())]
      [(cons (core:lit (core:num n)) rest)
       (let-values ([(nums others) (split-nums rest)])
         (values (cons n nums) others))]
      [(cons e rest)
       (let-values ([(nums others) (split-nums rest)])
         (values nums (cons e others)))]))

  ;; The folded number and the args left.
  (define (fold-args o args)
    (let-values ([(nums others) (split-nums args)])
      (match o
        [(core:add) (values (fold-left + 0 nums) others)]
        [(core:mul) (values (fold-left * 1 nums) others)]
        [else (error 'fold-args "only + and * are folded" o)])))

  (define (gen-folded o args)
    (let-values ([(k others) (fold-args o args)])
      (if (null? others)
          `,k
          (gen-call (op-datum o) `(,@(map expr->datum others) ,k)))))

  ;; Folds when there are two number literals or more.
  (define (gen-prim o args)
    (if (and (or (core:add? o) (core:mul? o)) (>= (count-if num-lit? args) 2))
        (gen-folded o args)
        (gen-call (op-datum o) (gen-list args))))

  ;;; Expressions

  ;; The code of expr e, which is renamed.
  (define (expr->datum e)
    (match e
      [(core:lit l) (gen-lit l)]
      [(core:ref name _) `,name]
      [(core:prim o args) (gen-prim o args)]
      [(core:app fn args) (gen-call (expr->datum fn) (gen-list args))]
      [(core:lam _ params body) `(lambda (,@params) ,(expr->datum body))]
      [(core:branch test yes no)
       `(if ,(expr->datum test) ,(expr->datum yes) ,(expr->datum no))]
      ;; Two lists for map, so the sample has a map over two lists.
      [(core:local bs body)
       (let ([bindings (map (lambda (name code) `[,name ,code])
                            (map core:binding-name bs)
                            (map (lambda (b) (expr->datum (core:binding-value b))) bs))])
         `(let (,@bindings) ,(expr->datum body)))]
      [(core:seq ()) `(void)]
      [(core:seq es) `(begin ,@(map expr->datum es))]
      [(core:hole) `(error 'mini "this part of the program has an error")]))

  ;;; The program

  ;; (define (f.1 x.2) ...) for a named lambda, else (define x.1 ...).
  (define (gen-def d)
    (let ([name (core:def-name d)] [value (core:def-value d)])
      (match value
        [(core:lam fn-name params body)
         (if fn-name
             `(define (,name ,@params) ,(expr->datum body))
             `(define ,name ,(expr->datum value)))]
        [else `(define ,name ,(expr->datum value))])))

  (define (gen-main main)
    (match main
      [(core:empty) `(void)]
      [(core:full e) (expr->datum e)]))

  ;; The code of prog, the renamer's output: a (let () ...) form whose
  ;; value is the program's value. See Note [Generated names].
  (define (program->datum prog)
    (let* ([defs (core:program-defs prog)]
           [forms (map core:def-form defs)])
      ;; The defines run in form order, as in a Scheme body.
      (assert (for-all = forms (sort < forms)))
      `(let () ,@(map gen-def defs) ,(gen-main (core:program-main prog))))))
