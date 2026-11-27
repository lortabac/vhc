;;; Tests for (checker ast) and (checker keywords): forms and names by
;;; binding, refs, binders, bodies, the forms, exports and diags.
(import (chezscheme) (tests harness) (vhc std)
        (only (ychr runtime) term? term-functor term-arity term-arg)
        (checker read)
        (checker header)
        (checker scope)
        (checker keywords)
        (checker ast)
        (only (tests front-end) ast-of)
        (prefix (ychr ground-types sx) sx:)
        (prefix (ychr ground-types check_diag) diag:))

;;; Helpers

;; A library named (t). The body starts at line 2, col 1.
(define (lib-text exports imports body)
  (string-append "(library (t) (export " exports ") (import " imports ")\n" body ")"))


;; The name of a generated constructor or code, without its module:
;; sx__e_var is e_var.
(define (strip sym)
  (let* ([s (symbol->string sym)]
         [n (string-length s)])
    (let loop ([i 0])
      (cond
        [(>= (+ i 1) n) sym]
        [(and (char=? (string-ref s i) #\_) (char=? (string-ref s (+ i 1)) #\_))
         (string->symbol (substring s (+ i 2) n))]
        [else (loop (+ i 1))]))))

;; A term as a list: (C field ...), loc as (loc LINE COL). An at is
;; (at LINE COL NODE) when at? is #t, else just its node.
(define (render t at?)
  (cond
    [(sx:at? t)
     (let ([l (sx:at-loc t)]
           [node (render (sx:at-node t) at?)])
       (if at? (list 'at (sx:loc-line l) (sx:loc-col l) node) node))]
    [(sx:loc? t) (list 'loc (sx:loc-line t) (sx:loc-col t))]
    [(pair? t) (map (lambda (x) (render x at?)) t)]
    [(term? t)
     (cons (strip (term-functor t))
           (let loop ([i 0])
             (if (= i (term-arity t))
                 '()
                 (cons (render (term-arg t i) at?) (loop (+ i 1))))))]
    [(symbol? t) (strip t)]
    [else t]))

(define (show t) (render t #t))

;; t with no ats. Locs (the binders of refs) stay.
(define (bare t) (render t #f))

;; "LINE:COL: code: message".
(define (diag->string d)
  (let ([l (diag:diag-loc d)])
    (format "~a:~a: ~a: ~a" (sx:loc-line l) (sx:loc-col l)
            (strip (diag:diag-code d)) (diag:diag-message d))))

;; The diags of a library with these imports and body, as strings.
(define (diags-of imports body)
  (let-values ([(lib diags) (ast-of (lib-text "" imports body))])
    (map diag->string diags)))

(define (rnrs-diags body) (diags-of "(rnrs)" body))

;; The top-level forms of a library with no diags.
(define (tops-of imports body)
  (let-values ([(lib diags) (ast-of (lib-text "" imports body))])
    (unless (and lib (null? diags))
      (error 'tops-of "diags" (map diag->string diags)))
    (sx:library-body lib)))

;; The same, shown, and bare.
(define (body-of imports body) (map show (tops-of imports body)))
(define (bare-body imports body) (map bare (tops-of imports body)))

;; Is the top-level form a define of f?
(define (f-define? a)
  (let ([top (sx:at-node a)])
    (and (sx:top_define? top)
         (eq? 'f (sx:at-node (sx:bind-name (sx:top_define-bind top)))))))

;; The last expression of f's body. The library body (the text) must
;; have a (define (f ...) ...).
(define (f-last imports body)
  (let* ([top (sx:at-node (find f-define? (tops-of imports body)))]
         [e (sx:at-node (sx:bind-value (sx:top_define-bind top)))])
    (car (reverse (sx:body-exprs (sx:e_lambda-body e))))))

;; The same, shown, and bare.
(define (f-expr imports body) (show (f-last imports body)))
(define (f-bare imports body) (bare (f-last imports body)))

;; The else field of a shown e_case or e_guard: its fourth item.
(define (else-of shown) (list-ref (list-ref shown 3) 3))

;; The note of the first diag of text, as (line col message).
(define (first-note text)
  (let-values ([(lib diags) (ast-of text)])
    (let ([n (car (diag:diag-details (car diags)))])
      (list (sx:loc-line (diag:note-loc n)) (sx:loc-col (diag:note-loc n))
            (diag:note-message n)))))

(define rest-message
  (string-append "rest_not_bound: a case-lambda (or a lambda with a rest parameter)"
                 " must be the value of a define, let, let* or letrec binding"))

;;; The keyword list

(let* ([env (environment '(chezscheme))]
       [keyword? (lambda (x) (guard (e [#t #t]) (eval x env) #f))]
       [found (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
                         (filter keyword? (library-exports '(chezscheme))))])
  (check-equal! "chez-keywords is what Chez says" found chez-keywords))

;; The syntax exports of lib, sorted.
(define (syntax-exports lib)
  (let ([env (environment lib)])
    (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
               (filter (lambda (x) (guard (e [#t #t]) (eval x env) #f))
                       (library-exports lib)))))

(check-equal! "runtime-keywords is what Chez says"
              (syntax-exports '(ychr runtime)) runtime-keywords)

(let ([files (filter (lambda (f) (string=? (path-extension f) "sls"))
                     (directory-list "build/gen/ychr/generated"))])
  (check! "there are generated libraries" (pair? files))
  (for-each (lambda (f)
              (let ([lib (list 'ychr 'generated (string->symbol (path-root f)))])
                (check-equal! (format "~s exports no syntax" lib) '()
                              (syntax-exports lib))))
            files))

;;; A whole library

(let-values ([(lib diags) (ast-of (lib-text "f" "(rnrs)" "(define (f x) x)"))])
  (check-equal! "library: no diags" '() diags)
  (check! "library: some" (sx:library? lib))
  (check-equal! "library file" "t.sls" (sx:library-file lib))
  (check-equal! "library name" '(t) (sx:at-node (sx:library-name lib)))
  (check-equal! "library exports" '(f) (map sx:at-node (sx:library-exports lib)))
  (check-equal! "library imports" 1 (length (sx:library-imports lib))))

(check-equal! "a define, its lambda and a ref to its param"
              '((at 2 1
                    (top_define
                     (bind (at 2 10 f)
                           (at 2 1
                               (e_lambda
                                (formals ((at 2 12 x)) no_rest)
                                (body ()
                                      ((at 2 15 (e_var x (ref_local (loc 2 12))))))))))))
              (body-of "(rnrs)" "(define (f x) x)"))

(let-values ([(lib diags) (ast-of (lib-text "" "(rnrs)" "(define (f x) (if x 1))"))])
  (check! "an error: no library" (not lib))
  (check-equal! "an error: its diag" '("2:15: bad_form: if needs an else arm")
                (map diag->string diags)))

;;; Refs

(check-equal! "own top-level, primitive, std and r6rs refs"
              '(at 2 13
                   (e_call (at 2 14 (e_var g (ref_global (o_library (t)) g)))
                           ((at 2 16 (e_var car (ref_global o_primitive car)))
                            (at 2 20 (e_var pair (ref_global o_std pair)))
                            (at 2 25 (e_var = (ref_global o_primitive =))))))
              (f-expr "(chezscheme) (vhc std)"
                      "(define (f) (g car pair =))\n(define (g) 1)"))

(check-equal! "(rnrs) = is r6rs:="
              '((top_define (bind g (e_var = (ref_global o_primitive r6rs:=)))))
              (bare-body "(rnrs)" "(define g =)"))

(check-equal! "a ref through a prefix keeps the original name"
              '(at 2 17 (e_call (at 2 18 (e_var r:car (ref_global o_primitive car)))
                                ((at 2 24 (e_var x (ref_local (loc 2 14)))))))
              (f-expr "(prefix (chezscheme) r:)" "(r:define (f x) (r:car x))"))

(check-equal! "a local shadows a top-level name"
              '(at 2 15 (e_var g (ref_local (loc 2 12))))
              (f-expr "(rnrs)" "(define (f g) g)\n(define (g) 1)"))

(check-equal! "internal defines are in scope in the whole body"
              '(at 2 45 (e_call (at 2 46 (e_var a (ref_local (loc 2 22)))) ()))
              (f-expr "(rnrs)" "(define (f) (define (a) (b)) (define (b) 1) (a))"))

;;; Forms by binding

(check-equal! "r:if under a prefix is if"
              '(at 2 17 (e_if (at 2 23 (e_var x (ref_local (loc 2 14))))
                              (at 2 25 (e_quote (at 2 25 (q_number 1))))
                              (at 2 27 (e_quote (at 2 27 (q_number 2))))))
              (f-expr "(prefix (rnrs) r:)" "(r:define (f x) (r:if x 1 2))"))

(check-equal! "under a prefix, if is a fine name"
              '(at 2 18 (e_var if (ref_local (loc 2 14))))
              (f-expr "(prefix (rnrs) r:)" "(r:define (f if) if)"))

(check-equal! "a renamed if is the form, and if is unbound"
              '("2:15: bad_form: if needs an else arm"
                "3:16: unbound_name: if is not bound")
              (diags-of "(rename (rnrs) (if iff))"
                        "(define (f x) (iff x 1))\n(define (g x) (if x 1 2))"))

(check-equal! "(define (f when) (when 1 2)): one diag"
              '("2:12: syntax_name_bound: when can't be bound: it is syntax")
              (rnrs-diags "(define (f when) (when 1 2))"))

(check-equal! "(define (f when) (when)): one diag, the body is a call"
              '("2:12: syntax_name_bound: when can't be bound: it is syntax")
              (rnrs-diags "(define (f when) (when))"))

(check-equal! "r6rs:case is case"
              '(e_case (e_var x (ref_local (loc 2 12)))
                       ((case_clause ((q_number 1) (q_symbol a))
                                     (body () ((e_quote (q_symbol a))))))
                       (body () ((e_quote (q_number 2)))))
              (f-bare "(rnrs)" "(define (f x) (case x [(1 a) 'a] [else 2]))"))

(check-equal! "the else of case is at the else clause"
              '(at 2 34 (body () ((at 2 40 (e_quote (at 2 40 (q_number 2)))))))
              (else-of (f-expr "(rnrs)" "(define (f x) (case x [(1 a) 'a] [else 2]))")))

(check-equal! "r6rs:case from (chezscheme) is case"
              '()
              (diags-of "(chezscheme)" "(define (f x) (r6rs:case x [(1) 1] [else 2]))"))

(check-equal! "else and => by binding"
              '()
              (diags-of "(prefix (rnrs) r:)"
                        "(r:define (f x) (r:cond [x r:=> r:car] [r:else 1]))"))

(check-equal! "unknown Chez forms"
              '("2:15: unknown_form: do is not in the checked subset"
                "3:13: unknown_form: delay is not in the checked subset"
                "4:1: unknown_form: define-syntax is not in the checked subset"
                "5:13: unknown_form: letrec* is not in the checked subset"
                "6:13: unknown_form: fluid-let is not in the checked subset")
              (diags-of "(chezscheme)"
                        (string-append "(define (f x) (do ((i 0)) (#t 1)))\n"
                                       "(define (g) (delay 1))\n"
                                       "(define-syntax m 1)\n"
                                       "(define (h) (letrec* ([a 1]) a))\n"
                                       "(define (k) (fluid-let ([a 1]) a))")))

(check-equal! "syntax as a value, misplaced aux keywords"
              '("2:16: bad_form: misplaced else"
                "3:21: bad_form: if is syntax, not a value"
                "4:13: bad_form: misplaced unquote"
                "5:13: bad_form: => is syntax, not a value"
                "6:13: unknown_form: do is not in the checked subset")
              (diags-of "(chezscheme)"
                        (string-append "(define (f x) (else 1))\n"
                                       "(define (g xs) (map if xs))\n"
                                       "(define (h) ,x)\n"
                                       "(define (k) =>)\n"
                                       "(define (m) do)")))

;;; Unbound names

(check-equal! "one diag per unbound name"
              '("2:2: unbound_name: f is not bound"
                "2:4: unbound_name: y is not bound"
                "3:2: unbound_name: g is not bound")
              (rnrs-diags "(f y)\n(g y)\n(f)"))

;;; Binders

(check-equal! "names that can't be bound"
              (list (string-append "2:12: syntax_name_bound: not can't be bound:"
                                   " the checker has a rule for it")
                    "3:20: syntax_name_bound: else can't be bound: it is syntax"
                    "4:25: syntax_name_bound: => can't be bound: it is syntax"
                    "5:12: syntax_name_bound: fields can't be bound: it is syntax"
                    "5:28: syntax_name_bound: _ can't be bound: it is syntax"
                    (string-append "6:21: syntax_name_bound: values can't be bound:"
                                   " the checker has a rule for it"))
              (rnrs-diags (string-append "(define (f not) 1)\n"
                                         "(define (g) (let ([else 1]) 1))\n"
                                         "(define (h) (let loop ([=> 1]) 1))\n"
                                         "(define (k fields) (guard (_ [#t 1]) 2))\n"
                                         "(define (m) (let* ([values 1]) 1))")))

(check-equal! "other Chez keywords are fine names"
              '()
              (diags-of "(chezscheme)" "(define (f module datum prefix) (module datum))"))

(check-equal! "constructors and match can't be bound"
              '("3:9: syntax_name_bound: s:node can't be bound: it is a constructor"
                "2:12: syntax_name_bound: s:circle can't be bound: it is a constructor"
                "2:21: syntax_name_bound: s:dot can't be bound: it is a constructor"
                "4:12: syntax_name_bound: match can't be bound: it is syntax")
              (diags-of "(rnrs) (vhc match) (prefix (ychr ground-types shapes) s:)"
                        (string-append "(define (f s:circle s:dot) 1)\n"
                                       "(define s:node 1)\n"
                                       "(define (g match) 1)")))

(check-equal! "duplicates in a group"
              '("2:24: duplicate_definition: x is bound twice"
                "3:26: duplicate_definition: a is bound twice"
                "4:40: duplicate_definition: a is bound twice"
                "5:34: duplicate_definition: u is bound twice"
                "6:29: duplicate_definition: g is bound twice")
              (rnrs-diags (string-append
                           "(define (f) (lambda (x x) x))\n"
                           "(define (g) (let ([a 1] [a 2]) a))\n"
                           "(define (h) (let-values ([(a b) 1] [(c a) 2]) a))\n"
                           "(define (k) (define u 1) (define u 2) u)\n"
                           "(define (m) (letrec ([g 1] [g 2]) g))")))

(check-equal! "a duplicate has a note at the first"
              '(2 22 "first bound here")
              (first-note (lib-text "" "(rnrs)" "(define (f) (lambda (x x) x))")))

(check-equal! "let* may repeat a name"
              '()
              (rnrs-diags "(define (f) (let* ([a 1] [a a]) a))"))

;;; Scopes of the binding forms

(check-equal! "let: the inits don't see the names"
              '("2:28: unbound_name: a is not bound")
              (rnrs-diags "(define (f) (let ([a 1] [b a]) b))"))

(check-equal! "named let: the inits don't see the name"
              '("2:27: unbound_name: loop is not bound")
              (rnrs-diags "(define (f) (let loop ([x loop]) x))"))

(check-equal! "named let: the variables shadow the name"
              '(e_named_let loop
                            ((bind loop (e_quote (q_number 1))))
                            (body () ((e_var loop (ref_local (loc 2 25))))))
              (f-bare "(rnrs)" "(define (f) (let loop ([loop 1]) loop))"))

(check-equal! "let*, letrec, let*-values see what they should"
              '("5:39: unbound_name: a is not bound")
              (rnrs-diags
               (string-append "(define (f) (let* ([a 1] [b a]) b))\n"
                              "(define (g) (letrec ([h (lambda () (h))]) h))\n"
                              "(define (k) (let*-values ([(a) 1] [(b) a]) b))\n"
                              "(define (m) (let-values ([(a) 1] [(b) a]) b))")))

(check-equal! "guard: the variable is in the clauses, not the body"
              '("2:31: unbound_name: e is not bound")
              (rnrs-diags "(define (f) (guard (e [#t e]) e))"))

(check-equal! "guard: else, and defines in the body"
              '(e_guard e
                        ((c_test (e_var e (ref_local (loc 2 21)))
                                 (body () ((e_quote (q_number 1))))))
                        (else_clause (body () ((e_quote (q_number 2)))))
                        (body ((bind z (e_quote (q_number 3))))
                              ((e_var z (ref_local (loc 2 47))))))
              (f-bare "(rnrs)" "(define (f) (guard (e [e 1] [else 2]) (define z 3) z))"))

(check-equal! "guard with no else"
              '(at 2 13 no_else)
              (else-of (f-expr "(rnrs)" "(define (f) (guard (e [e 1]) 2))")))

;;; Where case-lambda goes

(check-equal! "case-lambda and rest lambdas as bound values"
              '()
              (rnrs-diags
               (string-append "(define f (case-lambda [(x) x] [(x . r) r]))\n"
                              "(define (g . xs) xs)\n"
                              "(define (h) (let ([k (lambda (x . r) x)]) k))\n"
                              "(define (m) (let* ([k (lambda r r)]) k))\n"
                              "(define (n) (letrec ([k (lambda r r)]) k))")))

(check-equal! "case-lambda and rest lambdas anywhere else"
              (list (string-append "2:21: " rest-message)
                    (string-append "3:27: " rest-message)
                    (string-append "4:31: " rest-message)
                    (string-append "5:13: " rest-message))
              (rnrs-diags
               (string-append "(define (f xs) (map (lambda args 1) xs))\n"
                              "(define (g) (let loop ([f (lambda r r)]) 1))\n"
                              "(define (h) (let-values ([(a) (case-lambda [() 1])]) a))\n"
                              "(define (k) (lambda (x . r) x))")))

;;; Bodies

(check-equal! "define contexts"
              (list
               "2:23: bad_form: a definition is not allowed here"
               "2:36: unbound_name: y is not bound"
               "3:17: bad_form: a definition must come before the expressions of a body"
               "4:1: bad_form: a body needs at least one expression"
               "5:22: bad_form: a definition is not allowed here"
               "6:28: bad_form: a definition is not allowed here"
               "7:20: bad_form: a definition is not allowed here"
               (string-append "8:13: bad_record: define-record-type is only allowed"
                              " at the top level of a library"))
              (rnrs-diags
               (string-append "(define (f x) (when x (define y 1) y))\n"
                              "(define (g x) x (define y 1) y)\n"
                              "(define (h x) (define y 1))\n"
                              "(define (k x) (cond [(define y 1) 1] [else 2]))\n"
                              "(define (m x) (case x [(1) (define y 1)] [else 2]))\n"
                              "(define (n x) (car (define y 1)))\n"
                              "(define (p) (define-record-type q (fields a)) 1)")))

(check-equal! "defines in parameterize, let-values and named let bodies"
              '()
              (diags-of "(chezscheme)"
                        (string-append
                         "(define (f p) (parameterize ([p 1]) (define y 2) y))\n"
                         "(define (g) (let-values ([(a) 1]) (define y a) y))\n"
                         "(define (h) (let loop ([i 1]) (define y i) y))")))

(define begin-message
  "bad_form: a begin with definitions is not supported: write them without the begin")

(check-equal! "begin"
              (list (string-append "2:1: " begin-message)
                    "3:1: bad_form: (begin) is empty"
                    (string-append "4:13: " begin-message))
              (rnrs-diags (string-append "(begin (define x 1))\n"
                                         "(begin)\n"
                                         "(define (f) (begin (define x 1) x))\n"
                                         "(begin 1 2)")))

(check-equal! "a top-level begin with no defines"
              '((top_expr (e_begin ((e_quote (q_number 1))))))
              (bare-body "(rnrs)" "(begin 1)"))

;;; Defines

(check-equal! "bad defines"
              (list
               "2:1: bad_form: expected (define NAME EXPR)"
               "3:1: bad_form: a curried define is not supported"
               (string-append "4:1: bad_form: expected (define NAME EXPR)"
                              " or (define (NAME PARAM ...) BODY ...)")
               "5:12: bad_form: a parameter must be a name")
              (rnrs-diags (string-append "(define x)\n"
                                         "(define ((f a) b) 1)\n"
                                         "(define 1 2)\n"
                                         "(define (g 1) 2)")))

(check-equal! "defining an imported name, defining twice"
              '("2:9: duplicate_definition: car is imported, so it can't be defined here"
                "4:9: duplicate_definition: f is defined twice")
              (rnrs-diags "(define car 1)\n(define f 1)\n(define f 2)"))

(check-equal! "imported here, at the import spec"
              '(1 32 "imported here")
              (first-note (lib-text "" "(rnrs)" "(define car 1)")))

(check-equal! "a rest define"
              '((top_define
                 (bind f (e_lambda (formals () (rest xs))
                                   (body () ((e_var xs (ref_local (loc 2 14)))))))))
              (bare-body "(rnrs)" "(define (f . xs) xs)"))

;;; Exports

(let-values ([(lib diags) (ast-of (lib-text "f car zz" "(rnrs)" "(define (f) 1)"))])
  (check-equal! "exports"
                '("1:24: bad_export: car is imported: re-exports are not supported"
                  "1:28: bad_export: zz is exported but not defined here")
                (map diag->string diags)))

(let-values ([(lib diags) (ast-of (lib-text "car" "(rnrs)" "(define car 1)"))])
  (check-equal! "an export defined over an import: one diag"
                (list (string-append "2:9: duplicate_definition: car is imported,"
                                     " so it can't be defined here"))
                (map diag->string diags)))

;;; Simple forms

(check-equal! "one-armed if, cond and case without else"
              '("2:15: bad_form: if needs an else arm"
                "3:15: bad_form: cond needs an else clause"
                "4:15: bad_form: case needs an else clause"
                "5:15: bad_form: expected (if TEST THEN ELSE)")
              (rnrs-diags (string-append "(define (f x) (if x 1))\n"
                                         "(define (g x) (cond [x 1]))\n"
                                         "(define (h x) (case x [(1) 1]))\n"
                                         "(define (k x) (if x 1 2 3))")))

(check-equal! "cond clauses"
              '("2:21: bad_form: a cond clause needs a body: [TEST EXPR ...]"
                "3:21: bad_form: else must be the last clause"
                "4:21: bad_form: => takes one expression: [TEST => EXPR]"
                "5:21: bad_form: expected [else EXPR ...]")
              (rnrs-diags (string-append "(define (f x) (cond [x] [else 1]))\n"
                                         "(define (g x) (cond [else 1] [x 2]))\n"
                                         "(define (h x) (cond [x => car cdr] [else 1]))\n"
                                         "(define (k x) (cond [else]))")))

(check-equal! "cond with =>"
              '(e_cond ((c_arrow (e_var x (ref_local (loc 2 12)))
                                 (e_var car (ref_global o_primitive car))))
                       (body () ((e_quote (q_number 1)))))
              (f-bare "(rnrs)" "(define (f x) (cond [x => car] [else 1]))"))

(check-equal! "case keys must be a list"
              '("2:24: bad_form: case keys must be in a list: [(KEY ...) EXPR ...]")
              (rnrs-diags "(define (f x) (case x [1 'a] [else 'b]))"))

(check-equal! "when, unless, and, or, assert"
              '(e_and ((e_var x (ref_local (loc 2 12)))
                       (e_or ())
                       (e_assert (e_var x (ref_local (loc 2 12))))
                       (e_when (e_var x (ref_local (loc 2 12)))
                               (body () ((e_quote (q_number 1)))))
                       (e_unless (e_var x (ref_local (loc 2 12)))
                                 (body () ((e_quote (q_number 2)))))))
              (f-bare "(rnrs)"
                      "(define (f x) (and x (or) (assert x) (when x 1) (unless x 2)))"))

(check-equal! "bad simple forms"
              '("2:13: bad_form: expected (assert EXPR)"
                "3:13: bad_form: expected (when TEST EXPR ...)"
                "4:13: bad_form: expected (lambda FORMALS BODY ...)"
                "5:13: bad_form: expected (case-lambda [FORMALS BODY ...] ...)"
                "6:20: bad_form: expected (let ([NAME EXPR] ...) BODY ...)")
              (rnrs-diags (string-append "(define (f) (assert))\n"
                                         "(define (g) (when 1))\n"
                                         "(define (h) (lambda))\n"
                                         "(define (k) (case-lambda))\n"
                                         "(define (m) (let ([1 2]) 3))")))

(check-equal! "set!"
              '("3:43: bad_form: car is imported: it can't be set!"
                "3:56: unbound_name: zz is not bound"
                "3:68: bad_form: if is syntax, not a variable")
              (rnrs-diags
               (string-append "(define x 1)\n"
                              "(define (f y) (set! y 2) (set! x 3) (set! car 4)"
                              " (set! zz 5) (set! if 6))")))

(check-equal! "set! refs"
              '(at 3 26 (e_set (at 3 32 x) (ref_global (o_library (t)) x)
                               (at 3 34 (e_quote (at 3 34 (q_number 3))))))
              (f-expr "(rnrs)" "(define x 1)\n(define (f y) (set! y 2) (set! x 3))"))

;;; Literals and quote

(check-equal! "literals and quotes, by shape"
              '((top_define (bind a (e_quote (q_pair (q_number 1) (q_number 2)))))
                (top_define
                 (bind b (e_quote (q_pair (q_symbol x)
                                          (q_pair (q_pair (q_symbol y) (q_symbol z))
                                                  (q_symbol w))))))
                (top_define
                 (bind c (e_quote (q_vector ((q_number 1) (q_char #\a) (q_string "s"))))))
                (top_define (bind d (e_quote (q_list ())))))
              (bare-body "(rnrs)"
                         (string-append "(define a '(1 . 2))\n"
                                        "(define b '(x (y . z) . w))\n"
                                        "(define c '#(1 #\\a \"s\"))\n"
                                        "(define d '())")))

(check-equal! "a dotted quote: the inner pairs are at their car"
              '(at 2 15 (q_pair (at 2 15 (q_pair (at 2 16 (q_symbol y))
                                                 (at 2 20 (q_symbol z))))
                                (at 2 25 (q_symbol w))))
              (let* ([tops (tops-of "(rnrs)" "(define b '(x (y . z) . w))")]
                     [top (sx:at-node (car tops))]
                     [q (sx:at-node (sx:bind-value (sx:top_define-bind top)))])
                (show (sx:q_pair-cdr (sx:at-node (sx:e_quote-data q))))))

(check-equal! "(a . (b)) is a list"
              '((top_define (bind a (e_quote (q_list ((q_symbol a) (q_symbol b)))))))
              (bare-body "(rnrs)" "(define a '(a . (b)))"))

(check-equal! "literals"
              '((at 2 1 (top_expr
                         (e_call (at 2 2 (e_var list (ref_global o_primitive list)))
                                 ((at 2 7 (e_quote (at 2 7 (q_number 1))))
                                  (at 2 9 (e_quote (at 2 9 (q_string "a"))))
                                  (at 2 13 (e_quote (at 2 13 (q_char #\b))))
                                  (at 2 17 (e_quote (at 2 17 (q_bool #f)))))))))
              (body-of "(rnrs)" "(list 1 \"a\" #\\b #f)"))

(check-equal! "bad quotes and literals"
              '("2:11: bad_form: quote a vector literal: '#(...)"
                "3:11: bad_form: () is not an expression: write '()"
                "4:11: bad_quote: expected (quote DATUM)"
                "5:11: bad_quote: expected (quote DATUM)"
                "6:11: bad_form: a dotted list is not an expression")
              (rnrs-diags (string-append "(define c #(1))\n"
                                         "(define d ())\n"
                                         "(define e (quote))\n"
                                         "(define g (quote 1 2))\n"
                                         "(define h (car . x))")))

;;; More cases

(check-equal! "(ychr runtime): a value and a keyword"
              '("2:30: unknown_form: compound3 is not in the checked subset")
              (diags-of "(rnrs) (ychr runtime)"
                        "(define (f x) (term-arity x) (compound3 x 1 2 3))"))

(check-equal! "(ychr runtime) names are o_library"
              '(e_call (e_var term-arity
                              (ref_global (o_library (ychr runtime)) term-arity))
                       ((e_var x (ref_local (loc 2 12)))))
              (f-bare "(rnrs) (ychr runtime)" "(define (f x) (term-arity x))"))

(check-equal! "a lambda as the head of a call"
              '(e_call (e_lambda (formals (x) no_rest)
                                 (body () ((e_var x (ref_local (loc 2 23))))))
                       ((e_quote (q_number 1))))
              (f-bare "(rnrs)" "(define (f) ((lambda (x) x) 1))"))

(check-equal! "a literal as the head of a call is left to the type checker"
              '(e_call (e_quote (q_number 1)) ((e_quote (q_number 2))))
              (f-bare "(rnrs)" "(define (f) (1 2))"))

(check-equal! "guard with =>"
              '(e_guard e
                        ((c_arrow (e_var e (ref_local (loc 2 21)))
                                  (e_var car (ref_global o_primitive car))))
                        no_else
                        (body () ((e_quote (q_number 1)))))
              (f-bare "(rnrs)" "(define (f) (guard (e [e => car]) 1))"))

(check-equal! "let-values with dotted and bare formals"
              '(e_let_values
                ((values_bind (formals (a) (rest b)) (e_quote (q_number 1)))
                 (values_bind (formals () (rest c)) (e_quote (q_number 2))))
                (body () ((e_var c (ref_local (loc 2 39))))))
              (f-bare "(rnrs)" "(define (f) (let-values ([(a . b) 1] [c 2]) c))"))

(check-equal! "else not imported"
              '("2:22: unbound_name: else is not bound"
                "2:15: bad_form: cond needs an else clause")
              (diags-of "(only (rnrs) define cond)" "(define (f x) (cond [else 1]))"))

(check-equal! "a constructor as a value"
              (list (string-append "2:13: unbound_name: s:circle is a constructor:"
                                   " use a pattern or s:make-circle"))
              (diags-of "(rnrs) (prefix (ychr ground-types shapes) s:)"
                        "(define (f) s:circle)"))

;; The diags of a library whose schemas come from
;; tests/unit/data/scope, not build/gen.
(define (fixture-diags imports body)
  (let*-values ([(text) (lib-text "" imports body)]
                [(s read-diags) (read-library "t.sls" text)]
                [(h header-diags) (parse-header "t.sls" s)]
                [(env) (new-library-env (map car (library-directories))
                                        "tests/unit/data/scope" '())]
                [(sc scope-diags) (library-scope! env h)]
                [(lib diags) (header->library h sc #f)])
    (map diag->string (append read-diags header-diags scope-diags diags))))

;; The maker's name is the schema's: YCHR escapes / (names.schema.scm).
(check-equal! "an escaped constructor as a value"
              (list (string-append "2:13: unbound_name: n:a__u2f__b is a constructor:"
                                   " use a pattern or n:make-a__u2f__b"))
              (fixture-diags "(rnrs) (prefix (ychr ground-types names) n:)"
                             "(define (f) n:a__u2f__b)"))

(check-equal! "an internal define named define: one diag"
              '("2:21: syntax_name_bound: define can't be bound: it is syntax")
              (rnrs-diags "(define (f) (define define 1) define)"))

(check-equal! "the clauses after a misplaced else are parsed"
              '("2:21: bad_form: else must be the last clause"
                "2:31: bad_form: expected (if TEST THEN ELSE)")
              (rnrs-diags "(define (f x) (cond [else 1] [(if) 2]))"))

(check-equal! "a top-level set!"
              '((top_define (bind x (e_quote (q_number 1))))
                (top_expr (e_set x (ref_global (o_library (t)) x)
                                 (e_quote (q_number 2)))))
              (bare-body "(rnrs)" "(define x 1)\n(set! x 2)"))

(let-values ([(lib diags) (ast-of (lib-text "f" "(rnrs)" "(define (f) (if 1))"))])
  (check-equal! "an export of a define that does not parse: no export diag"
                '("2:13: bad_form: expected (if TEST THEN ELSE)")
                (map diag->string diags)))

(check-equal! "set! of a keyword"
              '("2:19: unknown_form: do is not in the checked subset")
              (diags-of "(chezscheme)" "(define (f) (set! do 1))"))

;;; Quasiquote

(check-equal! "a template with no unquote is a datum"
              '((e_quasiquote (qq_datum (a 1))) (e_quasiquote (qq_datum ())))
              (list (f-bare "(rnrs)" "(define (f) `(a 1))")
                    (f-bare "(rnrs)" "(define (f) `())")))

(let* ([e (sx:at-node (f-last "(rnrs)" "(define (f) `(a . b))"))]
       [q (sx:at-node (sx:e_quasiquote-template e))])
  (check-equal! "a dotted template with no unquote is a datum" '(a . b)
                (sx:qq_datum-value q)))

(check-equal! "unquote, splice, and a datum tail after a dot"
              '(e_quasiquote
                (qq_list ((qq_elem (qq_datum a))
                          (qq_elem (qq_unquote (e_var x (ref_local (loc 2 12)))))
                          (qq_splice (e_var xs (ref_local (loc 2 14)))))
                         (qq_datum b)))
              (f-bare "(rnrs)" "(define (f x xs) `(a ,x ,@xs . b))"))

(check-equal! "a splice, then an unquote after the dot"
              '(e_quasiquote (qq_list ((qq_splice (e_var x (ref_local (loc 2 12)))))
                                      (qq_unquote (e_var y (ref_local (loc 2 14))))))
              (f-bare "(rnrs)" "(define (f x y) `(,@x . ,y))"))

(check-equal! "(a . ,x): the tail is an unquote, at the comma"
              '(at 2 15
                   (e_quasiquote
                    (at 2 16
                        (qq_list ((at 2 17 (qq_elem (at 2 17 (qq_datum a)))))
                                 (at 2 21
                                     (qq_unquote
                                      (at 2 22 (e_var x (ref_local (loc 2 12))))))))))
              (f-expr "(rnrs)" "(define (f x) `(a . ,x))"))

(check-equal! "`,x is an unquote"
              '(e_quasiquote (qq_unquote (e_var x (ref_local (loc 2 12)))))
              (f-bare "(rnrs)" "(define (f x) `,x)"))

(check-equal! "quote in a template is data, its unquote works"
              '(e_quasiquote
                (qq_list ((qq_elem (qq_datum quote))
                          (qq_elem (qq_unquote (e_var s (ref_local (loc 2 12))))))
                         (qq_datum ())))
              (f-bare "(rnrs)" "(define (f s) `(quote ,s))"))

(check-equal! "only the lists with an unquote are qq_list"
              '(e_quasiquote
                (qq_list ((qq_elem (qq_datum 1))
                          (qq_elem (qq_list ((qq_elem (qq_datum 2))
                                             (qq_elem (qq_unquote
                                                       (e_var x (ref_local (loc 2 12))))))
                                            (qq_datum ())))
                          (qq_elem (qq_datum (3))))
                         (qq_datum ())))
              (f-bare "(rnrs)" "(define (f x) `(1 (2 ,x) (3)))"))

(check-equal! "any expression in an unquote, a quasiquote in it"
              '(e_quasiquote
                (qq_list ((qq_elem (qq_unquote
                                    (e_call (e_var g (ref_local (loc 2 12)))
                                            ((e_var x (ref_local (loc 2 14)))))))
                          (qq_elem (qq_unquote
                                    (e_call (e_var car (ref_global o_primitive car))
                                            ((e_quasiquote (qq_datum (b))))))))
                         (qq_datum ())))
              (f-bare "(rnrs)" "(define (f g x) `(,(g x) ,(car `(b))))"))

(check-equal! "unquote by binding: an unbound unquote is data"
              '(e_quasiquote
                (qq_list ((qq_elem (qq_unquote (e_var x (ref_local (loc 2 14)))))
                          (qq_elem (qq_datum (unquote x))))
                         (qq_datum ())))
              (f-bare "(prefix (rnrs) r:)"
                      "(r:define (f x) (r:quasiquote ((r:unquote x) (unquote x))))"))

(check-equal! "quasiquote errors"
              '("2:19: bad_quasiquote: a nested quasiquote is not supported"
                "3:14: bad_quasiquote: a vector in a quasiquote is not supported"
                "4:17: bad_quasiquote: a vector in a quasiquote is not supported"
                "5:21: bad_quasiquote: ,@ after a dot is not supported: write (a ,@xs)"
                "6:16: bad_quasiquote: ,@ must be an item of a list"
                "7:14: bad_quasiquote: expected (unquote EXPR)"
                "8:13: bad_quasiquote: expected (quasiquote TEMPLATE)"
                "9:17: bad_quasiquote: expected (unquote EXPR)"
                "10:17: bad_quasiquote: expected (unquote-splicing EXPR)"
                "11:20: bad_quasiquote: a nested quasiquote is not supported"
                "12:18: unbound_name: y is not bound")
              (rnrs-diags (string-append "(define (f x) `(a `b))\n"
                                         "(define (g) `#(1))\n"
                                         "(define (h) `(a #(1)))\n"
                                         "(define (k x) `(a . ,@x))\n"
                                         "(define (m x) `,@x)\n"
                                         "(define (n) `(unquote 1 2))\n"
                                         "(define (o) (quasiquote))\n"
                                         "(define (r) `(a unquote))\n"
                                         "(define (s) `(a (unquote-splicing)))\n"
                                         "(define (u x) `(a (quasiquote 1)))\n"
                                         "(define (v) `(a ,y))")))

;;; define-record-type

(define field-usage
  (string-append "bad_record: expected NAME, (immutable NAME [ACCESSOR])"
                 " or (mutable NAME [ACCESSOR MUTATOR])"))

(let ([body (string-append "(define-record-type p (fields a (mutable b)))\n"
                           "(define (f x) (list (make-p 1) (p? x) (p-b-set! x 3)))")])
  (check-equal! "a record"
                '(top_record
                  (record_def p make-p p?
                              ((rec_field a p-a immutable)
                               (rec_field b p-b (mutable p-b-set!)))))
                (car (bare-body "(rnrs)" body)))
  (check-equal! "the names of a record are own top-level values"
                '(e_call (e_var list (ref_global o_primitive list))
                         ((e_call (e_var make-p (ref_global (o_library (t)) make-p))
                                  ((e_quote (q_number 1))))
                          (e_call (e_var p? (ref_global (o_library (t)) p?))
                                  ((e_var x (ref_local (loc 3 12)))))
                          (e_call (e_var p-b-set! (ref_global (o_library (t)) p-b-set!))
                                  ((e_var x (ref_local (loc 3 12)))
                                   (e_quote (q_number 3))))))
                (f-bare "(rnrs)" body)))

(check-equal! "(NAME CTOR PRED), field specs, sealed"
              '((top_record
                 (record_def point mk pt?
                             ((rec_field x px immutable)
                              (rec_field y py (mutable set-py!))
                              (rec_field z point-z immutable)))))
              (bare-body "(rnrs)"
                         (string-append "(define-record-type (point mk pt?)\n"
                                        "  (fields (immutable x px)"
                                        " (mutable y py set-py!) (immutable z))\n"
                                        "  (sealed #t))")))

(let-values ([(lib diags) (ast-of (lib-text "p make-p p-a" "(rnrs)"
                                             "(define-record-type p (fields a))"))])
  (check-equal! "a record name and its names can be exported" '() diags))

(check-equal! "nongenerative: the same record as without"
              (bare-body "(rnrs)" "(define-record-type p (fields a))")
              (bare-body "(rnrs)"
                         (string-append "(define-record-type p (nongenerative t:p)"
                                        " (fields a))")))

(check-equal! "nongenerative with no uid" '()
              (rnrs-diags "(define-record-type p (fields a) (nongenerative))"))

(check-equal! "record errors"
              (list
               (string-append "2:23: bad_record: only the fields, sealed, nongenerative"
                              " and parent clauses are supported")
               "2:47: bad_record: fields comes twice"
               "2:70: bad_record: sealed comes twice"
               ;; ast-of is a typed check.
               (string-append "3:23: bad_record: parent is only allowed"
                              " in untyped libraries (--no-types)")
               "3:34: bad_record: expected (sealed BOOLEAN)"
               "3:66: duplicate_definition: a is bound twice"
               (string-append "4:31: " field-usage)
               (string-append "4:45: " field-usage)
               "6:21: bad_record: expected NAME or (NAME CONSTRUCTOR PREDICATE)"
               "7:1: bad_record: expected (define-record-type NAME CLAUSE ...)"
               "8:9: duplicate_definition: p is defined twice"
               "9:21: duplicate_definition: car is imported, so it can't be defined here"
               ;; From the second pass: a bad field leaves the others bound.
               "5:19: bad_form: r is a record name, not a value")
              (rnrs-diags
               (string-append
                "(define-record-type p (protocol 1) (fields a) (fields b) (sealed #t)"
                " (sealed #f))\n"
                "(define-record-type q (parent p) (sealed 1)"
                " (fields a (immutable a q-a2)))\n"
                "(define-record-type r (fields (mutable a b) (foo c) d))\n"
                "(define (g) (list r (r-d 1)))\n"
                "(define-record-type (s t))\n"
                "(define-record-type)\n"
                "(define p 1)\n"
                "(define-record-type car)")))

;;; match

(define shapes "(rnrs) (vhc std) (vhc match) (prefix (ychr ground-types shapes) sh:)")

(check-equal! "constructor patterns: one identity through two prefixes"
              '(e_match
                (e_var x (ref_local (loc 2 12)))
                ((match_clause (p_con sh:circle shapes circle (p_wild (p_var r)))
                               (body () ((e_var r (ref_local (loc 2 38))))))
                 (match_clause (p_con s2:circle shapes circle ((p_var c) p_wild))
                               (body () ((e_var c (ref_local (loc 2 56))))))
                 (match_clause (p_con sh:dot shapes dot ())
                               (body () ((e_quote (q_number 0))))))
                (else_clause (body ((bind y (e_quote (q_number 1))))
                                   ((e_var y (ref_local (loc 2 91)))))))
              (f-bare (string-append shapes " (prefix (ychr ground-types shapes) s2:)")
                      (string-append "(define (f x) (match x [(sh:circle _ r) r]"
                                     " [(s2:circle c _) c] [(sh:dot) 0]"
                                     " [else (define y 1) y]))")))

(check-equal! "(), cons and pair patterns, a define in a clause"
              '(at 2 16
                   (e_match
                    (at 2 23 (e_var xs (ref_local (loc 2 12))))
                    ((at 2 26 (match_clause
                               (at 2 27 p_nil)
                               (body () ((at 2 30 (e_quote (at 2 30 (q_number 0))))))))
                     (at 2 33 (match_clause
                               (at 2 34 (p_cons (at 2 40 (p_pair (at 2 46 (p_var k))
                                                                 (at 2 48 (p_var v))))
                                                (at 2 51 (p_var rest))))
                               (body ((at 2 57 (bind (at 2 65 z)
                                                     (at 2 67 (e_var k (ref_local
                                                                        (loc 2 46)))))))
                                     ((at 2 70 (e_var z (ref_local (loc 2 65)))))))))
                    (at 2 16 no_else)))
              (f-expr shapes
                      (string-append "(define (f xs) (match xs [() 0]"
                                     " [(cons (pair k v) rest) (define z k) z]))")))

(check-equal! "pattern errors"
              (list
               "2:36: bad_form: else must be the last clause"
               "2:25: bad_pattern: expected (C P ...) or else"
               "2:31: bad_pattern: expected (C P ...) or else"
               "3:26: bad_pattern: list is not a constructor"
               "3:39: bad_pattern: foo is not a constructor"
               "3:58: duplicate_definition: a is bound twice"
               "3:65: bad_pattern: cons and pair take two patterns"
               "4:15: bad_form: match needs at least one clause"
               (string-append "5:36: syntax_name_bound: sh:point? can't be bound:"
                              " match uses it as a test")
               "5:59: syntax_name_bound: sh:dot can't be bound: it is a constructor"
               "5:86: syntax_name_bound: else can't be bound: it is syntax"
               "6:34: unbound_name: y is not bound"
               "6:38: bad_pattern: expected a pattern: (C P ...)"
               "6:47: bad_form: a body needs at least one expression"
               "6:59: bad_pattern: expected a pattern: (C P ...), (), a name or _"
               "7:25: bad_pattern: cons and pair take two patterns"
               "7:42: bad_pattern: expected a pattern: (C P ...), (), a name or _"
               "7:73: bad_pattern: expected a pattern: (C P ...), (), a name or _")
              (diags-of shapes
                        (string-append
                         "(define (f x) (match x [y 1] [_ 2] [else 3] [(sh:dot) 4]))\n"
                         "(define (g x) (match x [(list a) 1] [(foo a) 2] [(cons a a) 3]"
                         " [(cons a) 4]))\n"
                         "(define (h x) (match x))\n"
                         "(define (k x) (match x [(sh:circle sh:point? r) 1]"
                         " [(cons sh:dot b) 2] [(sh:circle _ else) 3]))\n"
                         "(define (m x) (match x [(sh:dot) y] [(\"s\") 1] [(sh:dot)]"
                         " [1 2]))\n"
                         "(define (n x) (match x [(pair a b c) 1] [(sh:circle . a) 1]"
                         " [(sh:circle 1 r) 1]))")))

(check-equal! "pattern arity"
              (list
               "2:25: bad_pattern: sh:point takes 2 fields, but the pattern has 1"
               "2:42: bad_pattern: sh:circle takes 2 fields, but the pattern has 3"
               "2:64: bad_pattern: sh:dot takes no fields, but the pattern has 1"
               "3:3: bad_pattern: sh:point takes 2 fields, but the pattern has none"
               "3:29: bad_pattern: sh:point takes 2 fields, but the pattern has 1"
               "3:49: bad_pattern: s2:dot takes no fields, but the pattern has 1")
              (diags-of (string-append shapes " (prefix (ychr ground-types shapes) s2:)")
                        (string-append
                         "(define (f x) (match x [(sh:point a) 1] [(sh:circle a b c) 2]"
                         " [(sh:dot y) 3]\n"
                         " [(sh:point) 4] [(sh:circle (sh:point a) r) 5]"
                         " [(s2:dot q) 6]))")))
(check-equal! "pattern arity: one field"
              '("2:25: bad_pattern: core:lit takes 1 field, but the pattern has 2")
              (diags-of (string-append "(rnrs) (vhc match)"
                                       " (prefix (ychr ground-types sample_core) core:)")
                        "(define (f x) (match x [(core:lit a b) 1] [else 2]))"))
(check-equal! "cons count: reported with a bad sub-pattern too"
              '("2:31: bad_pattern: expected a pattern: (C P ...), (), a name or _"
                "2:25: bad_pattern: cons and pair take two patterns")
              (diags-of shapes "(define (f x) (match x [(cons 1 a b) 1] [else 2]))"))

