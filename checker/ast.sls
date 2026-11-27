;;; From syn to sx: the body of a checked library, with every name
;;; resolved.
(library (checker ast)
  (export
    ;; From syn to sx
    header->library
    ;; Helpers on sx, shared with (checker scc)
    own-origin? record-names)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (checker scope)
          (checker keywords)
          (checker util)
          (only (checker sigs) special-kinds)
          (prefix (ychr ground-types sx) sx:)
          (prefix (ychr ground-types syn) syn:)
          (prefix (ychr ground-types scope) scope:)
          (prefix (ychr ground-types check_diag) diag:))

  #| Note [Forms by binding]

  A form is known by what its head is bound to, not by its spelling,
  as in Chez. A name is looked up in the local env, then in the
  library's own top-level names, then in the scope of the imports.
  So with (rename (rnrs) (if iff)), iff is the if form and if is
  unbound, and a local named when makes (when 1 2) a call.

  What a name stands for (name_kind in syn.chr):
  - a form of the subset (subset-forms; the case of (rnrs) is case,
    and match from (vhc match));
  - an aux keyword (aux-names): misplaced on its own;
  - another keyword: of Chez (do, delay, define-syntax, ...) or of a
    trusted library (compound3 of (ychr runtime)). It is an
    unknown_form. The lists are data, see (checker keywords);
  - anything else is a value. A list headed by a value is a call.

  An unbound name gets one diag per name, the first time, to keep a
  missing import from giving a diag per use.
  |#

  #| Note [Names that can't be bound]

  Spec §2.3. A binder (a parameter, a let or define name, the guard
  variable, a pattern variable) can't be named like a form, an aux
  keyword, a constructor in scope, or a primitive the checker has its
  own rule for (special-names). This is by binding too, in the scope
  where the binder is: under (prefix (rnrs) r:), if is a fine name.

  A bad binder gets syntax_name_bound, but it is still bound. So
  (define (f when) (when 1 2)) gives one diag, and the body is a call.

  Nor can a binder be named C? for a constructor C in scope: a match
  inside it would take it as the test of C (see (vhc match)).

  The list is narrow on purpose: other keywords (do, module, datum,
  prefix, ...) are fine as names.
  |#

  #| Note [Where case-lambda goes]

  Spec §2.3: rest types and argument counts belong to names. So a
  case-lambda, or a lambda with a rest parameter, may only be the value
  of a define, or of a let, let* or letrec binding.
  parse-bound-value! is the parser for those places. parse-expr! is
  the one for every other place: it parses the same way, then rejects
  those two.
  |#

  #| Note [AST diags]

  A parser that hits a problem reports it and returns none. A parent
  with a part that is none returns none too, with no diag of its own.
  Most forms parse all their parts anyway, so one pass reports as much
  as it can. Some stop at the first problem: the first bad binding
  ends its binding list, and bad formals or bindings skip the body.
  Every function that reports ends in !.

  A body is parsed in two passes: first the names of its defines
  (they are all in scope in the whole body, as letrec*), then the
  parts. The library's top level is the same.
  |#

  #| Note [Records]

  A define-record-type makes top-level names, so it is parsed in the
  first pass. Its bad clauses and fields are reported and left out, so
  its other names are still bound. The library is none anyway, as
  there is a diag.
  |#

  #| Note [Record clauses]

  A define-record-type takes fields, sealed, nongenerative and parent,
  once each. nongenerative changes nothing for scope or types: its UID
  is not a binder.

  parent is only allowed in an untyped check (--no-types): the types
  have no subtyping. The runtime needs it for its thunk records. NAME
  must be a record of this library, defined above: records are parsed
  in the first pass in source order, so types holds only the records
  above. A parent from another library is not supported. The parent's
  fields are not checked: an untyped check counts no arguments of a
  record's maker.
  |#

  #| Note [Quasiquote]

  Each template has one sx form: a part with no unquote in it is a
  qq_datum. The reader turns (a . ,x) into
  (a unquote x), so an unquote after the head of a list is the tail.
  unquote, unquote-splicing and quasiquote are found by binding. quote
  is not special: `(quote ,s) is a list with an unquote in it. Errors
  (spec §2.3): a nested quasiquote, any vector, ,@ after a dot or as
  the whole template.
  |#

  ;; What the parsers share. self: the library name. sc: its scope.
  ;; tops: own top-level value name to its loc. types: record name to
  ;; its loc. records: define-record-type syn to its record. made: the
  ;; value names records make, as a set. clashes: names defined here
  ;; that are also imported (an error). keywords: the Chez keywords, as
  ;; a set. unbound: names already reported as unbound. untyped?: #t in
  ;; an untyped check (--no-types). diags: the diags so far, last first.
  (define-record-type ctx
    (fields self sc tops types records made clashes keywords unbound untyped?
            (mutable diags))
    (sealed #t))

  ;; A binding of a let form. For let, let*, letrec and named let,
  ;; formals is the one name, with no rest. loc is that of the whole
  ;; binding.
  (define-record-type binding
    (fields loc formals init)
    (sealed #t))

  ;; A [LEFT RIGHT] clause, not checked further yet.
  (define-record-type clause
    (fields loc left right)
    (sealed #t))

  ;; The sx library of h, a checked library with the scope sc. Returns
  ;; the library, or none when there is an error, and the diags in the
  ;; order found. untyped? is #t in an untyped check (--no-types): see
  ;; Note [Record clauses]. See Note [AST diags].
  (define (header->library h sc untyped?)
    (let ([ctx (make-ctx (sx:at-node (scope:header-name h)) sc (make-eq-hashtable)
                         (make-eq-hashtable) (make-eq-hashtable) (make-eq-hashtable)
                         (make-eq-hashtable) (keyword-table) (make-eq-hashtable) untyped?
                         '())]
          [forms (scope:header-body h)])
      (collect-tops! ctx forms)
      (let ([body (parse-each! (lambda (s) (parse-top! ctx s)) forms)])
        (check-exports! ctx (scope:header-exports h))
        (let ([diags (reverse (ctx-diags ctx))])
          (values (if (and body (null? diags))
                      (some (sx:make-library (scope:header-file h) (scope:header-name h)
                                             (scope:header-exports h)
                                             (scope:header-imports h) body))
                      none)
                  diags)))))

  (define (keyword-table)
    (let ([t (make-eq-hashtable)])
      (for-each (lambda (k) (hashtable-set! t k #t)) chez-keywords)
      t))

  ;;; Diags

  (define (report! ctx d)
    (ctx-diags-set! ctx (cons d (ctx-diags ctx))))

  ;; Reports an error with no notes.
  (define (report-error! ctx loc code message)
    (report! ctx (diag:make-diag diag:error loc code message '())))

  ;; Reports an error with one note, at note-loc.
  (define (report-with-note! ctx loc code message note-loc note)
    (report! ctx (diag:make-diag diag:error loc code message
                                 (list (diag:make-note note-loc note)))))

  ;; Reports an error. Returns none, for the parser that hit it.
  (define (bad! ctx loc code message)
    (report-error! ctx loc code message)
    none)

  ;; A bad_form with message. Returns none.
  (define (bad-form! ctx loc message)
    (bad! ctx loc diag:bad_form message))

  ;; Reports name as unbound, once per name. A record name is not
  ;; a value. Returns none.
  (define (unbound! ctx loc name)
    (cond
      [(hashtable-contains? (ctx-types ctx) name)
       (bad-form! ctx loc (format "~s is a record name, not a value" name))]
      [else
       (unless (hashtable-contains? (ctx-unbound ctx) name)
         (hashtable-set! (ctx-unbound ctx) name #t)
         (report-error! ctx loc diag:unbound_name (unbound-message ctx name)))
       none]))

  ;; Why name is unbound. A constructor is only for patterns: say so.
  (define (unbound-message ctx name)
    (let ([c (scope-con (ctx-sc ctx) name)])
      (if c
          (format "~s is a constructor: use a pattern or ~s" name
                  (maker-name (ctx-sc ctx) name c))
          (format "~s is not bound" name))))

  ;; The maker of the constructor c of sc, spelled name in the source:
  ;; p:circle gives p:make-circle. The maker's name is the schema's.
  (define (maker-name sc name c)
    (string->symbol (string-append (name-prefix name (scope-con-head sc c))
                                   (symbol->string (scope-con-make sc c)))))

  ;; Reports name as a keyword out of the subset. Returns none.
  (define (unknown! ctx loc name)
    (bad! ctx loc diag:unknown_form (format "~s is not in the checked subset" name)))

  (define rest-message
    (string-append "a case-lambda (or a lambda with a rest parameter) must be the value"
                   " of a define, let, let* or letrec binding"))

  (define (not-a-value-message name)
    (format "~s is syntax, not a value" name))

  (define (not-a-variable-message name)
    (format "~s is syntax, not a variable" name))

  (define define-usage
    "expected (define NAME EXPR) or (define (NAME PARAM ...) BODY ...)")
  (define lambda-usage "expected (lambda FORMALS BODY ...)")
  (define case-lambda-usage "expected (case-lambda [FORMALS BODY ...] ...)")
  (define formals-usage "expected the parameters: (NAME ...), (NAME ... . NAME) or NAME")
  (define let-usage "expected (let ([NAME EXPR] ...) BODY ...)")
  (define named-let-usage "expected (let NAME ([NAME EXPR] ...) BODY ...)")
  (define let*-usage "expected (let* ([NAME EXPR] ...) BODY ...)")
  (define letrec-usage "expected (letrec ([NAME EXPR] ...) BODY ...)")
  (define let-values-usage "expected (let-values ([FORMALS EXPR] ...) BODY ...)")
  (define parameterize-usage "expected (parameterize ([PARAM EXPR] ...) BODY ...)")
  (define set-usage "expected (set! NAME EXPR)")
  (define case-usage "expected (case EXPR [(KEY ...) EXPR ...] ... [else EXPR ...])")
  (define guard-usage "expected (guard (NAME CLAUSE ...) BODY ...)")

  ;;; syn helpers

  (define (at loc node) (sx:make-at loc node))

  ;; s as an at(symbol) when it is a symbol, or none.
  (define (syn-name s)
    (let ([name (syn-symbol s)])
      (if name (some (at (syn:syn-loc s) name)) none)))

  ;; The items of s, or () when s is not a proper list.
  (define (items-or-nil s)
    (or (syn-items s) '()))

  ;; The items of s after its head, or ().
  (define (items-after-head s)
    (match (items-or-nil s)
      [() '()]
      [(cons _ more) more]))

  ;; Calls f on each of xs, in order. The results, or none when one is
  ;; none. f is called on all of them anyway, for the diags.
  (define (parse-each! f xs)
    (let loop ([xs xs] [acc '()] [ok? #t])
      (match xs
        [() (if ok? (some (reverse acc)) none)]
        [(cons x more)
         (cond
           [(f x) => (lambda (r) (loop more (cons r acc) ok?))]
           [else (loop more acc #f)])])))

  ;; Each of the syns xs, parsed with parse in env.
  (define (parse-inits! parse ctx env xs)
    (parse-each! (lambda (s) (parse ctx env s)) xs))

  ;; Each of xs as an expression.
  (define (parse-exprs! ctx env xs)
    (parse-inits! parse-expr! ctx env xs))

  ;;; Names

  ;; The forms of the subset, by their (chezscheme) names.
  (define subset-forms
    '(define lambda case-lambda let let* letrec let-values let*-values begin if cond
      case when unless and or set! quote quasiquote assert guard parameterize
      define-record-type))

  ;; The keywords that are only part of a form.
  (define aux-names
    '(else => _ unquote unquote-splicing fields mutable immutable sealed))

  ;; The primitives the checker has its own rule for.
  (define special-names
    (map fst special-kinds))

  ;; What name refers to in env, or none. See Note [Forms by binding].
  (define (resolve ctx env name)
    (let ([local (assq name env)])
      (cond
        [local (some (sx:make-ref_local (snd local)))]
        [(hashtable-contains? (ctx-tops ctx) name)
         (some (sx:make-ref_global (sx:make-o_library (ctx-self ctx)) name))]
        [else
         (let ([b (scope-ref (ctx-sc ctx) name)])
           (if b
               (some (sx:make-ref_global (scope:binding-origin b) (scope:binding-name b)))
               none))])))

  ;; What name stands for in env.
  (define (name-kind ctx env name)
    (let ([r (resolve ctx env name)])
      (if r (ref-kind ctx r) syn:n_unbound)))

  (define (ref-kind ctx r)
    (match r
      [(sx:ref_local _) (syn:make-n_value r)]
      [(sx:ref_global origin name)
       (match origin
         [(sx:o_primitive) (primitive-kind ctx r name)]
         [(sx:o_match)
          (if (eq? name 'match) (syn:make-n_form 'match) (syn:make-n_value r))]
         [(sx:o_library lib)
          (if (trusted-keyword? lib name) syn:n_keyword (syn:make-n_value r))]
         [(sx:o_std) (syn:make-n_value r)]
         [(sx:o_schema _) (syn:make-n_value r)])]))

  ;; What the primitive name (its Chez name) stands for. r is its ref.
  (define (primitive-kind ctx r name)
    (cond
      [(eq? name 'r6rs:case) (syn:make-n_form 'case)]
      [(memq name subset-forms) (syn:make-n_form name)]
      [(memq name aux-names) syn:n_aux]
      [(hashtable-contains? (ctx-keywords ctx) name) syn:n_keyword]
      [else (syn:make-n_value r)]))

  ;; Is name a keyword that the library lib exports? Only (ychr
  ;; runtime) has some among the libraries checked code may import.
  (define (trusted-keyword? lib name)
    ;; equal? is fine on a library name: a short list of symbols.
    (and (equal? lib '(ychr runtime)) (some? (memq name runtime-keywords))))

  ;; Is r the global name, whose origin passes the test origin??
  (define (global-named? r origin? name)
    (match r
      [(sx:ref_global origin orig) (and (origin? origin) (eq? orig name))]
      [(sx:ref_local _) #f]))

  ;; Is r the primitive with this (Chez) name?
  (define (primitive-named? r name)
    (global-named? r sx:o_primitive? name))

  ;; Is s a name bound to the global name, whose origin passes the
  ;; test origin??
  (define (bound-to? ctx env s origin? name)
    (let ([sym (syn-symbol s)])
      (and sym
           (let ([r (resolve ctx env sym)])
             (and r (global-named? r origin? name))))))

  ;; Is s a name bound to the primitive kw (else, =>)?
  (define (keyword-is? ctx env s kw)
    (bound-to? ctx env s sx:o_primitive? kw))

  ;; Is s a list headed by a name bound to the primitive kw?
  (define (clause-is? ctx env s kw)
    (match (items-or-nil s)
      [() #f]
      [(cons head _) (keyword-is? ctx env head kw)]))

  ;; The form that heads the list s, or none.
  (define (head-form ctx env s)
    (match (items-or-nil s)
      [() none]
      [(cons head _)
       (let ([name (syn-symbol head)])
         (if name (kind-form (name-kind ctx env name)) none))]))

  ;; The form k stands for, or none.
  (define (kind-form k)
    (match k
      [(syn:n_form f) (some f)]
      [(syn:n_aux) none]
      [(syn:n_keyword) none]
      [(syn:n_value _) none]
      [(syn:n_unbound) none]))

  ;; Is s a list headed by the form f?
  (define (form-is? ctx env s f)
    (let ([g (head-form ctx env s)])
      (and g (eq? g f))))

  ;; Is s a define or a define-record-type?
  (define (definition? ctx env s)
    (or (form-is? ctx env s 'define) (form-is? ctx env s 'define-record-type)))

  ;;; Binders

  ;; Reports a, a binder in env, when its name can't be bound. See Note
  ;; [Names that can't be bound].
  (define (check-binder! ctx env a)
    (let ([problem (binder-problem ctx env (sx:at-node a))])
      (when problem
        (report-error! ctx (sx:at-loc a) diag:syntax_name_bound
                       (format "~s can't be bound: ~a" (sx:at-node a) problem)))))

  ;; Why name can't be bound in env, or none.
  (define (binder-problem ctx env name)
    (let ([r (resolve ctx env name)])
      (cond
        [(some? (scope-con (ctx-sc ctx) name)) (some "it is a constructor")]
        [(constructor-test? ctx name) (some "match uses it as a test")]
        [(not r) none]
        [else
         (match (ref-kind ctx r)
           [(syn:n_form _) (some "it is syntax")]
           [(syn:n_aux) (some "it is syntax")]
           [(syn:n_keyword) none]
           [(syn:n_unbound) none]
           [(syn:n_value ref)
            (if (exists (lambda (n) (primitive-named? ref n)) special-names)
                (some "the checker has a rule for it")
                none)])])))

  ;; Is name C? for a constructor C in scope?
  (define (constructor-test? ctx name)
    (let* ([s (symbol->string name)]
           [n (- (string-length s) 1)])
      (and (> n 0) (char=? (string-ref s n) #\?)
           (some? (scope-con (ctx-sc ctx) (string->symbol (substring s 0 n)))))))

  ;; Reports each of xs whose name (an at(symbol), from name-of) comes
  ;; twice. Returns the xs that are not repeats.
  (define (check-duplicates! ctx name-of xs)
    (let ([seen (make-eq-hashtable)])
      (reverse
       (fold-left
        (lambda (acc x)
          (let* ([a (name-of x)]
                 [first-loc (hashtable-lookup seen (sx:at-node a))])
            (cond
              [first-loc
               (report-with-note! ctx (sx:at-loc a) diag:duplicate_definition
                                  (format "~s is bound twice" (sx:at-node a))
                                  first-loc "first bound here")
               acc]
              [else
               (hashtable-set! seen (sx:at-node a) (sx:at-loc a))
               (cons x acc)])))
        '() xs))))

  ;; Adds the binders names (at(symbol)) to env. Reports bad and
  ;; repeated names.
  (define (bind-group! ctx env names)
    (for-each (lambda (a) (check-binder! ctx env a)) names)
    (check-duplicates! ctx (lambda (a) a) names)
    (fold-left (lambda (acc a) (cons (pair (sx:at-node a) (sx:at-loc a)) acc))
               env names))

  ;;; The top level

  ;; First pass: puts the names of the top-level defines and records
  ;; into tops and types. See Note [Records].
  (define (collect-tops! ctx forms)
    (for-each (lambda (s)
                (let ([f (head-form ctx '() s)])
                  (cond
                    [(and f (eq? f 'define))
                     (let ([a (define-target s)])
                       (when a (add-top! ctx (ctx-tops ctx) a)))]
                    [(and f (eq? f 'define-record-type)) (collect-record! ctx s)]
                    [else (void)])))
              forms))

  ;; Adds a, a top-level name, to table (tops or types). An imported
  ;; name or a name defined twice is an error.
  (define (add-top! ctx table a)
    (let* ([name (sx:at-node a)]
           [loc (sx:at-loc a)]
           [b (scope-ref (ctx-sc ctx) name)]
           [old (or (hashtable-lookup (ctx-tops ctx) name)
                    (hashtable-lookup (ctx-types ctx) name))])
      (cond
        [b
         (hashtable-set! (ctx-clashes ctx) name #t)
         (report-with-note! ctx loc diag:duplicate_definition
                            (format "~s is imported, so it can't be defined here" name)
                            (scope:binding-import b) "imported here")]
        [old
         (report-with-note! ctx loc diag:duplicate_definition
                            (format "~s is defined twice" name) old "first defined here")]
        [else
         (check-binder! ctx '() a)
         (hashtable-set! table name loc)])))

  ;; A top-level form, or none.
  (define (parse-top! ctx s)
    (let ([loc (syn:syn-loc s)])
      (cond
        [(form-is? ctx '() s 'define)
         (let ([b (parse-define! ctx '() s)])
           (if b (some (at loc (sx:make-top_define (sx:at-node b)))) none))]
        [(form-is? ctx '() s 'define-record-type)
         (let ([r (hashtable-lookup (ctx-records ctx) s)])
           (if r (some (at loc (sx:make-top_record r))) none))]
        [else
         (let ([e (parse-expr! ctx '() s)])
           (if e (some (at loc (sx:make-top_expr (sx:at-node e)))) none))])))

  ;; Reports each export that is not defined here.
  (define (check-exports! ctx exports)
    (for-each
     (lambda (a)
       (let ([name (sx:at-node a)])
         (unless (or (hashtable-contains? (ctx-tops ctx) name)
                     (hashtable-contains? (ctx-types ctx) name)
                     (hashtable-contains? (ctx-clashes ctx) name))
           (report-error! ctx (sx:at-loc a) diag:bad_export
                          (if (some? (scope-ref (ctx-sc ctx) name))
                              (format "~s is imported: re-exports are not supported" name)
                              (format "~s is exported but not defined here" name))))))
     exports))

  ;;; Defines and bodies

  ;; The name the define form s binds, or none when it has none.
  (define (define-target s)
    (match (items-after-head s)
      [() none]
      [(cons target _)
       (match (syn:syn-form target)
         [(syn:s_symbol _) (syn-name target)]
         [(syn:s_list items) (head-name items)]
         [(syn:s_dotted items _) (head-name items)]
         [else none])]))

  ;; The first of items as an at(symbol), or none.
  (define (head-name items)
    (match items
      [() none]
      [(cons x _) (syn-name x)]))

  ;; The define form s in env, as an at(bind), or none. In
  ;; (define (f x) ...) the lambda and the bind are at the loc of the
  ;; define.
  (define (parse-define! ctx env s)
    (let ([loc (syn:syn-loc s)])
      (match (items-after-head s)
        [(cons target more)
         (match (syn:syn-form target)
           [(syn:s_symbol name)
            (match more
              [(cons value ())
               (let ([e (parse-bound-value! ctx env value)])
                 (if e
                     (some (at loc (sx:make-bind (at (syn:syn-loc target) name) e)))
                     none))]
              [else (bad-form! ctx loc "expected (define NAME EXPR)")])]
           [(syn:s_list items) (parse-define-function! ctx env loc items none more)]
           [(syn:s_dotted items tail)
            (parse-define-function! ctx env loc items (some tail) more)]
           [else (bad-form! ctx loc define-usage)])]
        [() (bad-form! ctx loc define-usage)])))

  ;; (define (NAME . PARAMS) BODY ...): items is NAME and the fixed
  ;; params, tail the rest param or none.
  (define (parse-define-function! ctx env loc items tail more)
    (match items
      [(cons head params)
       (let ([name (syn-name head)])
         (cond
           [(some? (syn-items head))
            (bad-form! ctx loc "a curried define is not supported")]
           [(not name) (bad-form! ctx loc define-usage)]
           [else
            (let ([p (parse-lambda-like! ctx env loc (formals-of! ctx params tail) more)])
              (if p (some (at loc (sx:make-bind name (lambda-at loc p)))) none))]))]
      [() (bad-form! ctx loc define-usage)]))

  ;; A body in env: defines first, then one or more expressions. loc is
  ;; that of the form, for a body with no expression. See Note [AST
  ;; diags].
  (define (parse-body! ctx env loc items)
    (let-values ([(defs exprs) (split-body ctx env items)])
      (let* ([inner (bind-group! ctx env (define-names ctx env items))]
             [binds (parse-each! (lambda (d) (parse-body-def! ctx inner d)) defs)]
             [es (parse-each! (lambda (s) (parse-body-expr! ctx env inner s)) exprs)])
        (cond
          [(null? exprs) (bad-form! ctx loc "a body needs at least one expression")]
          [(and binds es) (some (sx:make-body binds es))]
          [else none]))))

  ;; The definitions at the start of items, each with its form (define
  ;; or define-record-type), and the rest. Forms are found in env, the
  ;; env of the body without its own defines.
  (define (split-body ctx env items)
    (let loop ([items items] [defs '()])
      (let ([f (if (pair? items) (head-form ctx env (car items)) none)])
        (if (and f (or (eq? f 'define) (eq? f 'define-record-type)))
            (loop (cdr items) (cons (pair f (car items)) defs))
            (values (reverse defs) items)))))

  ;; The names that the defines in items bind, also those out of place.
  (define (define-names ctx env items)
    (fold-right (lambda (s acc)
                  (let ([a (define-target s)])
                    (if (and a (form-is? ctx env s 'define)) (cons a acc) acc)))
                '() items))

  ;; A definition of a body: its form and its syn.
  (define (parse-body-def! ctx env d)
    (if (eq? (fst d) 'define)
        (parse-define! ctx env (snd d))
        (bad! ctx (syn:syn-loc (snd d)) diag:bad_record
              "define-record-type is only allowed at the top level of a library")))

  ;; An expression of a body, parsed in env. Definitions are found in
  ;; outer, as in split-body.
  (define (parse-body-expr! ctx outer env s)
    (if (definition? ctx outer s)
        (bad-form! ctx (syn:syn-loc s)
                   "a definition must come before the expressions of a body")
        (parse-expr! ctx env s)))

  ;; One or more expressions, as a body with no defines. For the places
  ;; where Chez takes no defines: when, unless, and the clauses of cond,
  ;; case and guard.
  (define (parse-seq! ctx env loc items)
    (cond
      [(null? items) (bad-form! ctx loc "expected at least one expression")]
      [else
       (let ([es (parse-exprs! ctx env items)])
         (if es (some (sx:make-body '() es)) none))]))

  ;;; Expressions

  ;; The expression s in env, or none. See Note [Where case-lambda
  ;; goes].
  (define (parse-expr! ctx env s)
    (let ([e (parse-bound-value! ctx env s)])
      (cond
        [(not e) none]
        [(rest-lambda? (sx:at-node e))
         (bad! ctx (sx:at-loc e) diag:rest_not_bound rest-message)]
        [else (some e)])))

  ;; Is e a case-lambda or a lambda with a rest parameter?
  (define (rest-lambda? e)
    (match e
      [(sx:e_case_lambda _) #t]
      [(sx:e_lambda f _) (sx:rest? (sx:formals-rest f))]
      [else #f]))

  ;; The value of a define or of a let, let* or letrec binding.
  (define (parse-bound-value! ctx env s)
    (let ([loc (syn:syn-loc s)])
      (match (syn:syn-form s)
        [(syn:s_symbol name) (parse-var! ctx env loc name)]
        [(syn:s_number v) (literal loc (sx:make-q_number v))]
        [(syn:s_string v) (literal loc (sx:make-q_string v))]
        [(syn:s_char v) (literal loc (sx:make-q_char v))]
        [(syn:s_bool v) (literal loc (sx:make-q_bool v))]
        [(syn:s_vector _) (bad-form! ctx loc "quote a vector literal: '#(...)")]
        [(syn:s_dotted _ _) (bad-form! ctx loc "a dotted list is not an expression")]
        [(syn:s_list items)
         (match items
           [() (bad-form! ctx loc "() is not an expression: write '()")]
           [(cons head args) (parse-combination! ctx env loc head args)])])))

  ;; A literal, as the quote of itself.
  (define (literal loc q)
    (some (at loc (sx:make-e_quote (at loc q)))))

  ;; A name used as a value.
  (define (parse-var! ctx env loc name)
    (match (name-kind ctx env name)
      [(syn:n_value r) (some (at loc (sx:make-e_var name r)))]
      [(syn:n_unbound) (unbound! ctx loc name)]
      [(syn:n_keyword) (unknown! ctx loc name)]
      [(syn:n_form _) (bad-form! ctx loc (not-a-value-message name))]
      [(syn:n_aux) (bad-form! ctx loc (not-a-value-message name))]))

  ;; The list (head . args) at loc: a form or a call.
  (define (parse-combination! ctx env loc head args)
    (let ([name (syn-symbol head)])
      (cond
        [(not name) (parse-call! ctx env loc head args)]
        [else
         (match (name-kind ctx env name)
           [(syn:n_value _) (parse-call! ctx env loc head args)]
           [(syn:n_unbound) (parse-call! ctx env loc head args)]
           [(syn:n_keyword) (unknown! ctx loc name)]
           [(syn:n_aux) (bad-form! ctx (syn:syn-loc head) (format "misplaced ~s" name))]
           [(syn:n_form f) (parse-form! ctx env loc f args)])])))

  (define (parse-call! ctx env loc head args)
    (let* ([fn (parse-expr! ctx env head)]
           [xs (parse-exprs! ctx env args)])
      (if (and fn xs)
          (some (at loc (sx:make-e_call fn xs)))
          none)))

  ;; The form f (its Chez name), with args, at loc.
  (define (parse-form! ctx env loc f args)
    (case f
      [(quote) (parse-quote! ctx loc args)]
      [(if) (parse-if! ctx env loc args)]
      [(define define-record-type) (bad-form! ctx loc "a definition is not allowed here")]
      [(lambda) (parse-lambda! ctx env loc args)]
      [(case-lambda) (parse-case-lambda! ctx env loc args)]
      [(let) (parse-let! ctx env loc args)]
      [(let* letrec let-values let*-values) (parse-let-form! ctx env loc f args)]
      [(begin) (parse-begin! ctx env loc args)]
      [(cond) (parse-cond! ctx env loc args)]
      [(case) (parse-case! ctx env loc args)]
      [(when) (parse-when! ctx env loc f args sx:make-e_when)]
      [(unless) (parse-when! ctx env loc f args sx:make-e_unless)]
      [(and) (parse-args! ctx env loc args sx:make-e_and)]
      [(or) (parse-args! ctx env loc args sx:make-e_or)]
      [(set!) (parse-set! ctx env loc args)]
      [(assert) (parse-assert! ctx env loc args)]
      [(guard) (parse-guard! ctx env loc args)]
      [(parameterize) (parse-parameterize! ctx env loc args)]
      [(quasiquote) (parse-quasiquote! ctx env loc args)]
      [(match) (parse-match! ctx env loc args)]
      [else (error 'parse-form! "not a form of the subset" f)]))

  ;;; Quote

  (define (parse-quote! ctx loc args)
    (match args
      [(cons s ()) (some (at loc (sx:make-e_quote (syn->quoted s))))]
      [else (bad! ctx loc diag:bad_quote "expected (quote DATUM)")]))

  ;; The quoted data of s, by shape.
  (define (syn->quoted s)
    (let ([loc (syn:syn-loc s)])
      (match (syn:syn-form s)
        [(syn:s_symbol v) (at loc (sx:make-q_symbol v))]
        [(syn:s_number v) (at loc (sx:make-q_number v))]
        [(syn:s_string v) (at loc (sx:make-q_string v))]
        [(syn:s_char v) (at loc (sx:make-q_char v))]
        [(syn:s_bool v) (at loc (sx:make-q_bool v))]
        [(syn:s_list items) (at loc (sx:make-q_list (map syn->quoted items)))]
        [(syn:s_dotted items tail) (dotted->quoted loc items tail)]
        [(syn:s_vector items) (at loc (sx:make-q_vector (map syn->quoted items)))])))

  ;; (a b . t) as q_pair(a, q_pair(b, t)). The outer pair is at loc,
  ;; each inner one at its car. The reader never gives a list as tail,
  ;; so the result is the one form sx.chr asks for.
  (define (dotted->quoted loc items tail)
    (match items
      [() (error 'dotted->quoted "a dotted list with no items")]
      [(cons x more)
       (let ([d (if (null? more)
                    (syn->quoted tail)
                    (dotted->quoted (syn:syn-loc (car more)) more tail))])
         (at loc (sx:make-q_pair (syn->quoted x) d)))]))

  ;;; Quasiquote

  (define (bad-qq! ctx loc message)
    (bad! ctx loc diag:bad_quasiquote message))

  (define (parse-quasiquote! ctx env loc args)
    (match args
      [(cons s ())
       (let ([t (qq! ctx env s)])
         (if t (some (at loc (sx:make-e_quasiquote t))) none))]
      [else (bad-qq! ctx loc "expected (quasiquote TEMPLATE)")]))

  ;; The template s. See Note [Quasiquote].
  (define (qq! ctx env s)
    (match (syn:syn-form s)
      [(syn:s_list items) (qq-list! ctx env s items)]
      [(syn:s_dotted items tail) (qq-items! ctx env s items (some tail))]
      [(syn:s_vector _)
       (bad-qq! ctx (syn:syn-loc s) "a vector in a quasiquote is not supported")]
      [(syn:s_symbol _) (qq-datum s)]
      [(syn:s_number _) (qq-datum s)]
      [(syn:s_string _) (qq-datum s)]
      [(syn:s_char _) (qq-datum s)]
      [(syn:s_bool _) (qq-datum s)]))

  (define (qq-datum s)
    (some (at (syn:syn-loc s) (sx:make-qq_datum (syn:syn-datum s)))))

  ;; The list s as a template: ,x, or a list of items.
  (define (qq-list! ctx env s items)
    (let ([loc (syn:syn-loc s)])
      (match items
        [() (qq-datum s)]
        [(cons head args)
         (cond
           [(keyword-is? ctx env head 'unquote)
            (cond
              [(qq-expr! ctx env loc 'unquote args)
               => (lambda (e) (some (unquote-at loc e)))]
              [else none])]
           [(keyword-is? ctx env head 'unquote-splicing)
            (bad-qq! ctx loc ",@ must be an item of a list")]
           [else (qq-items! ctx env s items none)])])))

  ;; The EXPR of (kw EXPR) at loc, where args come after kw (unquote
  ;; or unquote-splicing).
  (define (qq-expr! ctx env loc kw args)
    (match args
      [(cons x ()) (parse-expr! ctx env x)]
      [else (bad-qq! ctx loc (format "expected (~s EXPR)" kw))]))

  ;; ,e and ,@e at loc.
  (define (unquote-at loc e)
    (at loc (sx:make-qq_unquote e)))

  (define (splice-at loc e)
    (at loc (sx:make-qq_splice e)))

  ;; The list template s from its items. tail: the syn after the dot,
  ;; or none.
  (define (qq-items! ctx env s items tail)
    (let loop ([xs items] [acc '()] [ok? #t])
      (match xs
        [()
         (let ([t (if tail
                      (qq! ctx env tail)
                      (some (at (syn:syn-loc s) (sx:make-qq_datum `()))))])
           (if (and ok? t) (qq-close s (reverse acc) t) none))]
        [(cons x more)
         (let ([loc (syn:syn-loc x)])
           (cond
             [(keyword-is? ctx env x 'unquote)
              (let ([t (cond
                         [tail (bad-qq! ctx loc "expected (unquote EXPR)")]
                         [(qq-expr! ctx env loc 'unquote more)
                          => (lambda (e) (some (unquote-at loc e)))]
                         [else none])])
                (if (and ok? t) (qq-close s (reverse acc) t) none))]
             [(keyword-is? ctx env x 'unquote-splicing)
              (bad-qq! ctx loc ",@ after a dot is not supported: write (a ,@xs)")]
             [(keyword-is? ctx env x 'quasiquote)
              (bad-qq! ctx loc "a nested quasiquote is not supported")]
             [else
              (let ([item (qq-item! ctx env x)])
                (if item
                    (loop more (cons item acc) ok?)
                    (loop more acc #f)))]))])))

  ;; An item of a list template: ,@x or a template.
  (define (qq-item! ctx env x)
    (let ([loc (syn:syn-loc x)])
      (if (clause-is? ctx env x 'unquote-splicing)
          (cond
            [(qq-expr! ctx env loc 'unquote-splicing (items-after-head x))
             => (lambda (e) (some (splice-at loc e)))]
            [else none])
          (let ([t (qq! ctx env x)])
            (if t (some (at loc (sx:make-qq_elem t))) none)))))

  ;; The list template s with its items and tail. With no unquote in
  ;; it, it is the datum of s.
  (define (qq-close s items tail)
    (if (and (sx:qq_datum? (sx:at-node tail)) (for-all datum-item? items))
        (qq-datum s)
        (some (at (syn:syn-loc s) (sx:make-qq_list items tail)))))

  (define (datum-item? i)
    (match (sx:at-node i)
      [(sx:qq_elem t) (sx:qq_datum? (sx:at-node t))]
      [(sx:qq_splice _) #f]))

  ;;; Simple forms

  (define (parse-if! ctx env loc args)
    (match args
      [(cons t (cons a (cons b ())))
       (let* ([test (parse-expr! ctx env t)]
              [then-e (parse-expr! ctx env a)]
              [else-e (parse-expr! ctx env b)])
         (if (and test then-e else-e)
             (some (at loc (sx:make-e_if test then-e else-e)))
             none))]
      [(cons _ (cons _ ())) (bad-form! ctx loc "if needs an else arm")]
      [else (bad-form! ctx loc "expected (if TEST THEN ELSE)")]))

  ;; when or unless (f), built with ctor.
  (define (parse-when! ctx env loc f args ctor)
    (match args
      [(cons t (cons x more))
       (let* ([test (parse-expr! ctx env t)]
              [body (parse-seq! ctx env loc (cons x more))])
         (if (and test body) (some (at loc (ctor test body))) none))]
      [else (bad-form! ctx loc (format "expected (~s TEST EXPR ...)" f))]))

  ;; and, or or begin, built with ctor.
  (define (parse-args! ctx env loc args ctor)
    (let ([es (parse-exprs! ctx env args)])
      (if es (some (at loc (ctor es))) none)))

  (define (parse-begin! ctx env loc args)
    (cond
      [(null? args) (bad-form! ctx loc "(begin) is empty")]
      [(exists (lambda (s) (definition? ctx env s)) args)
       (bad-form! ctx loc (string-append "a begin with definitions is not supported:"
                                         " write them without the begin"))]
      [else (parse-args! ctx env loc args sx:make-e_begin)]))

  (define (parse-assert! ctx env loc args)
    (match args
      [(cons s ())
       (let ([e (parse-expr! ctx env s)])
         (if e (some (at loc (sx:make-e_assert e))) none))]
      [else (bad-form! ctx loc "expected (assert EXPR)")]))

  (define (parse-set! ctx env loc args)
    (match args
      [(cons x (cons v ()))
       (let ([name (syn-symbol x)])
         (cond
           [(not name) (bad-form! ctx loc set-usage)]
           [else
            (let* ([r (set-target! ctx env (syn:syn-loc x) name)]
                   [e (parse-expr! ctx env v)])
              (if (and r e)
                  (some (at loc (sx:make-e_set (at (syn:syn-loc x) name) r e)))
                  none))]))]
      [else (bad-form! ctx loc set-usage)]))

  ;; The ref of name, the target of a set!: a local or a top-level name
  ;; of this library.
  (define (set-target! ctx env loc name)
    (match (name-kind ctx env name)
      [(syn:n_value r)
       (cond
         [(not (settable? ctx r))
          (bad-form! ctx loc (format "~s is imported: it can't be set!" name))]
         [(record-made? ctx r)
          (bad-form! ctx loc (format "~s is made by define-record-type: it can't be set!"
                                     name))]
         [else (some r)])]
      [(syn:n_unbound) (unbound! ctx loc name)]
      [(syn:n_keyword) (unknown! ctx loc name)]
      [(syn:n_form _) (bad-form! ctx loc (not-a-variable-message name))]
      [(syn:n_aux) (bad-form! ctx loc (not-a-variable-message name))]))

  ;; Is r, a settable ref, a name that a define-record-type makes? A
  ;; settable global is an own name.
  (define (record-made? ctx r)
    (match r
      [(sx:ref_local _) #f]
      [(sx:ref_global _ name) (hashtable-contains? (ctx-made ctx) name)]))

  (define (settable? ctx r)
    (match r
      [(sx:ref_local _) #t]
      [(sx:ref_global origin _) (own-origin? (ctx-self ctx) origin)]))

  ;; Is origin the library self?
  (define (own-origin? self origin)
    (match origin
      ;; equal? is fine on a library name: a short list of symbols.
      [(sx:o_library name) (equal? name self)]
      [(sx:o_primitive) #f]
      [(sx:o_std) #f]
      [(sx:o_match) #f]
      [(sx:o_schema _) #f]))

  ;;; Lambdas

  ;; The formals s of a lambda or a case-lambda clause.
  (define (parse-formals! ctx s)
    (match (syn:syn-form s)
      [(syn:s_symbol name)
       (some (sx:make-formals '() (sx:make-rest (at (syn:syn-loc s) name))))]
      [(syn:s_list items) (formals-of! ctx items none)]
      [(syn:s_dotted items tail) (formals-of! ctx items (some tail))]
      [else (bad-form! ctx (syn:syn-loc s) formals-usage)]))

  ;; The formals with the fixed params and the rest param tail (or none).
  (define (formals-of! ctx fixed tail)
    (let* ([names (parse-each! (lambda (s) (param! ctx s)) fixed)]
           [r (if tail (rest-of! ctx tail) (some sx:no_rest))])
      (if (and names r) (some (sx:make-formals names r)) none)))

  (define (rest-of! ctx s)
    (let ([a (param! ctx s)])
      (if a (some (sx:make-rest a)) none)))

  (define (param! ctx s)
    (or (syn-name s)
        (bad-form! ctx (syn:syn-loc s) "a parameter must be a name")))

  ;; The names f binds, in order.
  (define (formals-names f)
    (match (sx:formals-rest f)
      [(sx:no_rest) (sx:formals-fixed f)]
      [(sx:rest a) (append (sx:formals-fixed f) (list a))]))

  ;; The formals f and the parsed body items, as a pair. For lambda, a
  ;; case-lambda clause and (define (f ...) ...). loc is the form's.
  ;; none when f is none.
  (define (parse-lambda-like! ctx env loc f items)
    (cond
      [(not f) none]
      [else
       (let ([body (parse-body! ctx (bind-group! ctx env (formals-names f)) loc items)])
         (if body (some (pair f body)) none))]))

  ;; A lambda at loc, from what parse-lambda-like! gives.
  (define (lambda-at loc p)
    (at loc (sx:make-e_lambda (fst p) (snd p))))

  (define (parse-lambda! ctx env loc args)
    (match args
      [(cons formals-s more)
       (let ([p (parse-lambda-like! ctx env loc (parse-formals! ctx formals-s) more)])
         (if p (some (lambda-at loc p)) none))]
      [() (bad-form! ctx loc lambda-usage)]))

  (define (parse-case-lambda! ctx env loc args)
    (cond
      [(null? args) (bad-form! ctx loc case-lambda-usage)]
      [else
       (let ([cs (parse-each! (lambda (c) (parse-lambda-clause! ctx env c)) args)])
         (if cs (some (at loc (sx:make-e_case_lambda cs))) none))]))

  (define (parse-lambda-clause! ctx env c)
    (let ([loc (syn:syn-loc c)])
      (match (items-or-nil c)
        [(cons formals-s more)
         (let ([p (parse-lambda-like! ctx env loc (parse-formals! ctx formals-s) more)])
           (if p (some (at loc (sx:make-lambda_clause (fst p) (snd p)))) none))]
        [() (bad-form! ctx loc case-lambda-usage)])))

  ;;; let forms

  ;; The [LEFT RIGHT] clauses of the list s, or none.
  (define (two-clauses! ctx s usage)
    (let ([items (syn-items s)])
      (if items
          (let loop ([items items] [acc '()])
            (match items
              [() (some (reverse acc))]
              [(cons x more)
               (match (items-or-nil x)
                 [(cons a (cons b ()))
                  (loop more (cons (make-clause (syn:syn-loc x) a b) acc))]
                 [else (bad-form! ctx (syn:syn-loc x) usage)])]))
          (bad-form! ctx (syn:syn-loc s) usage))))

  ;; The [NAME EXPR] bindings of the list s, or none.
  (define (parse-bindings! ctx s usage)
    (let ([cs (two-clauses! ctx s usage)])
      (if cs
          (let loop ([cs cs] [acc '()])
            (match cs
              [() (some (reverse acc))]
              [(cons c more)
               (let ([name (syn-name (clause-left c))])
                 (if name
                     (let ([f (sx:make-formals (list name) sx:no_rest)])
                       (loop more (cons (make-binding (clause-loc c) f (clause-right c))
                                        acc)))
                     (bad-form! ctx (syn:syn-loc (clause-left c)) usage)))]))
          none)))

  ;; The [FORMALS EXPR] bindings of the list s, or none.
  (define (parse-vbindings! ctx s)
    (let ([cs (two-clauses! ctx s let-values-usage)])
      (if cs
          (parse-each! (lambda (c)
                         (let ([f (parse-formals! ctx (clause-left c))])
                           (if f
                               (some (make-binding (clause-loc c) f (clause-right c)))
                               none)))
                       cs)
          none)))

  ;; The one name of b, a binding of let.
  (define (single-name b)
    (car (sx:formals-fixed (binding-formals b))))

  ;; b with its parsed init e, as an at(bind) or an at(values_bind).
  (define (bind-at b e)
    (at (binding-loc b) (sx:make-bind (single-name b) e)))

  (define (vbind-at b e)
    (at (binding-loc b) (sx:make-values_bind (binding-formals b) e)))

  ;; The names the bindings bs bind, in order.
  (define (group-names bs)
    (append-lists (map (lambda (b) (formals-names (binding-formals b))) bs)))

  ;; let and let-values: the inits, parsed with parse, don't see the
  ;; names. The names are one group. Gives a pair: the inits, one per
  ;; binding of bs, and the body.
  (define (parse-group! ctx env loc bs items parse)
    (let* ([inits (parse-inits! parse ctx env (map binding-init bs))]
           [inner (bind-group! ctx env (group-names bs))]
           [body (parse-body! ctx inner loc items)])
      (if (and inits body)
          (some (pair inits body))
          none)))

  ;; let* and let*-values: each init sees the names before it. Gives
  ;; the same as parse-group!.
  (define (parse-sequence! ctx env loc bs items parse)
    (let loop ([bs bs] [env env] [acc '()] [ok? #t])
      (match bs
        [()
         (let ([body (parse-body! ctx env loc items)])
           (if (and ok? body)
               (some (pair (reverse acc) body))
               none))]
        [(cons b more)
         (let* ([e (parse ctx env (binding-init b))]
                [inner (bind-group! ctx env (formals-names (binding-formals b)))])
           (if e
               (loop more inner (cons e acc) ok?)
               (loop more inner acc #f)))])))

  ;; let or named let.
  (define (parse-let! ctx env loc args)
    (match args
      [(cons x more)
       (let ([name (syn-name x)])
         (if name
             (parse-named-let! ctx env loc name more)
             (parse-let-form! ctx env loc 'let args)))]
      [() (bad-form! ctx loc let-usage)]))

  ;; The name is not in scope in the inits. The loop variables shadow
  ;; it in the body.
  (define (parse-named-let! ctx env loc name more)
    (match more
      [(cons bs-s items)
       (let ([bs (parse-bindings! ctx bs-s named-let-usage)])
         (cond
           [(not bs) none]
           [else
            (let* ([inits (parse-exprs! ctx env (map binding-init bs))]
                   [with-name (bind-group! ctx env (list name))]
                   [inner (bind-group! ctx with-name (group-names bs))]
                   [body (parse-body! ctx inner loc items)])
              (if (and inits body)
                  (some (at loc (sx:make-e_named_let name (map bind-at bs inits) body)))
                  none))]))]
      [() (bad-form! ctx loc named-let-usage)]))

  ;; let (not named), let*, letrec, let-values or let*-values (f):
  ;; (f BINDINGS BODY ...).
  (define (parse-let-form! ctx env loc f args)
    (match args
      [(cons bs-s items)
       (let ([bs (if (memq f '(let-values let*-values))
                     (parse-vbindings! ctx bs-s)
                     (parse-bindings! ctx bs-s (let-form-usage f)))])
         (cond
           [(not bs) none]
           [else
            (case f
              [(let)
               (let ([p (parse-group! ctx env loc bs items parse-bound-value!)])
                 (if p
                     (some (at loc (sx:make-e_let (map bind-at bs (fst p)) (snd p))))
                     none))]
              [(let-values)
               (let ([p (parse-group! ctx env loc bs items parse-expr!)])
                 (if p
                     (some (at loc (sx:make-e_let_values (map vbind-at bs (fst p))
                                                         (snd p))))
                     none))]
              [(let*)
               (let ([p (parse-sequence! ctx env loc bs items parse-bound-value!)])
                 (if p
                     (some (at loc (sx:make-e_let_star (map bind-at bs (fst p)) (snd p))))
                     none))]
              [(let*-values)
               (let ([p (parse-sequence! ctx env loc bs items parse-expr!)])
                 (if p
                     (some (at loc (sx:make-e_let_star_values (map vbind-at bs (fst p))
                                                              (snd p))))
                     none))]
              [else (parse-letrec-group! ctx env loc bs items)])]))]
      [() (bad-form! ctx loc (let-form-usage f))]))

  (define (let-form-usage f)
    (case f
      [(let) let-usage]
      [(let*) let*-usage]
      [(letrec) letrec-usage]
      [else let-values-usage]))

  ;; letrec: all the names are in scope in the inits.
  (define (parse-letrec-group! ctx env loc bs items)
    (let* ([inner (bind-group! ctx env (group-names bs))]
           [inits (parse-inits! parse-bound-value! ctx inner (map binding-init bs))]
           [body (parse-body! ctx inner loc items)])
      (if (and inits body)
          (some (at loc (sx:make-e_letrec (map bind-at bs inits) body)))
          none)))

  (define (parse-parameterize! ctx env loc args)
    (match args
      [(cons bs-s items)
       (let ([cs (two-clauses! ctx bs-s parameterize-usage)])
         (cond
           [(not cs) none]
           [else
            (let* ([bs (parse-each! (lambda (c) (parse-param-bind! ctx env c)) cs)]
                   [body (parse-body! ctx env loc items)])
              (if (and bs body)
                  (some (at loc (sx:make-e_parameterize bs body)))
                  none))]))]
      [() (bad-form! ctx loc parameterize-usage)]))

  (define (parse-param-bind! ctx env c)
    (let* ([p (parse-expr! ctx env (clause-left c))]
           [v (parse-expr! ctx env (clause-right c))])
      (if (and p v) (some (at (clause-loc c) (sx:make-param_bind p v))) none)))

  ;;; cond, case and guard

  ;; The clauses before else, and the else clause or none. An else that
  ;; is not last is reported. The clauses after it are parsed with
  ;; parse-clause, for their diags, then dropped.
  (define (split-else! ctx env clauses parse-clause)
    (let loop ([xs clauses] [acc '()])
      (match xs
        [() (values (reverse acc) none)]
        [(cons x more)
         (cond
           [(clause-is? ctx env x 'else)
            (unless (null? more)
              (report-error! ctx (syn:syn-loc x) diag:bad_form
                             "else must be the last clause")
              (parse-each! parse-clause
                           (filter (lambda (c) (not (clause-is? ctx env c 'else))) more)))
            (values (reverse acc) (some x))]
           [else (loop more (cons x acc))])])))

  ;; The body of the else clause s, at its loc. No defines.
  (define (parse-else! ctx env s)
    (let ([loc (syn:syn-loc s)]
          [items (items-after-head s)])
      (cond
        [(null? items) (bad-form! ctx loc "expected [else EXPR ...]")]
        [else
         (let ([body (parse-seq! ctx env loc items)])
           (if body (some (at loc body)) none))])))

  ;; The else clause else-s, or the error message at loc when there is
  ;; none.
  (define (needs-else! ctx env loc else-s message)
    (if else-s (parse-else! ctx env else-s) (bad-form! ctx loc message)))

  (define (parse-cond! ctx env loc args)
    (let ([parse-clause (lambda (c) (parse-cond-clause! ctx env c))])
      (let-values ([(clauses else-s) (split-else! ctx env args parse-clause)])
        (let* ([cs (parse-each! parse-clause clauses)]
               [e (needs-else! ctx env loc else-s "cond needs an else clause")])
          (if (and cs e) (some (at loc (sx:make-e_cond cs e))) none)))))

  ;; A clause of cond or guard: [TEST EXPR ...] or [TEST => EXPR].
  (define (parse-cond-clause! ctx env c)
    (let ([loc (syn:syn-loc c)])
      (match (items-or-nil c)
        [() (bad-form! ctx loc "expected [TEST EXPR ...]")]
        [(cons t more)
         (cond
           [(null? more)
            (bad-form! ctx loc "a cond clause needs a body: [TEST EXPR ...]")]
           [(keyword-is? ctx env (car more) '=>)
            (match (cdr more)
              [(cons x ())
               (let* ([test (parse-expr! ctx env t)]
                      [f (parse-expr! ctx env x)])
                 (if (and test f) (some (at loc (sx:make-c_arrow test f))) none))]
              [else (bad-form! ctx loc "=> takes one expression: [TEST => EXPR]")])]
           [else
            (let* ([test (parse-expr! ctx env t)]
                   [body (parse-seq! ctx env loc more)])
              (if (and test body) (some (at loc (sx:make-c_test test body))) none))])])))

  (define (parse-case! ctx env loc args)
    (match args
      [(cons key-s clauses)
       (let ([parse-clause (lambda (c) (parse-case-clause! ctx env c))])
         (let-values ([(cs-s else-s) (split-else! ctx env clauses parse-clause)])
           (let* ([key (parse-expr! ctx env key-s)]
                  [cs (parse-each! parse-clause cs-s)]
                  [e (needs-else! ctx env loc else-s "case needs an else clause")])
             (if (and key cs e) (some (at loc (sx:make-e_case key cs e))) none))))]
      [() (bad-form! ctx loc case-usage)]))

  ;; [(KEY ...) EXPR ...]. Keys are data, as in a quote.
  (define (parse-case-clause! ctx env c)
    (let ([loc (syn:syn-loc c)])
      (match (items-or-nil c)
        [() (bad-form! ctx loc "expected [(KEY ...) EXPR ...]")]
        [(cons keys-s more)
         (let ([keys (syn-items keys-s)])
           (cond
             [(not keys)
              (bad-form! ctx (syn:syn-loc keys-s)
                         "case keys must be in a list: [(KEY ...) EXPR ...]")]
             [else
              (let ([body (parse-seq! ctx env loc more)])
                (if body
                    (some (at loc (sx:make-case_clause (map syn->quoted keys) body)))
                    none))]))])))

  ;; The variable is in scope in the clauses, not in the body. else is
  ;; optional.
  (define (parse-guard! ctx env loc args)
    (match args
      [(cons spec items)
       (match (items-or-nil spec)
         [(cons var-s clauses)
          (let ([var (syn-name var-s)])
            (if var
                (parse-guard-parts! ctx env loc var clauses items)
                (bad-form! ctx (syn:syn-loc var-s) guard-usage)))]
         [() (bad-form! ctx loc guard-usage)])]
      [() (bad-form! ctx loc guard-usage)]))

  (define (parse-guard-parts! ctx env loc var clauses items)
    (let* ([inner (bind-group! ctx env (list var))]
           [parse-clause (lambda (c) (parse-cond-clause! ctx inner c))])
      (let-values ([(cs-s else-s) (split-else! ctx inner clauses parse-clause)])
        (let* ([cs (parse-each! parse-clause cs-s)]
               [e (if else-s
                      (parse-guard-else! ctx inner else-s)
                      (some (at loc sx:no_else)))]
               [body (parse-body! ctx env loc items)])
          (if (and cs e body)
              (some (at loc (sx:make-e_guard var cs e body)))
              none)))))

  (define (parse-guard-else! ctx env s)
    (let ([b (parse-else! ctx env s)])
      (if b
          (some (at (sx:at-loc b) (sx:make-else_clause (sx:at-node b))))
          none)))

  ;;; define-record-type

  (define record-usage "expected (define-record-type NAME CLAUSE ...)")
  (define record-name-usage "expected NAME or (NAME CONSTRUCTOR PREDICATE)")
  (define field-usage
    "expected NAME, (immutable NAME [ACCESSOR]) or (mutable NAME [ACCESSOR MUTATOR])")

  (define (record-error! ctx loc message)
    (report-error! ctx loc diag:bad_record message))

  (define (bad-record! ctx loc message)
    (bad! ctx loc diag:bad_record message))

  ;; First pass for the top-level define-record-type s: its names go
  ;; into types and tops, its record into records.
  (define (collect-record! ctx s)
    (let ([r (parse-record! ctx s)])
      (when r
        (hashtable-set! (ctx-records ctx) s r)
        (add-top! ctx (ctx-types ctx) (sx:record_def-name r))
        (for-each (lambda (a) (add-top! ctx (ctx-tops ctx) a)) (record-values r))
        (for-each (lambda (name) (hashtable-set! (ctx-made ctx) name #t))
                  (record-names r)))))

  ;; The value names the record r makes, in source order: the
  ;; constructor, the predicate, then each accessor and mutator. A
  ;; record type name is not a value.
  (define (record-names r)
    (map sx:at-node (record-values r)))

  ;; The value names r defines. The constructor and the predicate are
  ;; at the loc of the record name, the others at their field.
  (define (record-values r)
    (let ([loc (sx:at-loc (sx:record_def-name r))])
      (cons (at loc (sx:record_def-ctor r))
            (cons (at loc (sx:record_def-pred r))
                  (fold-right field-values '() (sx:record_def-fields r))))))

  ;; The accessor and maybe the mutator of the field f, at its loc,
  ;; before acc.
  (define (field-values f acc)
    (let ([loc (sx:at-loc f)]
          [field (sx:at-node f)])
      (cons (at loc (sx:rec_field-accessor field))
            (match (sx:rec_field-mutator field)
              [(sx:mutable m) (cons (at loc m) acc)]
              [(sx:immutable) acc]))))

  ;; The define-record-type s, or none when its name is bad. See Note
  ;; [Records].
  (define (parse-record! ctx s)
    (match (items-after-head s)
      [(cons spec clauses)
       (let ([r (record-spec! ctx spec)])
         (if r
             (some (sx:record_def-with-fields
                    r (record-clauses! ctx (sx:at-node (sx:record_def-name r)) clauses)))
             none))]
      [() (bad-record! ctx (syn:syn-loc s) record-usage)]))

  ;; The record of the name spec s, with no fields yet.
  (define (record-spec! ctx s)
    (define (bad) (bad-record! ctx (syn:syn-loc s) record-name-usage))
    (match (syn:syn-form s)
      [(syn:s_symbol name)
       (some (sx:make-record_def (at (syn:syn-loc s) name) (affix "make-" name "")
                                 (affix "" name "?") '()))]
      [(syn:s_list (cons name-s (cons ctor-s (cons pred-s ()))))
       (let ([name (syn-name name-s)]
             [ctor (syn-symbol ctor-s)]
             [pred (syn-symbol pred-s)])
         (if (and name ctor pred) (some (sx:make-record_def name ctor pred '())) (bad)))]
      [(syn:s_list _) (bad)]
      [(syn:s_dotted _ _) (bad)]
      [(syn:s_vector _) (bad)]
      [(syn:s_number _) (bad)]
      [(syn:s_string _) (bad)]
      [(syn:s_char _) (bad)]
      [(syn:s_bool _) (bad)]))

  ;; before, name and after, joined into a symbol.
  (define (affix before name after)
    (string->symbol (string-append before (symbol->string name) after)))

  (define clause-usage
    "only the fields, sealed, nongenerative and parent clauses are supported")

  (define nongenerative-usage "expected (nongenerative) or (nongenerative UID)")

  (define parent-usage "expected (parent NAME)")

  ;; The fields of the record name, from its clauses: fields, sealed,
  ;; nongenerative and parent, once each. A repeated field is reported
  ;; at its name and left out. See Note [Record clauses].
  (define (record-clauses! ctx name clauses)
    ;; seen: the clause keywords so far, for "comes twice".
    (let loop ([cs clauses] [found '()] [seen '()])
      (match cs
        [() (map snd (check-duplicates! ctx fst found))]
        [(cons c more)
         (let ([loc (syn:syn-loc c)]
               [args (items-after-head c)])
           ;; Reports kw if it came before. #t then.
           (define (twice! kw)
             (cond
               [(memq kw seen)
                (record-error! ctx loc (format "~s comes twice" kw))
                #t]
               [else #f]))
           (cond
             [(clause-is? ctx '() c 'fields)
              (twice! 'fields)
              (loop more (append found (parse-fields! ctx name args))
                    (cons 'fields seen))]
             [(clause-is? ctx '() c 'sealed)
              (unless (or (twice! 'sealed) (sealed-arg? args))
                (record-error! ctx loc "expected (sealed BOOLEAN)"))
              (loop more found (cons 'sealed seen))]
             [(clause-is? ctx '() c 'nongenerative)
              (unless (or (twice! 'nongenerative) (nongenerative-arg? args))
                (record-error! ctx loc nongenerative-usage))
              (loop more found (cons 'nongenerative seen))]
             [(clause-is? ctx '() c 'parent)
              (unless (twice! 'parent)
                (parent-clause! ctx loc args))
              (loop more found (cons 'parent seen))]
             [else
              (record-error! ctx loc clause-usage)
              (loop more found seen)]))])))

  (define (sealed-arg? args)
    (match args
      [(cons b ()) (syn:s_bool? (syn:syn-form b))]
      [else #f]))

  (define (nongenerative-arg? args)
    (match args
      [() #t]
      [(cons u ()) (syn:s_symbol? (syn:syn-form u))]
      [else #f]))

  ;; (parent NAME) at loc: see Note [Record clauses].
  (define (parent-clause! ctx loc args)
    (cond
      [(not (ctx-untyped? ctx))
       (record-error! ctx loc "parent is only allowed in untyped libraries (--no-types)")]
      [else
       (match args
         [(cons p ()) (parent-name! ctx loc p)]
         [else (record-error! ctx loc parent-usage)])]))

  ;; The NAME p of the parent clause at loc: a record defined above.
  (define (parent-name! ctx loc p)
    (let ([name (syn-symbol p)])
      (cond
        [(not name) (record-error! ctx loc parent-usage)]
        [(hashtable-contains? (ctx-types ctx) name) (void)]
        [else
         (record-error! ctx (syn:syn-loc p)
                        "parent must be a record of this library defined above")])))

  ;; The good fields of the field specs. Each is a pair: its name at the
  ;; loc of the name, and the field at the loc of the spec.
  (define (parse-fields! ctx name specs)
    (reverse (fold-left (lambda (acc s)
                          (let ([f (parse-field! ctx name s)])
                            (if f (cons f acc) acc)))
                        '() specs)))

  ;; A field spec of the record name.
  (define (parse-field! ctx name s)
    (let* ([loc (syn:syn-loc s)]
           [name-loc (match (items-after-head s)
                       [(cons x _) (syn:syn-loc x)]
                       [() loc])])
      (define (field x accessor mutator)
        (some (pair (at name-loc x) (at loc (sx:make-rec_field x accessor mutator)))))
      (define (default x after)
        (affix (string-append (symbol->string name) "-") x after))
      (define (bad) (bad-record! ctx loc field-usage))
      (match (syn:syn-form s)
        [(syn:s_symbol x) (field x (default x "") sx:immutable)]
        [(syn:s_list _)
         (let ([xs (syn-symbols (items-after-head s))])
           (cond
             [(not xs) (bad)]
             [(clause-is? ctx '() s 'immutable)
              (match xs
                [(cons x ()) (field x (default x "") sx:immutable)]
                [(cons x (cons a ())) (field x a sx:immutable)]
                [else (bad)])]
             [(clause-is? ctx '() s 'mutable)
              (match xs
                [(cons x ())
                 (field x (default x "") (sx:make-mutable (default x "-set!")))]
                [(cons x (cons a (cons m ()))) (field x a (sx:make-mutable m))]
                [else (bad)])]
             [else (bad)]))]
        [(syn:s_dotted _ _) (bad)]
        [(syn:s_vector _) (bad)]
        [(syn:s_number _) (bad)]
        [(syn:s_string _) (bad)]
        [(syn:s_char _) (bad)]
        [(syn:s_bool _) (bad)])))

  ;; The symbols of the syns xs, or none when one is not a symbol.
  (define (syn-symbols xs)
    (fold-right (lambda (s acc)
                  (let ([name (syn-symbol s)])
                    (and acc name (some (cons name acc)))))
                (some '()) xs))

  ;;; match

  (define match-usage "expected (match EXPR [PATTERN BODY ...] ... [else BODY ...])")

  (define (bad-pattern! ctx loc message)
    (bad! ctx loc diag:bad_pattern message))

  ;; The match form, or none. else is optional. Clause bodies may have
  ;; defines.
  (define (parse-match! ctx env loc args)
    (match args
      [(cons subject-s clauses)
       (let ([parse-clause (lambda (c) (parse-match-clause! ctx env c))])
         (let-values ([(cs-s else-s) (split-else! ctx env clauses parse-clause)])
           (let* ([subject (parse-expr! ctx env subject-s)]
                  [cs (parse-each! parse-clause cs-s)]
                  [e (if else-s
                         (parse-match-else! ctx env else-s)
                         (some (at loc sx:no_else)))])
             (cond
               [(null? clauses) (bad-form! ctx loc "match needs at least one clause")]
               [(and subject cs e) (some (at loc (sx:make-e_match subject cs e)))]
               [else none]))))]
      [() (bad-form! ctx loc match-usage)]))

  ;; [PATTERN BODY ...]. A bad pattern skips the body.
  (define (parse-match-clause! ctx env c)
    (let ([loc (syn:syn-loc c)])
      (match (items-or-nil c)
        [(cons pat-s items)
         (let ([p (if (some? (syn-symbol pat-s))
                      (bad-pattern! ctx (syn:syn-loc pat-s) "expected (C P ...) or else")
                      (pattern! ctx env pat-s))])
           (if p
               (let* ([inner (bind-group! ctx env (pattern-vars p))]
                      [body (parse-body! ctx inner loc items)])
                 (if body (some (at loc (sx:make-match_clause p body))) none))
               none))]
        [() (bad-form! ctx loc "expected [PATTERN BODY ...]")])))

  (define (parse-match-else! ctx env s)
    (let* ([loc (syn:syn-loc s)]
           [body (parse-body! ctx env loc (items-after-head s))])
      (if body (some (at loc (sx:make-else_clause body))) none)))

  ;; The pattern s: _, a variable, (), (cons P Q), (pair P Q) or (C P ...).
  (define (pattern! ctx env s)
    (let ([loc (syn:syn-loc s)])
      (define (bad)
        (bad-pattern! ctx loc "expected a pattern: (C P ...), (), a name or _"))
      (match (syn:syn-form s)
        [(syn:s_symbol name)
         (if (keyword-is? ctx env s '_)
             (some (at loc sx:p_wild))
             (some (at loc (sx:make-p_var name))))]
        [(syn:s_list items) (list-pattern! ctx env loc items)]
        [(syn:s_dotted _ _) (bad)]
        [(syn:s_vector _) (bad)]
        [(syn:s_number _) (bad)]
        [(syn:s_string _) (bad)]
        [(syn:s_char _) (bad)]
        [(syn:s_bool _) (bad)])))

  (define (list-pattern! ctx env loc items)
    (match items
      [() (some (at loc sx:p_nil))]
      [(cons head args)
       (let ([name (syn-symbol head)])
         (if name
             (let* ([ps (parse-each! (lambda (s) (pattern! ctx env s)) args)]
                    [c (scope-con (ctx-sc ctx) name)])
               (cond
                 [c (let ([n (scope-con-arity (ctx-sc ctx) c)]
                          [got (length args)])
                      (cond
                        [(not (= n got))
                         (bad-pattern! ctx loc (arity-message name n got))]
                        [ps (some (at loc (sx:make-p_con name (scope:con-module c)
                                                         (scope:con-name c) ps)))]
                        [else none]))]
                 [(keyword-is? ctx env head 'cons)
                  (two-patterns! ctx loc (length args) ps sx:make-p_cons)]
                 [(bound-to? ctx env head sx:o_std? 'pair)
                  (two-patterns! ctx loc (length args) ps sx:make-p_pair)]
                 [else
                  (bad-pattern! ctx (syn:syn-loc head)
                                (format "~s is not a constructor" name))]))
             (bad-pattern! ctx loc "expected a pattern: (C P ...)")))]))

  ;; The error for a pattern of the constructor name with got
  ;; sub-patterns, when it takes n fields: "sh:point takes 2 fields,
  ;; but the pattern has 1".
  (define (arity-message name n got)
    (format "~s takes ~a, but the pattern has ~a" name (fields-text n)
            (if (= got 0) "none" (number->string got))))

  ;; "no fields", "1 field", "2 fields".
  (define (fields-text n)
    (cond
      [(= n 0) "no fields"]
      [(= n 1) "1 field"]
      [else (format "~a fields" n)]))

  ;; (cons P Q) or (pair P Q), built with ctor. got: the number of
  ;; sub-patterns. ps: the sub-patterns, or none when one is bad. A
  ;; wrong count is reported even when a sub-pattern is bad, as for a
  ;; constructor.
  (define (two-patterns! ctx loc got ps ctor)
    (cond
      [(not (= got 2)) (bad-pattern! ctx loc "cons and pair take two patterns")]
      [ps (match ps
            [(cons p (cons q ())) (some (at loc (ctor p q)))]
            [else (error 'two-patterns! "not two patterns" ps)])]
      [else none]))

  ;; The variables of the pattern p, in order.
  (define (pattern-vars p)
    (match (sx:at-node p)
      [(sx:p_var name) (list (at (sx:at-loc p) name))]
      [(sx:p_con _ _ _ args)
       (append-lists (map pattern-vars args))]
      [(sx:p_cons a b) (append (pattern-vars a) (pattern-vars b))]
      [(sx:p_pair a b) (append (pattern-vars a) (pattern-vars b))]
      [(sx:p_nil) '()]
      [(sx:p_wild) '()])))
