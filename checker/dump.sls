;;; The sx AST as an s-expression and as text, for --dump-ast and the
;;; goldens.
(library (checker dump)
  (export library->datum datum->text)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (prefix (ychr ground-types sx) sx:))

  #| Note [Dump format]

  A constructor is (C FIELD ...), in the order of sx.chr, and a
  constructor with no arguments is the bare symbol C. A list is a list. An at(N) is
  (at LINE COL NODE): the file is the library's, so it is left out.
  The loc of a ref_local is (loc LINE COL). A qq_datum holds the datum
  itself.
  |#

  ;; The library lib as a datum. See Note [Dump format].
  (define (library->datum lib)
    (match lib
      [(sx:library file name exports imports body)
       `(library ,file
                 ,(at->datum symbols->datum name)
                 ,(ats->datum symbol->datum exports)
                 ,(ats->datum import-set->datum imports)
                 ,(ats->datum top->datum body))]))

  ;;; Helpers

  ;; A bare `,s would default to a datum (spec §2.3, unquote), so the
  ;; round trip is there to make s a symbol.
  (define (symbol->datum s)
    `,(string->symbol (symbol->string s)))

  (define (symbols->datum xs)
    `(,@(map symbol->datum xs)))

  (define (loc->datum l)
    (match l
      [(sx:loc _ line col) `(loc ,line ,col)]))

  ;; The at a, its node shown with f.
  (define (at->datum f a)
    (match a
      [(sx:at (sx:loc _ line col) node) `(at ,line ,col ,(f node))]))

  ;; A list of ats, their nodes shown with f.
  (define (ats->datum f xs)
    `(,@(map (lambda (a) (at->datum f a)) xs)))

  (define (expr-at a) (at->datum expr->datum a))

  (define (exprs-at xs) (ats->datum expr->datum xs))

  (define (name-at a) (at->datum symbol->datum a))

  ;;; Libraries and the top level

  (define (import-set->datum i)
    (match i
      [(sx:i_library name) `(i_library ,(symbols->datum name))]
      [(sx:i_only s names)
       `(i_only ,(at->datum import-set->datum s) ,(ats->datum symbol->datum names))]
      [(sx:i_except s names)
       `(i_except ,(at->datum import-set->datum s) ,(ats->datum symbol->datum names))]
      [(sx:i_prefix s p) `(i_prefix ,(at->datum import-set->datum s) ,p)]
      [(sx:i_rename s renames)
       `(i_rename ,(at->datum import-set->datum s)
                  ,(ats->datum renaming->datum renames))]))

  (define (renaming->datum r)
    (match r
      [(sx:renaming from to) `(renaming ,from ,to)]))

  (define (origin->datum o)
    (match o
      [(sx:o_primitive) `o_primitive]
      [(sx:o_std) `o_std]
      [(sx:o_match) `o_match]
      [(sx:o_library name) `(o_library ,(symbols->datum name))]
      [(sx:o_schema m) `(o_schema ,m)]))

  (define (top->datum t)
    (match t
      [(sx:top_define b) `(top_define ,(bind->datum b))]
      [(sx:top_record r) `(top_record ,(record-def->datum r))]
      [(sx:top_expr e) `(top_expr ,(expr->datum e))]))

  (define (bind->datum b)
    (match b
      [(sx:bind name value) `(bind ,(name-at name) ,(expr-at value))]))

  (define (record-def->datum r)
    (match r
      [(sx:record_def name ctor pred fs)
       `(record_def ,(name-at name) ,ctor ,pred ,(ats->datum rec-field->datum fs))]))

  (define (rec-field->datum f)
    (match f
      [(sx:rec_field name accessor mutator)
       `(rec_field ,name ,accessor ,(mutator->datum mutator))]))

  (define (mutator->datum m)
    (match m
      [(sx:immutable) `immutable]
      [(sx:mutable name) `(mutable ,name)]))

  ;;; Bodies, formals and refs

  (define (body->datum b)
    (match b
      [(sx:body defs exprs) `(body ,(ats->datum bind->datum defs) ,(exprs-at exprs))]))

  (define (formals->datum f)
    (match f
      [(sx:formals fixed r)
       `(formals ,(ats->datum symbol->datum fixed) ,(rest->datum r))]))

  (define (rest->datum r)
    (match r
      [(sx:no_rest) `no_rest]
      [(sx:rest name) `(rest ,(name-at name))]))

  (define (ref->datum r)
    (match r
      [(sx:ref_local binder) `(ref_local ,(loc->datum binder))]
      [(sx:ref_global o name) `(ref_global ,(origin->datum o) ,name)]))

  ;;; Expressions

  (define (expr->datum e)
    (match e
      [(sx:e_var name r) `(e_var ,name ,(ref->datum r))]
      [(sx:e_quote q) `(e_quote ,(at->datum quoted->datum q))]
      [(sx:e_quasiquote t) `(e_quasiquote ,(at->datum qq->datum t))]
      [(sx:e_call fn args) `(e_call ,(expr-at fn) ,(exprs-at args))]
      [(sx:e_lambda f b) `(e_lambda ,(formals->datum f) ,(body->datum b))]
      [(sx:e_case_lambda cs) `(e_case_lambda ,(ats->datum lambda-clause->datum cs))]
      [(sx:e_let bs b) `(e_let ,(ats->datum bind->datum bs) ,(body->datum b))]
      [(sx:e_let_star bs b) `(e_let_star ,(ats->datum bind->datum bs) ,(body->datum b))]
      [(sx:e_letrec bs b) `(e_letrec ,(ats->datum bind->datum bs) ,(body->datum b))]
      [(sx:e_named_let name bs b)
       `(e_named_let ,(name-at name) ,(ats->datum bind->datum bs) ,(body->datum b))]
      [(sx:e_let_values bs b)
       `(e_let_values ,(ats->datum values-bind->datum bs) ,(body->datum b))]
      [(sx:e_let_star_values bs b)
       `(e_let_star_values ,(ats->datum values-bind->datum bs) ,(body->datum b))]
      [(sx:e_begin es) `(e_begin ,(exprs-at es))]
      [(sx:e_if test then-e else-e)
       `(e_if ,(expr-at test) ,(expr-at then-e) ,(expr-at else-e))]
      [(sx:e_cond cs else-b)
       `(e_cond ,(ats->datum cond-clause->datum cs) ,(at->datum body->datum else-b))]
      [(sx:e_case key cs else-b)
       `(e_case ,(expr-at key) ,(ats->datum case-clause->datum cs)
                ,(at->datum body->datum else-b))]
      [(sx:e_when test b) `(e_when ,(expr-at test) ,(body->datum b))]
      [(sx:e_unless test b) `(e_unless ,(expr-at test) ,(body->datum b))]
      [(sx:e_and args) `(e_and ,(exprs-at args))]
      [(sx:e_or args) `(e_or ,(exprs-at args))]
      [(sx:e_set name r value) `(e_set ,(name-at name) ,(ref->datum r) ,(expr-at value))]
      [(sx:e_assert test) `(e_assert ,(expr-at test))]
      [(sx:e_guard var cs else-c b)
       `(e_guard ,(name-at var) ,(ats->datum cond-clause->datum cs)
                 ,(at->datum else-clause->datum else-c) ,(body->datum b))]
      [(sx:e_parameterize bs b)
       `(e_parameterize ,(ats->datum param-bind->datum bs) ,(body->datum b))]
      [(sx:e_match subject cs else-c)
       `(e_match ,(expr-at subject) ,(ats->datum match-clause->datum cs)
                 ,(at->datum else-clause->datum else-c))]))

  (define (lambda-clause->datum c)
    (match c
      [(sx:lambda_clause f b) `(lambda_clause ,(formals->datum f) ,(body->datum b))]))

  (define (values-bind->datum v)
    (match v
      [(sx:values_bind f value) `(values_bind ,(formals->datum f) ,(expr-at value))]))

  (define (param-bind->datum p)
    (match p
      [(sx:param_bind param value) `(param_bind ,(expr-at param) ,(expr-at value))]))

  (define (cond-clause->datum c)
    (match c
      [(sx:c_test test b) `(c_test ,(expr-at test) ,(body->datum b))]
      [(sx:c_arrow test receiver) `(c_arrow ,(expr-at test) ,(expr-at receiver))]))

  (define (case-clause->datum c)
    (match c
      [(sx:case_clause keys b)
       `(case_clause ,(ats->datum quoted->datum keys) ,(body->datum b))]))

  (define (else-clause->datum c)
    (match c
      [(sx:no_else) `no_else]
      [(sx:else_clause b) `(else_clause ,(body->datum b))]))

  (define (match-clause->datum c)
    (match c
      [(sx:match_clause p b) `(match_clause ,(at->datum pat->datum p) ,(body->datum b))]))

  ;;; Patterns and data

  (define (pat->datum p)
    (match p
      [(sx:p_con name m con args)
       `(p_con ,name ,m ,con ,(ats->datum pat->datum args))]
      [(sx:p_nil) `p_nil]
      [(sx:p_cons head tail)
       `(p_cons ,(at->datum pat->datum head) ,(at->datum pat->datum tail))]
      [(sx:p_pair a b) `(p_pair ,(at->datum pat->datum a) ,(at->datum pat->datum b))]
      [(sx:p_var name) `(p_var ,name)]
      [(sx:p_wild) `p_wild]))

  (define (quoted->datum q)
    (match q
      [(sx:q_symbol v) `(q_symbol ,v)]
      [(sx:q_number v) `(q_number ,v)]
      [(sx:q_string v) `(q_string ,v)]
      [(sx:q_char v) `(q_char ,v)]
      [(sx:q_bool v) `(q_bool ,v)]
      [(sx:q_list items) `(q_list ,(ats->datum quoted->datum items))]
      [(sx:q_pair a d)
       `(q_pair ,(at->datum quoted->datum a) ,(at->datum quoted->datum d))]
      [(sx:q_vector items) `(q_vector ,(ats->datum quoted->datum items))]))

  (define (qq->datum t)
    (match t
      [(sx:qq_datum v) `(qq_datum ,v)]
      [(sx:qq_unquote e) `(qq_unquote ,(expr-at e))]
      [(sx:qq_list items tail)
       `(qq_list ,(ats->datum qq-item->datum items) ,(at->datum qq->datum tail))]))

  (define (qq-item->datum i)
    (match i
      [(sx:qq_elem t) `(qq_elem ,(at->datum qq->datum t))]
      [(sx:qq_splice e) `(qq_splice ,(expr-at e))]))

  ;;; Text

  ;; The datum d as text, one line per node that doesn't fit. A list
  ;; that fits in 90 columns is one line. Else its leading atoms stay
  ;; on the first line and each other item gets its own line, 2 columns
  ;; in. A list with no leading atom has its items under the first one.
  (define (datum->text d)
    (call-with-string-output-port
     (lambda (port)
       (write-datum! d 0 port)
       (newline port))))

  (define (write-datum! d indent port)
    (let ([flat (format "~s" d)]
          [items (datum-items d)])
      (cond
        [(not items) (display flat port)]
        [(or (null? items) (<= (+ indent (string-length flat)) 90))
         (display flat port)]
        [else
         (let-values ([(atoms more) (split-atoms items)])
           (let ([inner (if (null? atoms) (+ indent 1) (+ indent 2))])
             (display "(" port)
             (display (atoms->string atoms) port)
             (let loop ([xs more] [first? (null? atoms)])
               (match xs
                 [() (void)]
                 [(cons x others)
                  (unless first?
                    (newline port)
                    (display (make-string inner #\space) port))
                  (write-datum! x inner port)
                  (loop others #f)]))
             (display ")" port)))])))

  ;; The items of d when it is a proper list, or none.
  (define (datum-items d)
    (if (datum-null? d)
        (some '())
        (let ([p (datum-pair d)])
          (if p
              (let ([more (datum-items (snd p))])
                (if more (some (cons (fst p) more)) none))
              none))))

  ;; The items before the first pair, and the others.
  (define (split-atoms items)
    (let loop ([xs items] [atoms '()])
      (match xs
        [() (values (reverse atoms) '())]
        [(cons x others)
         (if (some? (datum-pair x))
             (values (reverse atoms) xs)
             (loop others (cons x atoms)))])))

  ;; The atoms, written and joined with spaces.
  (define (atoms->string atoms)
    (call-with-string-output-port
     (lambda (port)
       (match atoms
         [() (void)]
         [(cons a others)
          (write a port)
          (for-each (lambda (x) (display " " port) (write x port)) others)])))))