(check-equal! "cons, pair and _ by binding"
              '("2:42: bad_pattern: cons is not a constructor")
              (diags-of shapes
                        "(define (f x) (let ([cons 1]) (match x [(cons a b) a])))"))

(check-equal! "C? can't be bound anywhere"
              (list (string-append "2:12: syntax_name_bound: sh:point? can't be bound:"
                                   " match uses it as a test")
                    (string-append "3:20: syntax_name_bound: sh:dot? can't be bound:"
                                   " match uses it as a test"))
              (diags-of shapes (string-append "(define (f sh:point? x) x)\n"
                                              "(define (g) (let ([sh:dot? 1]) 1))")))

(check-equal! "a record with no clauses; its name in set! and as a call head"
              '("3:19: bad_form: p is a record name, not a value"
                "4:14: bad_form: p is a record name, not a value")
              (rnrs-diags (string-append "(define-record-type p)\n"
                                         "(define (f) (set! p 1))\n"
                                         "(define (g) (p 1))")))

(check-equal! "set! of a name a record makes"
              (map (lambda (n)
                     (format "3:~a: bad_form: ~a is made by define-record-type: ~a"
                             (car n) (cdr n) "it can't be set!"))
                   '((19 . make-p) (35 . p?) (47 . p-a) (60 . p-a-set!)))
              (rnrs-diags (string-append "(define-record-type p (fields (mutable a)))\n"
                                         "(define (f) (set! make-p 1) (set! p? 1)"
                                         " (set! p-a 1) (set! p-a-set! 1))\n"
                                         "(define (g make-p) (set! make-p 1))")))

(check-equal! "set! of a record name: before the record, at the top level, custom names"
              (map (lambda (n)
                     (format "~a: bad_form: ~a is made by define-record-type: ~a"
                             (car n) (cdr n) "it can't be set!"))
                   '(("2:19" . mk) ("3:7" . q-b) ("6:19" . is-q?) ("6:34" . q-c)
                     ("6:47" . put-c!)))
              (rnrs-diags (string-append "(define (f) (set! mk 1))\n"
                                         "(set! q-b 2)\n"
                                         "(define-record-type (q mk is-q?)\n"
                                         "  (fields (immutable a q-b)"
                                         " (mutable c q-c put-c!)))\n"
                                         "(define (g) (set! is-q? 1) (set! q-c 1)"
                                         " (set! put-c! 1))")))

(check-equal! "an accessor that is also the mutator"
              '("2:31: duplicate_definition: q-a is defined twice")
              (rnrs-diags "(define-record-type q (fields (mutable a q-a q-a)))"))
