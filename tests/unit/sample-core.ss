;;; Tests for the sample compiler's AST, (ychr ground-types sample_core),
;;; and for (tests sample util).
(import (chezscheme) (tests harness) (vhc match) (vhc std)
        (prefix (ychr ground-types sample_core) core:) (tests sample util))

;;; Generated files

(check! "sample_core.sls exists"
        (file-exists? "build/gen/ychr/ground-types/sample_core.sls"))
(check! "sample_core.schema.scm exists"
        (file-exists? "build/gen/ychr/ground-types/sample_core.schema.scm"))

;;; Literals

;; Terms are records, so they aren't equal?. Compare what match gives.
(define (lit-parts l)
  (match l
    [(core:num n) (list 'num n)]
    [(core:str s) (list 'str s)]
    [(core:ch c) (list 'ch c)]
    [(core:truth b) (list 'truth b)]
    [(core:sym s) (list 'sym s)]))

(check-equal! "lits"
              '((num 1) (str "a") (ch #\a) (truth #f) (sym x))
              (map lit-parts (list (core:make-num 1) (core:make-str "a")
                                   (core:make-ch #\a) (core:make-truth #f)
                                   (core:make-sym 'x))))
(check-equal! "num value" 42
              (match (core:make-num 42)
                [(core:num n) n]
                [else 0]))
(check! "lit-type?" (core:lit-type? (core:make-str "s")))

;;; Operators

(define (op->symbol o)
  (match o
    [(core:add) '+]
    [(core:sub) '-]
    [(core:mul) '*]
    [(core:less) '<]
    [(core:num_eq) '=]))

(check-equal! "ops" '(+ - * < =)
              (map op->symbol (list core:add core:sub core:mul core:less core:num_eq)))
(check! "num_eq?" (core:num_eq? core:num_eq))
(check! "add is not num_eq" (not (core:num_eq? core:add)))
(check! "op-type?" (core:op-type? core:less))

;;; Expressions

(define one (core:make-lit (core:make-num 1)))

(define x-ref (core:make-ref 'x (box 0)))

(define (expr-parts e)
  (match e
    [(core:lit l) (list 'lit (lit-parts l))]
    [(core:ref name uses) (list 'ref name (unbox uses))]
    [(core:prim o args) (list 'prim (op->symbol o) (length args))]
    [(core:app _ args) (list 'app (length args))]
    [(core:lam name params _) (list 'lam (if name name 'anon) params)]
    [(core:branch _ _ _) (list 'branch)]
    [(core:local bs _) (list 'local (map core:binding-name bs))]
    [(core:seq es) (list 'seq (length es))]
    [(core:hole) (list 'hole)]))

(check-equal! "exprs"
              '((lit (num 1))
                (ref x 0)
                (prim + 2)
                (app 1)
                (lam f (a b))
                (lam anon ())
                (branch)
                (local (y))
                (seq 2)
                (hole))
              (map expr-parts
                   (list one
                         x-ref
                         (core:make-prim core:add (list one one))
                         (core:make-app x-ref (list one))
                         (core:make-lam (some 'f) '(a b) one)
                         (core:make-lam none '() one)
                         (core:make-branch one one one)
                         (core:make-local (list (core:make-binding 'y one)) x-ref)
                         (core:make-seq (list one x-ref))
                         core:hole)))

(check-equal! "nested pattern" 7
              (match (core:make-app (core:make-lit (core:make-num 7)) '())
                [(core:app (core:lit (core:num n)) _) n]
                [else 0]))
(check-equal! "nested pattern fails" 'other
              (match (core:make-app x-ref '())
                [(core:app (core:lit _) _) 'lit]
                [else 'other]))

(check-equal! "box shared by refs" 2
              (let* ([uses (box 0)]
                     [refs (list (core:make-ref 'z uses) (core:make-ref 'z uses))])
                (for-each (lambda (r)
                            (match r
                              [(core:ref _ b) (set-box! b (+ (unbox b) 1))]
                              [else (void)]))
                          refs)
                (unbox uses)))

(check! "hole?" (core:hole? core:hole))
(check! "app is not hole" (not (core:hole? (core:make-app one '()))))
(check! "expr-type? on hole" (core:expr-type? core:hole))
(check! "expr-type? on app" (core:expr-type? (core:make-app one '())))
(check! "expr-type? on an op" (not (core:expr-type? core:add)))
(check! "lit? is the constructor" (core:lit? one))
(check! "lit? not on a num" (not (core:lit? (core:make-num 1))))
(check! "lit-type? not on a lit expr" (not (core:lit-type? one)))
(define (lam-name e)
  (match e
    [(core:lam name _ _) name]
    [else none]))

(check-equal! "lam name" 'f (lam-name (core:make-lam (some 'f) '() one)))
(check-equal! "lam name none" #f (lam-name (core:make-lam none '() one)))

;;; binding, def, program, diag

(define y-binding (core:make-binding 'y one))

(check-equal! "binding-name" 'y (core:binding-name y-binding))
(check-equal! "binding-with-value" '(y (ref x 0))
              (let ([b2 (core:binding-with-value y-binding x-ref)])
                (list (core:binding-name b2) (expr-parts (core:binding-value b2)))))
(check-equal! "binding-with-value keeps the old one" '(lit (num 1))
              (expr-parts (core:binding-value y-binding)))

(define main-def (core:make-def 'main one 3))

(check-equal! "def fields" '(main 3)
              (list (core:def-name main-def) (core:def-form main-def)))

(define program1 (core:make-program (list main-def) (core:make-full x-ref) 3))

(check-equal! "program-forms" 3 (core:program-forms program1))
(check-equal! "program-defs" '(main) (map core:def-name (core:program-defs program1)))
(check-equal! "program-main" '(ref x 0)
              (match (core:program-main program1)
                [(core:empty) '()]
                [(core:full e) (expr-parts e)]))

(define warn (core:make-diag core:warning 2 "unused x"))

(check-equal! "diag fields" '(2 "unused x")
              (list (core:diag-form warn) (core:diag-message warn)))
(check! "diag-with-severity"
        (let ([as-error (core:diag-with-severity warn core:error)])
          (core:error? (core:diag-severity as-error))))
(check! "diag-with-severity keeps the old one" (core:warning? (core:diag-severity warn)))

;;; slot

(check-equal! "slot of number" '(5 none)
              (map (lambda (s)
                     (match s
                       [(core:empty) 'none]
                       [(core:full n) n]))
                   (list (core:make-full 5) core:empty)))
(check! "slot-type?" (and (core:slot-type? core:empty)
                          (core:slot-type? (core:make-full one))))
(check! "empty?" (core:empty? (core:program-main (core:make-program '() core:empty 0))))

;;; ty and severity

(define (ty->string t)
  (match t
    [(core:ty_num) "num"]
    [(core:ty_str) "str"]
    [(core:ty_char) "char"]
    [(core:ty_bool) "bool"]
    [(core:ty_sym) "sym"]
    [(core:ty_fun n) (format "fun/~a" n)]
    [(core:ty_unknown) "?"]))

(check-equal! "tys" '("num" "str" "char" "bool" "sym" "fun/2" "?")
              (map ty->string (list core:ty_num core:ty_str core:ty_char core:ty_bool
                                    core:ty_sym (core:make-ty_fun 2) core:ty_unknown)))
(check-equal! "ty_fun arity" 3
              (match (core:make-ty_fun 3)
                [(core:ty_fun n) n]
                [else 0]))

(define (severity->string s)
  (match s
    [(core:error) "error"]
    [(core:warning) "warning"]))

(check-equal! "severities" '("error" "warning")
              (map severity->string (list core:error core:warning)))
(check! "severity-type?" (core:severity-type? core:warning))

;;; Util

(check-equal! "slot-or number" '(1 9)
              (list (slot-or (core:make-full 1) 9) (slot-or core:empty 9)))
(check-equal! "slot-or expr" '((ref x 0) (hole))
              (list (expr-parts (slot-or (core:make-full x-ref) core:hole))
                    (expr-parts (slot-or core:empty core:hole))))

(check-equal! "count-if numbers" 2 (count-if even? '(1 2 3 4)))
(check-equal! "count-if diags" 1
              (count-if (lambda (g) (core:error? (core:diag-severity g)))
                        (list warn (core:make-diag core:error 1 "bad"))))
(check-equal! "count-if empty" 0 (count-if even? '()))

(check-equal! "intersperse strings" "a, b, c"
              (apply string-append (intersperse ", " '("a" "b" "c"))))
(check-equal! "intersperse symbols" '(x - y) (intersperse '- '(x y)))
(check-equal! "intersperse one" '(x) (intersperse '- '(x)))
(check-equal! "intersperse none" '() (intersperse '- '()))

(check-equal! "numbered symbols" '((1 . a) (2 . b)) (numbered 1 '(a b)))
(check-equal! "numbered strings" '((0 . "p") (1 . "q")) (numbered 0 '("p" "q")))
(check-equal! "numbered none" '() (numbered 1 '()))

(check-equal! "map-in-order" '(2 3 4) (map-in-order (lambda (n) (+ n 1)) '(1 2 3)))
(check-equal! "map-in-order calls f in order" '(c b a)
              (let ([seen '()])
                (map-in-order (lambda (x) (set! seen (cons x seen)) x) '(a b c))
                seen))
(check-equal! "map-in-order none" '() (map-in-order symbol->string '()))
