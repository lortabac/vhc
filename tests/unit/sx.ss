;;; The generated sx and check_diag libraries: build one term per
;;; constructor and read every field back.
(import (chezscheme) (tests harness)
        (only (ychr runtime) term-arg ground?)
        (prefix (ychr ground-types sx) sx:)
        (prefix (ychr ground-types check_diag) diag:))

;;; Helpers

(define (loc line) (sx:make-loc "t.sls" line 1))

(define (at line node) (sx:make-at (loc line) node))

(define (node a) (sx:at-node a))

(define (line a) (sx:loc-line (sx:at-loc a)))

;; A ref to a local bound at line 1.
(define a-ref (sx:make-ref_local (loc 1)))

;; A variable reference, at line 1.
(define (ev name) (at 1 (sx:make-e_var name a-ref)))

;; The name of an at(e_var).
(define (var-name a) (sx:e_var-name (node a)))

;; A body with no defines.
(define (body-of exprs) (sx:make-body '() exprs))

;; The names of the e_vars in a body.
(define (body-names b) (map var-name (sx:body-exprs b)))

(define (bind name e) (at 1 (sx:make-bind (at 1 name) e)))

(define (bind-pair b)
  (cons (node (sx:bind-name (node b))) (var-name (sx:bind-value (node b)))))

(define (no-rest . names)
  (sx:make-formals (map (lambda (n) (at 1 n)) names) sx:no_rest))

;; Checks that t is a C (pred) and is ground.
(define (check-term! name pred t)
  (check! (string-append name "?") (pred t))
  (check! (string-append name " ground?") (ground? t)))

;;; loc and at

(let ([l (sx:make-loc "t.sls" 4 7)])
  (check-term! "loc" sx:loc? l)
  (check-equal! "loc-file" "t.sls" (sx:loc-file l))
  (check-equal! "loc-line" 4 (sx:loc-line l))
  (check-equal! "loc-col" 7 (sx:loc-col l)))

(let* ([a (at 3 (sx:make-e_var 'x a-ref))]
       [moved (sx:at-with-node a (sx:make-e_var 'y a-ref))])
  (check-term! "at" sx:at? a)
  (check-equal! "at-node" 'x (var-name a))
  (check-equal! "at-with-node" 'y (var-name moved))
  (check-equal! "at-with-node keeps loc" 3 (line moved))
  (check-equal! "at-with-node leaves the original" 'x (var-name a))
  ;; match reads fields by position: loc is 0, node is 1.
  (check! "term-arg 0 is the loc" (eq? (sx:at-loc a) (term-arg a 0)))
  (check! "term-arg 1 is the node" (eq? (node a) (term-arg a 1))))

;;; import_set and renaming

(define std (at 1 (sx:make-i_library '(vhc std))))

;; The library name inside an at(i_library).
(define (lib-name a) (sx:i_library-name (node a)))

(check-term! "i_library" sx:i_library? (node std))
(check-equal! "i_library-name" '(vhc std) (lib-name std))

(let ([i (sx:make-i_only std (list (at 1 'pair)))])
  (check-term! "i_only" sx:i_only? i)
  (check-equal! "i_only-set" '(vhc std) (lib-name (sx:i_only-set i)))
  (check-equal! "i_only-names" '(pair) (map node (sx:i_only-names i))))

(let ([i (sx:make-i_except std (list (at 1 'fst)))])
  (check-term! "i_except" sx:i_except? i)
  (check-equal! "i_except-set" '(vhc std) (lib-name (sx:i_except-set i)))
  (check-equal! "i_except-names" '(fst) (map node (sx:i_except-names i))))

(let ([i (sx:make-i_prefix std 'std:)])
  (check-term! "i_prefix" sx:i_prefix? i)
  (check-equal! "i_prefix-set" '(vhc std) (lib-name (sx:i_prefix-set i)))
  (check-equal! "i_prefix-prefix" 'std: (sx:i_prefix-prefix i)))

(let* ([r (sx:make-renaming 'snd 'second)]
       [i (sx:make-i_rename std (list (at 1 r)))])
  (check-term! "renaming" sx:renaming? r)
  (check-equal! "renaming-from" 'snd (sx:renaming-from r))
  (check-equal! "renaming-to" 'second (sx:renaming-to r))
  (check-term! "i_rename" sx:i_rename? i)
  (check-equal! "i_rename-set" '(vhc std) (lib-name (sx:i_rename-set i)))
  (check! "i_rename-renames" (eq? r (node (car (sx:i_rename-renames i))))))

;;; Records

(let* ([id (sx:make-rec_field 'id 'job-id sx:immutable)]
       [state (sx:make-rec_field 'state 'job-state (sx:make-mutable 'job-state-set!))]
       [rd (sx:make-record_def (at 7 'job) 'make-job 'job?
                               (list (at 7 id) (at 8 state)))])
  (check-term! "rec_field" sx:rec_field? id)
  (check-equal! "rec_field-name" 'id (sx:rec_field-name id))
  (check-equal! "rec_field-accessor" 'job-id (sx:rec_field-accessor id))
  (check-term! "immutable" sx:immutable? (sx:rec_field-mutator id))
  (check-term! "mutable" sx:mutable? (sx:rec_field-mutator state))
  (check-equal! "mutable-name" 'job-state-set!
                (sx:mutable-name (sx:rec_field-mutator state)))
  (check! "mutator-type?" (sx:mutator-type? sx:immutable))
  (check-term! "record_def" sx:record_def? rd)
  (check-equal! "record_def-name" 'job (node (sx:record_def-name rd)))
  (check-equal! "record_def-ctor" 'make-job (sx:record_def-ctor rd))
  (check-equal! "record_def-pred" 'job? (sx:record_def-pred rd))
  (check-equal! "record_def-fields" '(id state)
                (map (lambda (f) (sx:rec_field-name (node f)))
                     (sx:record_def-fields rd))))

;;; top and library

(let* ([b (sx:make-bind (at 2 'f) (ev 'g))]
       [rd (sx:make-record_def (at 3 'r) 'make-r 'r? '())]
       [d (sx:make-top_define b)]
       [r (sx:make-top_record rd)]
       [e (sx:make-top_expr (sx:make-e_var 'h a-ref))]
       [lib (sx:make-library "t.sls" (at 1 '(t)) (list (at 1 'f))
                             (list (at 1 (sx:make-i_library '(chezscheme))))
                             (list (at 2 d) (at 3 r) (at 4 e)))])
  (check-term! "bind" sx:bind? b)
  (check-equal! "bind" '(f . g) (bind-pair (at 2 b)))
  (check-term! "top_define" sx:top_define? d)
  (check-equal! "top_define-bind" 'f (node (sx:bind-name (sx:top_define-bind d))))
  (check-term! "top_record" sx:top_record? r)
  (check-equal! "top_record-record" 'r
                (node (sx:record_def-name (sx:top_record-record r))))
  (check-term! "top_expr" sx:top_expr? e)
  (check-equal! "top_expr-value" 'h (sx:e_var-name (sx:top_expr-value e)))
  (check-term! "library" sx:library? lib)
  (check-equal! "library-file" "t.sls" (sx:library-file lib))
  (check-equal! "library-name" '(t) (node (sx:library-name lib)))
  (check-equal! "library-name has a loc" 1 (line (sx:library-name lib)))
  (check-equal! "library-exports" '(f) (map node (sx:library-exports lib)))
  (check-equal! "library-imports" '((chezscheme))
                (map (lambda (i) (sx:i_library-name (node i))) (sx:library-imports lib)))
  (check-equal! "library-body" '(2 3 4) (map line (sx:library-body lib))))

;;; body, formals, rest

(let* ([b (sx:make-body (list (bind 'a (ev 'x))) (list (ev 'y) (ev 'z)))]
       [fixed (no-rest 'p 'q)]
       [r (sx:make-rest (at 1 'more))]
       [with-rest (sx:make-formals (list (at 1 'p)) r)])
  (check-term! "body" sx:body? b)
  (check-equal! "body-defs" '((a . x)) (map bind-pair (sx:body-defs b)))
  (check-equal! "body-exprs" '(y z) (body-names b))
  (check-term! "formals" sx:formals? fixed)
  (check-equal! "formals-fixed" '(p q) (map node (sx:formals-fixed fixed)))
  (check-term! "no_rest" sx:no_rest? (sx:formals-rest fixed))
  (check-term! "rest" sx:rest? (sx:formals-rest with-rest))
  (check-equal! "rest-name" 'more (node (sx:rest-name r))))

;;; Quoted data


(let* ([sym (sx:make-q_symbol 'a)]
       [half (sx:make-q_number 1/2)]
       [flo (sx:make-q_number 1.5)]
       [str (sx:make-q_string "s")]
       [chr (sx:make-q_char #\c)]
       [bl (sx:make-q_bool #f)]
       [lst (sx:make-q_list (list (at 1 sym) (at 1 sym)))]
       [nil (sx:make-q_list '())]
       [pr (sx:make-q_pair (at 1 sym) (at 1 half))]
       [vec (sx:make-q_vector (list (at 1 flo)))])
  (check-term! "q_symbol" sx:q_symbol? sym)
  (check-equal! "q_symbol-value" 'a (sx:q_symbol-value sym))
  (check-term! "q_number 1/2" sx:q_number? half)
  (check-equal! "q_number-value 1/2" 1/2 (sx:q_number-value half))
  (check-term! "q_number 1.5" sx:q_number? flo)
  (check-equal! "q_number-value 1.5" 1.5 (sx:q_number-value flo))
  (check-term! "q_string" sx:q_string? str)
  (check-equal! "q_string-value" "s" (sx:q_string-value str))
  (check-term! "q_char" sx:q_char? chr)
  (check-equal! "q_char-value" #\c (sx:q_char-value chr))
  (check-term! "q_bool" sx:q_bool? bl)
  (check-equal! "q_bool-value" #f (sx:q_bool-value bl))
  (check-term! "q_list" sx:q_list? lst)
  (check-equal! "q_list-items" '(a a)
                (map (lambda (x) (sx:q_symbol-value (node x))) (sx:q_list-items lst)))
  (check-term! "q_list '()" sx:q_list? nil)
  (check-term! "q_pair" sx:q_pair? pr)
  (check-equal! "q_pair-car" 'a (sx:q_symbol-value (node (sx:q_pair-car pr))))
  (check-equal! "q_pair-cdr" 1/2 (sx:q_number-value (node (sx:q_pair-cdr pr))))
  (check-term! "q_vector" sx:q_vector? vec)
  (check-equal! "q_vector-items" '(1.5)
                (map (lambda (x) (sx:q_number-value (node x))) (sx:q_vector-items vec))))

;;; Quasiquote: `(f ,@xs . ,y) and an improper datum

(let* ([improper (sx:make-qq_datum '(a 1/2 . b))]
       [unq (sx:make-qq_unquote (ev 'y))]
       [elem (sx:make-qq_elem (at 1 (sx:make-qq_datum 'f)))]
       [splice (sx:make-qq_splice (ev 'xs))]
       [lst (sx:make-qq_list (list (at 1 elem) (at 1 splice)) (at 1 unq))])
  (check-term! "qq_datum improper" sx:qq_datum? improper)
  (check-equal! "qq_datum-value" '(a 1/2 . b) (sx:qq_datum-value improper))
  (check-term! "qq_unquote" sx:qq_unquote? unq)
  (check-equal! "qq_unquote-expr" 'y (var-name (sx:qq_unquote-expr unq)))
  (check-term! "qq_elem" sx:qq_elem? elem)
  (check-equal! "qq_elem-template" 'f
                (sx:qq_datum-value (node (sx:qq_elem-template elem))))
  (check-term! "qq_splice" sx:qq_splice? splice)
  (check-equal! "qq_splice-expr" 'xs (var-name (sx:qq_splice-expr splice)))
  (check-term! "qq_list" sx:qq_list? lst)
  (check-equal! "qq_list-items" 2 (length (sx:qq_list-items lst)))
  (check! "qq_list-tail" (sx:qq_unquote? (node (sx:qq_list-tail lst)))))

;;; Patterns

(let* ([v (at 1 (sx:make-p_var 'x))]
       [w (at 1 sx:p_wild)]
       [con (sx:make-p_con 'ast:leaf 'ast 'leaf (list v w))]
       [pc (sx:make-p_cons (at 1 (sx:make-p_pair v w)) (at 1 sx:p_nil))])
  (check-term! "p_var" sx:p_var? (node v))
  (check-equal! "p_var-name" 'x (sx:p_var-name (node v)))
  (check-term! "p_wild" sx:p_wild? (node w))
  (check-term! "p_con" sx:p_con? con)
  (check-equal! "p_con-name" 'ast:leaf (sx:p_con-name con))
  (check-equal! "p_con-module" 'ast (sx:p_con-module con))
  (check-equal! "p_con-con" 'leaf (sx:p_con-con con))
  (check-equal! "p_con-args" 2 (length (sx:p_con-args con)))
  (check-term! "p_cons" sx:p_cons? pc)
  (check-term! "p_pair" sx:p_pair? (node (sx:p_cons-head pc)))
  (let ([p (node (sx:p_cons-head pc))])
    (check-equal! "p_pair-fst" 'x (sx:p_var-name (node (sx:p_pair-fst p))))
    (check! "p_pair-snd" (sx:p_wild? (node (sx:p_pair-snd p)))))
  (check-term! "p_nil" sx:p_nil? (node (sx:p_cons-tail pc)))
  (check! "pat-type?" (sx:pat-type? sx:p_nil)))

;;; Clauses

(let* ([ct (sx:make-c_test (ev 'a) (body-of (list (ev 'b))))]
       [ca (sx:make-c_arrow (ev 'a) (ev 'f))]
       [kc (sx:make-case_clause (list (at 1 (sx:make-q_symbol 'k)))
                                (body-of (list (ev 'b))))]
       [mc (sx:make-match_clause (at 1 sx:p_wild) (body-of (list (ev 'b))))]
       [lc (sx:make-lambda_clause (no-rest 'p) (body-of (list (ev 'p))))]
       [vb (sx:make-values_bind (sx:make-formals '() (sx:make-rest (at 1 'vs))) (ev 'v))]
       [pb (sx:make-param_bind (ev 'current-x) (ev 'x))]
       [el (sx:make-else_clause (body-of (list (ev 'e))))])
  (check-term! "c_test" sx:c_test? ct)
  (check-equal! "c_test-test" 'a (var-name (sx:c_test-test ct)))
  (check-equal! "c_test-body" '(b) (body-names (sx:c_test-body ct)))
  (check-term! "c_arrow" sx:c_arrow? ca)
  (check-equal! "c_arrow-test" 'a (var-name (sx:c_arrow-test ca)))
  (check-equal! "c_arrow-receiver" 'f (var-name (sx:c_arrow-receiver ca)))
  (check-term! "case_clause" sx:case_clause? kc)
  (check-equal! "case_clause-keys" '(k)
                (map (lambda (k) (sx:q_symbol-value (node k))) (sx:case_clause-keys kc)))
  (check-equal! "case_clause-body" '(b) (body-names (sx:case_clause-body kc)))
  (check-term! "match_clause" sx:match_clause? mc)
  (check! "match_clause-pattern" (sx:p_wild? (node (sx:match_clause-pattern mc))))
  (check-equal! "match_clause-body" '(b) (body-names (sx:match_clause-body mc)))
  (check-term! "lambda_clause" sx:lambda_clause? lc)
  (check-equal! "lambda_clause-formals" '(p)
                (map node (sx:formals-fixed (sx:lambda_clause-formals lc))))
  (check-equal! "lambda_clause-body" '(p) (body-names (sx:lambda_clause-body lc)))
  (check-term! "values_bind" sx:values_bind? vb)
  (check-equal! "values_bind rest" 'vs
                (node (sx:rest-name (sx:formals-rest (sx:values_bind-formals vb)))))
  (check-equal! "values_bind-value" 'v (var-name (sx:values_bind-value vb)))
  (check-term! "param_bind" sx:param_bind? pb)
  (check-equal! "param_bind-param" 'current-x (var-name (sx:param_bind-param pb)))
  (check-equal! "param_bind-value" 'x (var-name (sx:param_bind-value pb)))
  (check-term! "else_clause" sx:else_clause? el)
  (check-equal! "else_clause-body" '(e) (body-names (sx:else_clause-body el)))
  (check-term! "no_else" sx:no_else? sx:no_else)
  (check! "else_clause-type?" (sx:else_clause-type? sx:no_else)))

;;; Expressions

(define b1 (body-of (list (ev 'r))))

(define binds (list (bind 'a (ev 'x))))

(define vbinds (list (at 1 (sx:make-values_bind (no-rest 'a 'b) (ev 'v)))))

(let ([e (sx:make-e_var 'x a-ref)])
  (check-term! "e_var" sx:e_var? e)
  (check-equal! "e_var-name" 'x (sx:e_var-name e))
  (check-equal! "e_var-ref" 1
                (sx:loc-line (sx:ref_local-binder (sx:e_var-ref e)))))

(let ([r (sx:make-ref_global (sx:make-o_library '(t)) 'f)])
  (check-term! "ref_global" sx:ref_global? r)
  (check-equal! "ref_global-origin" '(t)
                (sx:o_library-name (sx:ref_global-origin r)))
  (check-equal! "ref_global-name" 'f (sx:ref_global-name r))
  (check! "ref-type?" (sx:ref-type? r))
  (check-term! "ref_local" sx:ref_local? a-ref))

(let ([e (sx:make-e_quote (at 1 (sx:make-q_number 1/2)))])
  (check-term! "e_quote" sx:e_quote? e)
  (check-equal! "e_quote-data" 1/2 (sx:q_number-value (node (sx:e_quote-data e)))))

(let ([e (sx:make-e_quasiquote (at 1 (sx:make-qq_datum '(a . b))))])
  (check-term! "e_quasiquote" sx:e_quasiquote? e)
  (check-equal! "e_quasiquote-template" '(a . b)
                (sx:qq_datum-value (node (sx:e_quasiquote-template e)))))

(let ([e (sx:make-e_call (ev 'f) (list (ev 'x) (ev 'y)))])
  (check-term! "e_call" sx:e_call? e)
  (check-equal! "e_call-fn" 'f (var-name (sx:e_call-fn e)))
  (check-equal! "e_call-args" '(x y) (map var-name (sx:e_call-args e))))

(let ([e (sx:make-e_lambda (no-rest 'x) b1)])
  (check-term! "e_lambda" sx:e_lambda? e)
  (check-equal! "e_lambda-formals" '(x)
                (map node (sx:formals-fixed (sx:e_lambda-formals e))))
  (check-equal! "e_lambda-body" '(r) (body-names (sx:e_lambda-body e))))

(let ([e (sx:make-e_case_lambda
          (list (at 1 (sx:make-lambda_clause (no-rest) b1))
                (at 2 (sx:make-lambda_clause (no-rest 'x) b1))))])
  (check-term! "e_case_lambda" sx:e_case_lambda? e)
  (check-equal! "e_case_lambda-clauses" '(1 2) (map line (sx:e_case_lambda-clauses e))))

(let ([e (sx:make-e_let binds b1)])
  (check-term! "e_let" sx:e_let? e)
  (check-equal! "e_let-binds" '((a . x)) (map bind-pair (sx:e_let-binds e)))
  (check-equal! "e_let-body" '(r) (body-names (sx:e_let-body e))))

(let ([e (sx:make-e_let_star binds b1)])
  (check-term! "e_let_star" sx:e_let_star? e)
  (check-equal! "e_let_star-binds" '((a . x)) (map bind-pair (sx:e_let_star-binds e)))
  (check-equal! "e_let_star-body" '(r) (body-names (sx:e_let_star-body e))))

(let ([e (sx:make-e_letrec binds b1)])
  (check-term! "e_letrec" sx:e_letrec? e)
  (check-equal! "e_letrec-binds" '((a . x)) (map bind-pair (sx:e_letrec-binds e)))
  (check-equal! "e_letrec-body" '(r) (body-names (sx:e_letrec-body e))))

(let ([e (sx:make-e_named_let (at 1 'loop) binds b1)])
  (check-term! "e_named_let" sx:e_named_let? e)
  (check-equal! "e_named_let-name" 'loop (node (sx:e_named_let-name e)))
  (check-equal! "e_named_let-binds" '((a . x)) (map bind-pair (sx:e_named_let-binds e)))
  (check-equal! "e_named_let-body" '(r) (body-names (sx:e_named_let-body e))))

(let ([e (sx:make-e_let_values vbinds b1)])
  (check-term! "e_let_values" sx:e_let_values? e)
  (let ([vb (node (car (sx:e_let_values-binds e)))])
    (check-equal! "e_let_values-binds" '(a b)
                  (map node (sx:formals-fixed (sx:values_bind-formals vb)))))
  (check-equal! "e_let_values-body" '(r) (body-names (sx:e_let_values-body e))))

(let ([e (sx:make-e_let_star_values vbinds b1)])
  (check-term! "e_let_star_values" sx:e_let_star_values? e)
  (check-equal! "e_let_star_values-binds" 1 (length (sx:e_let_star_values-binds e)))
  (check-equal! "e_let_star_values-body" '(r) (body-names (sx:e_let_star_values-body e))))

(let ([e (sx:make-e_begin (list (ev 'x) (ev 'y)))])
  (check-term! "e_begin" sx:e_begin? e)
  (check-equal! "e_begin-exprs" '(x y) (map var-name (sx:e_begin-exprs e))))

(let ([e (sx:make-e_if (ev 'c) (ev 't) (ev 'f))])
  (check-term! "e_if" sx:e_if? e)
  (check-equal! "e_if fields" '(c t f)
                (map var-name (list (sx:e_if-test e) (sx:e_if-then e) (sx:e_if-else e)))))

(let ([e (sx:make-e_cond (list (at 1 (sx:make-c_arrow (ev 'a) (ev 'f)))) (at 2 b1))])
  (check-term! "e_cond" sx:e_cond? e)
  (check! "e_cond-clauses" (sx:c_arrow? (node (car (sx:e_cond-clauses e)))))
  (check-equal! "e_cond-else" '(r) (body-names (node (sx:e_cond-else e))))
  (check-equal! "e_cond-else has a loc" 2 (line (sx:e_cond-else e))))

(define char-clause
  (at 1 (sx:make-case_clause (list (at 1 (sx:make-q_char #\a))) b1)))

(let ([e (sx:make-e_case (ev 'k) (list char-clause) (at 3 b1))])
  (check-term! "e_case" sx:e_case? e)
  (check-equal! "e_case-key" 'k (var-name (sx:e_case-key e)))
  (check-equal! "e_case-clauses" 1 (length (sx:e_case-clauses e)))
  (check-equal! "e_case-else" '(r) (body-names (node (sx:e_case-else e))))
  (check-equal! "e_case-else has a loc" 3 (line (sx:e_case-else e))))

(let ([e (sx:make-e_when (ev 'c) b1)])
  (check-term! "e_when" sx:e_when? e)
  (check-equal! "e_when-test" 'c (var-name (sx:e_when-test e)))
  (check-equal! "e_when-body" '(r) (body-names (sx:e_when-body e))))

(let ([e (sx:make-e_unless (ev 'c) b1)])
  (check-term! "e_unless" sx:e_unless? e)
  (check-equal! "e_unless-test" 'c (var-name (sx:e_unless-test e)))
  (check-equal! "e_unless-body" '(r) (body-names (sx:e_unless-body e))))

(let ([e (sx:make-e_and (list (ev 'x) (ev 'y)))])
  (check-term! "e_and" sx:e_and? e)
  (check-equal! "e_and-args" '(x y) (map var-name (sx:e_and-args e))))

(let ([e (sx:make-e_or '())])
  (check-term! "e_or" sx:e_or? e)
  (check-equal! "e_or-args" '() (sx:e_or-args e)))

(let ([e (sx:make-e_set (at 1 'x) a-ref (ev 'y))])
  (check-term! "e_set" sx:e_set? e)
  (check-equal! "e_set-name" 'x (node (sx:e_set-name e)))
  (check! "e_set-ref" (sx:ref_local? (sx:e_set-ref e)))
  (check-equal! "e_set-value" 'y (var-name (sx:e_set-value e))))

(let ([e (sx:make-e_assert (ev 'x))])
  (check-term! "e_assert" sx:e_assert? e)
  (check-equal! "e_assert-test" 'x (var-name (sx:e_assert-test e))))

(let ([e (sx:make-e_guard (at 1 'c)
                          (list (at 1 (sx:make-c_test (ev 'a) b1)))
                          (at 2 sx:no_else)
                          b1)])
  (check-term! "e_guard" sx:e_guard? e)
  (check-equal! "e_guard-var" 'c (node (sx:e_guard-var e)))
  (check-equal! "e_guard-clauses" 1 (length (sx:e_guard-clauses e)))
  (check! "e_guard-else" (sx:no_else? (node (sx:e_guard-else e))))
  (check-equal! "e_guard-else has a loc" 2 (line (sx:e_guard-else e)))
  (check-equal! "e_guard-body" '(r) (body-names (sx:e_guard-body e))))

(let ([e (sx:make-e_parameterize (list (at 1 (sx:make-param_bind (ev 'p) (ev 'v)))) b1)])
  (check-term! "e_parameterize" sx:e_parameterize? e)
  (check-equal! "e_parameterize-binds" 'p
                (var-name (sx:param_bind-param (node (car (sx:e_parameterize-binds e))))))
  (check-equal! "e_parameterize-body" '(r) (body-names (sx:e_parameterize-body e))))

(let ([e (sx:make-e_match (ev 't)
                          (list (at 1 (sx:make-match_clause (at 1 sx:p_nil) b1)))
                          (at 4 (sx:make-else_clause b1)))])
  (check-term! "e_match" sx:e_match? e)
  (check-equal! "e_match-subject" 't (var-name (sx:e_match-subject e)))
  (check-equal! "e_match-clauses" '(r)
                (body-names (sx:match_clause-body (node (car (sx:e_match-clauses e))))))
  (check-equal! "e_match-else" '(r)
                (body-names (sx:else_clause-body (node (sx:e_match-else e)))))
  (check-equal! "e_match-else has a loc" 4 (line (sx:e_match-else e))))

(check! "expr-type? on an expr" (sx:expr-type? (sx:make-e_var 'x a-ref)))
(check! "expr-type? on a loc" (not (sx:expr-type? (loc 1))))
(check! "e_if? on another expr" (not (sx:e_if? (sx:make-e_var 'x a-ref))))

;;; check_diag

(let ([d (diag:make-diag diag:error (loc 4) diag:bad_form "bad if"
                         (list (diag:make-note (loc 9) "first here")))])
  (check-term! "diag" diag:diag? d)
  (check! "diag-severity" (diag:error? (diag:diag-severity d)))
  (check! "diag-code" (diag:bad_form? (diag:diag-code d)))
  (check-equal! "diag-message" "bad if" (diag:diag-message d))
  (check-equal! "diag-loc" 4 (sx:loc-line (diag:diag-loc d)))
  (let ([n (car (diag:diag-details d))])
    (check-equal! "note-loc" 9 (sx:loc-line (diag:note-loc n)))
    (check-equal! "note-message" "first here" (diag:note-message n))))
