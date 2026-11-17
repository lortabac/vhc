;;; Coverage of the sample compiler: does tests/sample use each feature
;;; of spec §2.3, and does it keep the stage rules? Reads every
;;; tests/sample/*.sls with read and looks at the data. One ok/FAIL line
;;; per row.
(import (chezscheme) (tests harness) (tests unit-util))

;;; Reading

(define sample-dir "tests/sample")

(define chr-file "tests/sample/chr/sample_core.chr")

(define schema-file "build/gen/ychr/ground-types/sample_core.schema.scm")

(define (ends-with? str suffix)
  (let ([n (string-length str)] [m (string-length suffix)])
    (and (>= n m) (string=? (substring str (- n m) n) suffix))))

;; Sorted tests/sample/*.sls.
(define sample-files
  (map (lambda (f) (string-append sample-dir "/" f))
       (list-sort string<?
                  (filter (lambda (f) (ends-with? f ".sls"))
                          (directory-list sample-dir)))))

;; Every datum in a file.
(define (read-all path)
  (call-with-input-file path
    (lambda (p)
      (let loop ([acc '()])
        (let ([x (read p)])
          (if (eof-object? x)
              (reverse acc)
              (loop (cons x acc))))))))

;; ((file . forms) ...).
(define corpus (map (lambda (f) (cons f (read-all f))) sample-files))

;; The top-level forms of all files.
(define top-forms (apply append (map cdr corpus)))

;; x and every list inside it, through lists and vectors. Doesn't go
;; inside a quote, but keeps the quote form. Quasiquote is walked.
;; match patterns and case keys are data: only the scrutinee and the
;; clause bodies are walked. [ ] reads as ( ). A list that passes
;; stop? is skipped, with all that is inside it.
(define (walk x stop?)
  (cond
    [(and (pair? x) (stop? x)) '()]
    [(pair? x)
     (cons x (apply append (map (lambda (y) (walk y stop?)) (code-parts x))))]
    [(vector? x)
     (apply append (map (lambda (y) (walk y stop?)) (vector->list x)))]
    [else '()]))

;; The parts of form f that are code. The header of (define (f . params)
;; ...) is not: it doesn't use f. Nor are export and import lists.
(define (code-parts f)
  (cond
    [(memq (car f) '(quote export import)) '()]
    [(and (eq? (car f) 'define) (pair? (cdr f)) (pair? (cadr f)) (symbol? (caadr f)))
     (elements (cddr f))]
    [(and (memq (car f) '(match case)) (pair? (cdr f)))
     (cons (cadr f) (apply append (map clause-body (elements (cddr f)))))]
    [else (elements f)]))

;; A match or case clause without its pattern or keys.
(define (clause-body c)
  (if (pair? c) (elements (cdr c)) '()))

(define (forms-in x) (walk x (lambda (f) #f)))

;; The elements of a list that may be improper.
(define (elements x)
  (cond
    [(pair? x) (cons (car x) (elements (cdr x)))]
    [(null? x) '()]
    [else (list x)]))

(define all-forms (apply append (map forms-in top-forms)))

;; The schema.
(define schema (call-with-input-file schema-file read))

(define schema-types
  (filter (lambda (x) (and (pair? x) (eq? (car x) 'type))) schema))

;; The (constructor ...) entries of a type: after NAME, PARAMS and
;; (scheme T-type?).
(define (ctor-entries t)
  (filter (lambda (x) (and (pair? x) (eq? (car x) 'constructor))) (cdddr t)))

;; (constructor NAME FUNCTOR (scheme ...) FIELD ...) of every type.
(define schema-ctors (apply append (map ctor-entries schema-types)))

;; Every (field label type (scheme ...)) in the schema.
(define schema-fields (apply append (map cddddr schema-ctors)))

;; The text of each .sls file, and of the .chr file.
(define sls-texts (map slurp sample-files))

(define chr-text (slurp chr-file))

(define (lines str)
  (let loop ([i 0] [start 0] [acc '()])
    (cond
      [(= i (string-length str))
       (reverse (cons (substring str start i) acc))]
      [(char=? (string-ref str i) #\newline)
       (loop (+ i 1) (+ i 1) (cons (substring str start i) acc))]
      [else (loop (+ i 1) start acc)])))

;;; Combinators for rows

;; A form whose car is sym.
(define (head? sym)
  (lambda (f) (eq? (car f) sym)))

;; A form whose car is sym, and test passes on it.
(define (head-with? sym test)
  (lambda (f) (and (eq? (car f) sym) (test f))))

;; sym is used in f, as a value or in head position. Patterns, case
;; keys and quotes don't count.
(define (symbol-used? sym)
  (lambda (f) (and (memq sym (code-parts f)) #t)))

;; A quote form whose datum passes test.
(define (quoted? test)
  (lambda (f) (and (eq? (car f) 'quote) (pair? (cdr f)) (test (cadr f)))))

(define (some-form? test) (exists test all-forms))

;; The forms that are not inside a quasiquote template: a (begin ...)
;; in generated code is not a use of begin.
(define code-forms
  (apply append
         (map (lambda (f) (walk f (lambda (g) (eq? (car g) 'quasiquote))))
              top-forms)))

(define (some-code-form? test) (exists test code-forms))

(define (no-form? test) (not (exists test all-forms)))

;;; Rule helpers

(define banned
  '(do define-syntax delay call/cc dynamic-wind eval set-car! set-cdr! unsafe-cast
    with-exception-handler raise-continuable))

;; The parts of (library NAME (export ...) (import ...) BODY ...).
(define (library-imports f) (cdr (cadddr f)))

(define (library-body f) (cddddr f))

;; x has the symbol sym in it, at any depth.
(define (mentions? x sym)
  (cond
    [(pair? x) (or (mentions? (car x) sym) (mentions? (cdr x) sym))]
    [else (eq? x sym)]))

;; (prefix (ychr ground-types X) core:)
(define (good-gen-import? spec)
  (and (list? spec)
       (= (length spec) 3)
       (eq? (car spec) 'prefix)
       (eq? (caddr spec) 'core:)
       (let ([lib (cadr spec)])
         (and (list? lib)
              (= (length lib) 3)
              (eq? (car lib) 'ychr)
              (eq? (cadr lib) 'ground-types)
              (symbol? (caddr lib))))))

(define (bad-gen-imports? f)
  (exists (lambda (spec)
            (and (mentions? spec 'ground-types) (not (good-gen-import? spec))))
          (library-imports f)))

(define (ends-with-else? f)
  (let ([clauses (cdr f)])
    (and (pair? clauses)
         (let ([last-clause (car (last-pair clauses))])
           (and (pair? last-clause) (eq? (car last-clause) 'else))))))

;; (if a b): no else arm.
(define (one-armed-if? f)
  (and (eq? (car f) 'if) (= (length f) 3)))

;; A call that does work: x!, output, a new hashtable or box.
(define (effect-call? f)
  (let ([head (car f)])
    (and (symbol? head)
         (let ([name (symbol->string head)])
           (or (ends-with? name "!")
               (and (memq head '(display printf write newline box)) #t)
               (and (starts-with? name "make-") (ends-with? name "hashtable")))))))

;; The forms that top-level form f runs at load time: those in the
;; value of (define x value), outside any lambda.
(define (load-time-forms f)
  (if (and (pair? f) (eq? (car f) 'define) (pair? (cdr f)) (symbol? (cadr f))
           (pair? (cddr f)))
      (walk (caddr f) (lambda (g) (and (memq (car g) '(lambda case-lambda)) #t)))
      '()))

(define libraries (filter (lambda (f) (and (pair? f) (eq? (car f) 'library))) top-forms))

(define (top-def? f)
  (and (pair? f) (memq (car f) '(define define-record-type)) #t))

;; Field type t, as the schema writes it, is (head ...).
(define (type-head? t head)
  (and (pair? t) (eq? (car t) head)))

(define (field-type f) (caddr f))

(define (some-field? test)
  (exists (lambda (f) (test (field-type f))) schema-fields))

;; t is a type of this module: sample_core:x or (sample_core:x ...).
(define (own-type? t)
  (let ([name (if (pair? t) (car t) t)])
    (and (symbol? name) (starts-with? (symbol->string name) "sample_core:"))))

;; A case with at least one clause with keys, and all keys pass test.
;; The else clause has none.
(define (case-keys? test)
  (lambda (f)
    (let ([keyed (filter (lambda (c) (and (pair? c) (not (eq? (car c) 'else))))
                         (cddr f))])
      (and (pair? keyed)
           (for-all (lambda (c) (and (list? (car c)) (for-all test (car c)))) keyed)))))

;; A list of improper pairs: ((a . 1) (b . 2)).
(define (alist-datum? x)
  (and (pair? x)
       (list? x)
       (for-all (lambda (e) (and (pair? e) (not (list? e)))) x)))

;; (define x (list (pair ...) ...)).
(define (pair-alist-define? f)
  (and (pair? f) (eq? (car f) 'define) (pair? (cdr f)) (symbol? (cadr f))
       (pair? (cddr f))
       (let ([value (caddr f)])
         (and (pair? value) (eq? (car value) 'list) (pair? (cdr value))
              (for-all (lambda (x) (and (pair? x) (eq? (car x) 'pair))) (cdr value))))))

;; A cond clause [e => f].
(define (arrow-clause? c)
  (and (list? c) (= (length c) 3) (eq? (cadr c) '=>)))

;; (cond [(not x) ...] ... [else ... x ...]).
(define (not-then-else? f)
  (let ([clauses (cdr f)])
    (and (pair? clauses)
         (pair? (car clauses))
         (pair? (car (last-pair clauses)))
         (let ([test (car (car clauses))])
           (and (list? test) (= (length test) 2) (eq? (car test) 'not)
                (symbol? (cadr test))
                (let ([last-clause (car (last-pair clauses))])
                  (and (eq? (car last-clause) 'else)
                       (mentions? (cdr last-clause) (cadr test)))))))))

;; (and x ... x ...): the first argument is a variable that a later one uses.
(define (refining-and? f)
  (and (pair? (cdr f))
       (symbol? (cadr f))
       (exists (lambda (a) (mentions? a (cadr f))) (cddr f))))

;; (define (f ...) ... (define ...) ...).
(define (internal-define? f)
  (and (pair? (cdr f))
       (pair? (cadr f))
       (exists (lambda (x) (and (pair? x) (eq? (car x) 'define))) (cddr f))))

;;; Helpers for match, tests and bodies

;; The patterns of match form f, but not else.
(define (match-patterns f)
  (map car (filter (lambda (c) (and (pair? c) (not (eq? (car c) 'else))))
                   (elements (cddr f)))))

(define (all-patterns)
  (apply append (map match-patterns (filter (head? 'match) all-forms))))

;; p, or a list inside it, passes test.
(define (pattern-has? test p)
  (or (test p)
      (and (pair? p) (exists (lambda (q) (pattern-has? test q)) (elements p)))))

(define (some-pattern? test)
  (exists (lambda (p) (pattern-has? test p)) (all-patterns)))

;; A constructor pattern with a constructor pattern as an argument.
(define (nested-pattern? p)
  (and (pair? p) (symbol? (car p)) (exists pair? (elements (cdr p)))))

;; (C): a constructor with no fields.
(define (nullary-pattern? p)
  (and (pair? p) (symbol? (car p)) (null? (cdr p))))

;; A (core:app (core:lit _) _) clause, then a (core:app f args) clause,
;; in a match with no else.
(define (lit-then-app? f)
  (let ([ps (match-patterns f)])
    (define (lit-app? p)
      (and (list? p) (= (length p) 3) (eq? (car p) 'core:app)
           (list? (cadr p)) (= (length (cadr p)) 2) (eq? (car (cadr p)) 'core:lit)))
    (define (any-app? p)
      (and (list? p) (= (length p) 3) (eq? (car p) 'core:app)
           (symbol? (cadr p)) (symbol? (caddr p))))
    (and (= (length ps) (length (cddr f)))
         (let ([tail (memp lit-app? ps)])
           (and tail (exists any-app? (cdr tail)) #t)))))

;; The tests of form f: of if, when, unless, assert and cond clauses.
;; The parts of and, or and not are tests too.
(define (test-positions f)
  (define (with-parts t)
    (if (and (pair? t) (memq (car t) '(and or not)))
        (cons t (apply append (map with-parts (cdr t))))
        (list t)))
  (let ([tests (cond
                 [(and (memq (car f) '(if when unless assert)) (pair? (cdr f)))
                  (list (cadr f))]
                 [(eq? (car f) 'cond)
                  (map car (filter (lambda (c) (and (pair? c) (not (eq? (car c) 'else))))
                                   (cdr f)))]
                 [else '()])])
    (apply append (map with-parts tests))))

;; A body with (assert x), not last, and x in a later form.
(define (assert-then-use? f)
  (let loop ([xs (elements f)])
    (cond
      [(or (null? xs) (null? (cdr xs))) #f]
      [(and (pair? (car xs)) (eq? (caar xs) 'assert) (pair? (cdar xs))
            (symbol? (cadar xs)))
       (or (exists (lambda (g) (mentions? g (cadar xs))) (cdr xs))
           (loop (cdr xs)))]
      [else (loop (cdr xs))])))

;; (define (f . rest) ... (apply g ... rest) ...).
(define (rest-define? f)
  (and (eq? (car f) 'define) (pair? (cdr f)) (pair? (cadr f))
       (symbol? (cdr (cadr f)))
       (let ([rest (cdr (cadr f))])
         (exists (lambda (g)
                   (and (eq? (car g) 'apply) (eq? (car (last-pair g)) rest)))
                 (apply append (map forms-in (cddr f)))))))

;; A case-lambda with two clauses, of n and n+1 params.
(define (optional-case-lambda? f)
  (let ([ns (map (lambda (c) (length (car c))) (cdr f))])
    (and (= (length ns) 2) (= (cadr ns) (+ (car ns) 1)))))

;; (define-record-type name (fields ... (mutable x) ...) (sealed #t)).
(define (mutable-sealed-record? f)
  (and (= (length f) 4)
       (let ([clause (caddr f)])
         (and (pair? clause) (eq? (car clause) 'fields)
              (exists (lambda (x) (and (pair? x) (eq? (car x) 'mutable))) (cdr clause))))
       (equal? (cadddr f) '(sealed #t))))

;;; Helpers for quasiquote, match on a type, values

;; The template of quasiquote form f.
(define (template f) (cadr f))

;; x has a vector in it, at any depth.
(define (has-vector? x)
  (cond
    [(pair? x) (or (has-vector? (car x)) (has-vector? (cdr x)))]
    [else (vector? x)]))

;; A list with sym somewhere after its head: (a unquote b) is `(a . ,b).
(define (sym-after-head? sym)
  (lambda (f) (and (memq sym (elements (cdr f))) #t)))

;; A match form with a clause [(ctor v) `,(wrap v)]: v goes in as a
;; datum. wrap puts the unquote in a bigger template, or is the identity.
(define (unquote-clause? ctor wrap)
  (lambda (f)
    (exists (lambda (c)
              (and (list? c) (= (length c) 2)
                   (list? (car c)) (= (length (car c)) 2)
                   (eq? (caar c) ctor) (symbol? (cadar c))
                   (equal? (cadr c) (list 'quasiquote (wrap (list 'unquote (cadar c)))))))
            (cddr f))))

(define (ctors-of type)
  (let ([t (find (lambda (t) (eq? (cadr t) type)) schema-types)])
    (map (lambda (k) (string->symbol (string-append "core:" (symbol->string (cadr k)))))
         (ctor-entries t))))

;; A match with no else whose patterns are ctors of type, each one at
;; least once.
(define (exhaustive-match-on? type)
  (lambda (f)
    (let ([ps (match-patterns f)] [ctors (ctors-of type)])
      (and (= (length ps) (length (cddr f)))
           (for-all (lambda (p) (and (pair? p) (memq (car p) ctors) #t)) ps)
           (for-all (lambda (k) (exists (lambda (p) (eq? (car p) k)) ps)) ctors)))))

;; The bodies of the clauses of match form f.
(define (clause-bodies f) (apply append (map clause-body (elements (cddr f)))))

(define (body-head? sym)
  (lambda (body) (and (pair? body) (eq? (car body) sym))))

;; The names of the top-level (define (f ...) ...) that have values in
;; them.
(define values-helpers
  (map caadr
       (filter (lambda (f)
                 (and (pair? f) (eq? (car f) 'define) (pair? (cdr f)) (pair? (cadr f))
                      (exists (head? 'values) (apply append (map forms-in (cddr f))))))
               (apply append (map library-body libraries)))))

;; (let-values ([(a b) (f ...)]) ...) with f in names.
(define (let-values-of? names)
  (lambda (f)
    (and (pair? (cdr f)) (list? (cadr f))
         (exists (lambda (b)
                   (and (list? b) (= (length b) 2) (pair? (cadr b))
                        (memq (car (cadr b)) names) #t))
                 (cadr f)))))

;; (define (f p ...) `(... ,p ...)): a top-level helper that takes a datum.
(define (datum-helper? f)
  (and (pair? f) (eq? (car f) 'define) (pair? (cdr f)) (pair? (cadr f))
       (list? (cddr f)) (= (length (cddr f)) 1)
       (let ([body (caddr f)] [params (cdr (cadr f))])
         (and (pair? body) (eq? (car body) 'quasiquote) (list? params)
              (pair? params)
              (for-all (lambda (p) (mentions? body p)) params)))))

;; (define x '#(...)), and (vector-ref x ...) somewhere.
(define (quoted-vector-define? f)
  (and (pair? f) (eq? (car f) 'define) (pair? (cdr f)) (symbol? (cadr f))
       (pair? (cddr f))
       (let ([value (caddr f)] [name (cadr f)])
         (and (pair? value) (eq? (car value) 'quote) (vector? (cadr value))
              (some-form? (head-with? 'vector-ref (lambda (g) (eq? (cadr g) name))))))))

;;; Helpers for the driver

;; The forms of one corpus entry, (file . forms).
(define (file-forms entry) (apply append (map forms-in (cdr entry))))

;; The files with a form that passes test.
(define (files-with test)
  (map car (filter (lambda (entry) (exists test (file-forms entry))) corpus)))

(define (driver-file? file) (ends-with? file "/driver.sls"))

;; (cond ... [test ... (letrec ...) ...] ...).
(define (letrec-in-cond? f)
  (exists (lambda (c)
            (and (pair? c)
                 (exists (lambda (x) (and (pair? x) (eq? (car x) 'letrec)))
                         (elements (cdr c)))))
          (elements (cdr f))))

;; (guard (c clause ...) body ...) with no else clause.
(define (guard-without-else? f)
  (and (pair? (cdr f)) (pair? (cadr f))
       (not (exists (lambda (c) (and (pair? c) (eq? (car c) 'else)))
                    (elements (cdadr f))))))

;; The names of the top-level (define x (make-parameter ...)) in forms.
(define (parameter-names forms)
  (map cadr
       (filter (lambda (f)
                 (and (pair? f) (eq? (car f) 'define) (pair? (cdr f)) (symbol? (cadr f))
                      (pair? (cddr f)) (pair? (caddr f))
                      (eq? (car (caddr f)) 'make-parameter)))
               forms)))

;; A call (x) of one of names, with no arguments.
(define (no-arg-call-of? names)
  (lambda (f) (and (null? (cdr f)) (memq (car f) names) #t)))

;; The (only ...) imports of all libraries.
(define (only-imports)
  (filter (lambda (spec) (and (pair? spec) (eq? (car spec) 'only)))
          (apply append (map library-imports libraries))))

(define (sample-library? lib)
  (and (list? lib) (>= (length lib) 2) (eq? (car lib) 'tests) (eq? (cadr lib) 'sample)))

;;; Helpers for forms, quotes, parameters, imports

;; (define (f ...) ...)
(define (function-define? f)
  (and (pair? (cdr f)) (pair? (cadr f))))

;; (define x ...)
(define (variable-define? f)
  (and (pair? (cdr f)) (symbol? (cadr f))))

;; (let ([x e] ...) body), not a named let.
(define (plain-let? f)
  (and (pair? (cdr f)) (list? (cadr f))))

;; A quoted list of two elements or more, none a pair: '(+ - *).
(define (flat-list-datum? x)
  (and (list? x)
       (>= (length x) 2)
       (for-all (lambda (e) (not (pair? e))) x)))

;; (values a b ...) with two results or more.
(define (multi-values? f)
  (>= (length f) 3))

;; A pattern with a variable as a field: (core:ref name _).
(define (variable-pattern? p)
  (and (pair? p)
       (exists (lambda (a) (and (symbol? a) (not (eq? a '_)))) (cdr (elements p)))))

;; A parameterize that sets one of names.
(define (parameterize-of? names)
  (lambda (f)
    (and (pair? (cdr f)) (list? (cadr f))
         (exists (lambda (b) (and (pair? b) (memq (car b) names) #t)) (cadr f)))))

;; An import spec that is (except ...) or (rename ...), maybe inside a
;; prefix or only. The library (tests sample rename) is not one.
(define (bad-import-spec? spec)
  (and (pair? spec)
       (or (and (memq (car spec) '(except rename)) #t)
           (and (memq (car spec) '(prefix only)) (pair? (cdr spec))
                (bad-import-spec? (cadr spec))))))

;;; Rows: each is (name . test). A test that crashes is a FAIL.

;; Some form passes the test.
(define features
  (list
   (cons "generated lib imported with prefix"
         (lambda ()
           (exists (lambda (lib)
                     (and (member '(prefix (ychr ground-types sample_core) core:)
                                  (library-imports lib))
                          #t))
                   libraries)))
   (cons "case on symbols"
         (lambda () (some-form? (head-with? 'case (case-keys? symbol?)))))
   (cons "case on chars"
         (lambda () (some-form? (head-with? 'case (case-keys? char?)))))
   (cons "'sym" (lambda () (some-form? (quoted? symbol?))))
   (cons "'()" (lambda () (some-form? (quoted? null?))))
   (cons "quoted alist" (lambda () (some-form? (quoted? alist-datum?))))
   (cons "top-level alist built with pair"
         (lambda ()
           (exists (lambda (lib) (exists pair-alist-define? (library-body lib)))
                   libraries)))
   (cons "cond with =>"
         (lambda ()
           (some-form? (head-with? 'cond (lambda (f) (exists arrow-clause? (cdr f)))))))
   (cons "(cond [(not x) ...] [else ... x])"
         (lambda () (some-form? (head-with? 'cond not-then-else?))))
   (cons "if on a variable"
         (lambda ()
           (some-form? (head-with? 'if (lambda (f) (symbol? (cadr f)))))))
   (cons "and that refines" (lambda () (some-form? (head-with? 'and refining-and?))))
   (cons "named let"
         (lambda ()
           (some-form?
            (head-with? 'let (lambda (f) (and (pair? (cdr f)) (symbol? (cadr f))))))))
   (cons "let*" (lambda () (some-form? (head? 'let*))))
   (cons "internal define"
         (lambda () (some-form? (head-with? 'define internal-define?))))
   (cons "define-record-type with mutable and sealed"
         (lambda () (some-form? (head-with? 'define-record-type mutable-sealed-record?))))
   (cons "match with a nested pattern" (lambda () (some-pattern? nested-pattern?)))
   (cons "_ in a pattern" (lambda () (some-pattern? (lambda (p) (eq? p '_)))))
   (cons "match with else"
         (lambda ()
           (some-form? (head-with? 'match
                                   (lambda (f)
                                     (< (length (match-patterns f))
                                        (length (cddr f))))))))
   (cons "nullary pattern (C)" (lambda () (some-pattern? nullary-pattern?)))
   (cons "() pattern" (lambda () (exists null? (all-patterns))))
   (cons "(cons p q) pattern"
         (lambda () (some-pattern? (lambda (p) (and (pair? p) (eq? (car p) 'cons))))))
   (cons "(cons (pair k v) rest) pattern"
         (lambda ()
           (some-pattern? (lambda (p)
                            (and (pair? p) (eq? (car p) 'cons) (pair? (cdr p))
                                 (pair? (cadr p)) (eq? (car (cadr p)) 'pair))))))
   (cons "lit app clause, then a generic app clause, no else"
         (lambda () (some-form? (head-with? 'match lit-then-app?))))
   (cons "set!" (lambda () (some-form? (head? 'set!))))
   (cons "assert refines the rest of a body" (lambda () (some-form? assert-then-use?)))
   (cons "(assert (core:expr-type? ...))"
         (lambda ()
           (some-form? (head-with? 'assert
                                   (lambda (f)
                                     (and (pair? (cadr f))
                                          (eq? (car (cadr f)) 'core:expr-type?)))))))
   (cons "when on a variable"
         (lambda () (some-form? (head-with? 'when (lambda (f) (symbol? (cadr f)))))))
   (cons "unless" (lambda () (some-form? (head? 'unless))))
   (cons "(or x default)"
         (lambda ()
           (some-form? (head-with? 'or (lambda (f) (and (= (length f) 3)
                                                         (symbol? (cadr f))))))))
   (cons "(or (f a) (f b))"
         (lambda ()
           (some-form? (head-with? 'or
                                   (lambda (f)
                                     (and (= (length f) 3)
                                          (pair? (cadr f)) (pair? (caddr f))
                                          (eq? (car (cadr f)) (car (caddr f)))))))))
   (cons "or in a test position"
         (lambda ()
           (some-form? (lambda (f)
                         (exists (lambda (t) (and (pair? t) (eq? (car t) 'or)))
                                 (test-positions f))))))
   (cons "(or (not x) (p x))"
         (lambda ()
           (some-form? (head-with? 'or
                                   (lambda (f)
                                     (and (= (length f) 3)
                                          (pair? (cadr f)) (eq? (car (cadr f)) 'not)
                                          (symbol? (cadr (cadr f)))
                                          (mentions? (caddr f) (cadr (cadr f)))))))))
   (cons "(some? (memq ...))"
         (lambda ()
           (some-form? (head-with? 'some?
                                   (lambda (f)
                                     (and (pair? (cadr f))
                                          (eq? (car (cadr f)) 'memq)))))))
   (cons "case-lambda with an optional argument"
         (lambda () (some-form? (head-with? 'case-lambda optional-case-lambda?))))
   (cons "rest parameter and apply to it" (lambda () (some-form? rest-define?)))
   (cons "(apply string-append ...)"
         (lambda ()
           (some-form? (head-with? 'apply (lambda (f) (eq? (cadr f) 'string-append))))))
   (cons "case on numbers"
         (lambda () (some-form? (head-with? 'case (case-keys? number?)))))
   (cons "(void)" (lambda () (some-form? (lambda (f) (equal? f '(void))))))
   (cons "error with two irritants"
         (lambda () (some-form? (head-with? 'error (lambda (f) (>= (length f) 5))))))
   (cons "format with two arguments"
         (lambda () (some-form? (head-with? 'format (lambda (f) (>= (length f) 4))))))
   (cons "hashtable keys sorted"
         (lambda ()
           (some-form? (head-with? 'sort (lambda (f) (mentions? f 'hashtable-keys))))))
   (cons "quasiquote with no unquote"
         (lambda ()
           (some-form? (head-with? 'quasiquote
                                   (lambda (f)
                                     (let ([t (template f)])
                                       (not (or (mentions? t 'unquote)
                                                (mentions? t 'unquote-splicing)))))))))
   (cons ",x of a number, string, char, bool"
         (lambda ()
           (for-all (lambda (ctor)
                      (some-form?
                       (head-with? 'match (unquote-clause? ctor (lambda (x) x)))))
                    '(core:num core:str core:ch core:truth))))
   (cons ",x of a symbol, in a quote"
         (lambda ()
           (some-form? (head-with? 'match
                                   (unquote-clause? 'core:sym
                                                    (lambda (x) (list 'quote x)))))))
   (cons "`,name"
         (lambda ()
           (some-form? (head-with? 'quasiquote
                                   (lambda (f)
                                     (let ([t (template f)])
                                       (and (pair? t) (eq? (car t) 'unquote)
                                            (symbol? (cadr t)))))))))
   (cons ",@xs" (lambda () (some-form? (head? 'unquote-splicing))))
   (cons ",x after a dot" (lambda () (some-form? (sym-after-head? 'unquote))))
   (cons "a top-level helper that takes a datum"
         (lambda ()
           (exists (lambda (lib) (exists datum-helper? (library-body lib))) libraries)))
   (cons "top-level quoted vector read with vector-ref"
         (lambda ()
           (exists (lambda (lib) (exists quoted-vector-define? (library-body lib)))
                   libraries)))
   (cons "exhaustive match on op, no else"
         (lambda () (some-form? (head-with? 'match (exhaustive-match-on? 'op)))))
   (cons "exhaustive match on expr, no else"
         (lambda () (some-form? (head-with? 'match (exhaustive-match-on? 'expr)))))
   (cons "a values helper, taken apart by let-values"
         (lambda ()
           (some-form? (head-with? 'let-values (let-values-of? values-helpers)))))
   (cons "error in a match arm next to a values arm"
         (lambda ()
           (some-form? (head-with? 'match
                                   (lambda (f)
                                     (let ([bodies (clause-bodies f)])
                                       (and (exists (body-head? 'error) bodies)
                                            (exists (body-head? 'values) bodies))))))))
   (cons "(fold-left + 0 ...)"
         (lambda ()
           (some-form? (head-with? 'fold-left
                                   (lambda (f)
                                     (and (eq? (cadr f) '+) (eqv? (caddr f) 0)))))))
   (cons "(sort < ...)"
         (lambda () (some-form? (head-with? 'sort (lambda (f) (eq? (cadr f) '<))))))
   (cons "map over two lists"
         (lambda () (some-form? (head-with? 'map (lambda (f) (= (length f) 4))))))
   (cons "letrec in a cond clause"
         (lambda () (some-form? (head-with? 'cond letrec-in-cond?))))
   (cons "guard with no else"
         (lambda () (some-form? (head-with? 'guard guard-without-else?))))
   (cons "make-parameter with one argument"
         (lambda ()
           (some-form? (head-with? 'make-parameter (lambda (f) (= (length f) 2))))))
   (cons "a parameter called with no arguments"
         (lambda ()
           (let ([names (parameter-names (apply append (map library-body libraries)))])
             (and (pair? names) (some-form? (no-arg-call-of? names))))))
   (cons "begin in an if arm"
         (lambda ()
           (some-form? (head-with? 'if
                                   (lambda (f) (exists (body-head? 'begin) (cddr f)))))))
   (cons "(for-each display ...)"
         (lambda ()
           (some-form? (head-with? 'for-each (lambda (f) (eq? (cadr f) 'display))))))
   (cons "one only import, of a (tests sample ...) library"
         (lambda ()
           (let ([specs (only-imports)])
             (and (= (length specs) 1) (sample-library? (cadr (car specs)))))))
   (cons "quoted alist with string keys"
         (lambda ()
           (some-form? (quoted? (lambda (x)
                                  (and (alist-datum? x)
                                       (for-all (lambda (e) (string? (car e))) x)))))))
   (cons "count-if used in two files or more"
         (lambda () (>= (length (files-with (symbol-used? 'count-if))) 2)))
   (cons "map-in-order used in two files or more"
         (lambda () (>= (length (files-with (symbol-used? 'map-in-order))) 2)))
   (cons "define of a function"
         (lambda () (some-code-form? (head-with? 'define function-define?))))
   (cons "define of a variable"
         (lambda () (some-code-form? (head-with? 'define variable-define?))))
   (cons "let (not named)" (lambda () (some-code-form? (head-with? 'let plain-let?))))
   (cons "quoted flat list" (lambda () (some-form? (quoted? flat-list-datum?))))
   (cons "values with two results"
         (lambda () (some-form? (head-with? 'values multi-values?))))
   (cons "variable in a pattern" (lambda () (some-pattern? variable-pattern?)))
   (cons "parameterize of a parameter"
         (lambda ()
           (let ([names (parameter-names (apply append (map library-body libraries)))])
             (and (pair? names)
                  (some-form? (head-with? 'parameterize (parameterize-of? names)))))))))

;; A row per form that some code must use, by its keyword.
(define used-forms
  '(lambda begin if cond case and or quote assert))

(define form-features
  (map (lambda (name)
         (cons (format "form ~a used" name)
               (lambda () (some-code-form? (head? name)))))
       used-forms))

;; quasiquote is a form too, and it is walked by the unquote rows.
(define quasiquote-feature
  (cons "form quasiquote used" (lambda () (some-form? (head? 'quasiquote)))))

;; A row per name that some form must use, as a value or a call.
(define used-names
  '(datum-symbol datum-number datum-string datum-char datum-pair datum-vector
    datum-null? datum-true? datum-false?
    assq snd eq? char=? string=?
    make-eq-hashtable hashtable-set! hashtable-lookup hashtable-copy hashtable-keys
    sort set-box! unbox for-each core:binding-with-value = core:hole core:ty_unknown
    count-if vector-ref let-values
    open-string-input-port get-datum/eof eof-datum? message-condition? display-condition
    lexical-violation? string->number printf call-with-string-output-port
    read-file->string core:diag-with-severity core:error? core:warning?
    parameterize let*-values letrec
    some none some? pair fst))

(define name-features
  (map (lambda (name)
         (cons (format "~a used" name)
               (lambda () (some-form? (symbol-used? name)))))
       used-names))

;; No form passes the test.
(define rules
  (list
   (cons "no banned form in head position"
         (lambda () (no-form? (lambda (f) (and (memq (car f) banned) #t)))))
   (cons "ground-types imported as (prefix ... core:)"
         (lambda () (no-form? (head-with? 'library bad-gen-imports?))))
   (cons "no one-armed if"
         (lambda () (no-form? one-armed-if?)))
   (cons "cond ends with else"
         (lambda () (no-form? (head-with? 'cond (lambda (f) (not (ends-with-else? f)))))))
   (cons "case ends with else"
         (lambda () (no-form? (head-with? 'case (lambda (f) (not (ends-with-else? f)))))))
   (cons "library body only defines"
         (lambda ()
           (no-form? (head-with? 'library
                                 (lambda (f)
                                   (not (for-all top-def? (library-body f))))))))
   (cons "no ,@ after a dot" (lambda () (no-form? (sym-after-head? 'unquote-splicing))))
   (cons "no vector in a quasiquote"
         (lambda ()
           (no-form? (head-with? 'quasiquote (lambda (f) (has-vector? (template f)))))))
   (cons "no quasiquote in a quasiquote"
         (lambda ()
           (no-form? (head-with? 'quasiquote
                                 (lambda (f) (mentions? (template f) 'quasiquote))))))
   (cons "one library form per file"
         (lambda ()
           (for-all (lambda (entry)
                      (let ([forms (cdr entry)])
                        (and (= (length forms) 1)
                             (pair? (car forms))
                             (eq? (caar forms) 'library))))
                    corpus)))
   (cons "no work at load time in a top-level define"
         (lambda ()
           (not (exists (lambda (lib)
                          (exists (lambda (f) (exists effect-call? (load-time-forms f)))
                                  (library-body lib)))
                        libraries))))
   (cons "guard only in driver.sls"
         (lambda () (for-all driver-file? (files-with (head? 'guard)))))
   (cons "printing only in driver.sls"
         (lambda ()
           (for-all driver-file?
                    (files-with (lambda (f)
                                  (exists (lambda (name) ((symbol-used? name) f))
                                          '(printf display write newline put-string)))))))
   ;; Its type isn't fixed: a symbol or a string, and some conditions have none.
   (cons "no condition-who" (lambda () (no-form? (symbol-used? 'condition-who))))
   ;; Its text is a format string, so a ~ in it can crash format.
   (cons "no condition-message or condition-irritants"
         (lambda ()
           (for-all (lambda (name) (no-form? (symbol-used? name)))
                    '(condition-message condition-irritants))))
   ;; Not used on purpose (see tests/sample/README.md).
   (cons "no unsafe-cast, even as a value"
         (lambda () (no-form? (symbol-used? 'unsafe-cast))))
   (cons "no raise" (lambda () (no-form? (symbol-used? 'raise))))
   (cons "no slot-or" (lambda () (no-form? (symbol-used? 'slot-or))))
   (cons "no datum-annotation"
         (lambda () (no-form? (symbol-used? 'datum-annotation))))
   (cons "no other port wrapper"
         (lambda ()
           (for-all (lambda (name) (no-form? (symbol-used? name)))
                    '(get-char-opt lookahead-char-opt get-line-opt get-u8-opt
                      get-annotated-datum-opt))))
   (cons "no fasl-read" (lambda () (no-form? (symbol-used? 'fasl-read))))
   (cons "no except or rename import"
         (lambda ()
           (not (exists (lambda (lib) (exists bad-import-spec? (library-imports lib)))
                        libraries))))))

;; Tests of the walk itself, on small inline data.
(define self-tests
  (list
   (cons "a pattern is not a use"
         (lambda ()
           (not (exists (symbol-used? 'core:hole)
                        (forms-in '(match e [(core:hole) 1] [else 2]))))))
   (cons "a value is a use"
         (lambda ()
           (exists (symbol-used? 'core:hole)
                   (forms-in '(match e [(core:hole) core:hole] [else 2])))))
   (cons "case keys are not code"
         (lambda ()
           (not (exists one-armed-if?
                        (forms-in '(case x [(if lambda let) 1] [else 2]))))))
   (cons "case bodies are code"
         (lambda ()
           (exists one-armed-if? (forms-in '(case x [(a) (if a b)] [else 2])))))
   (cons "load time stops at lambda"
         (lambda ()
           (and (exists effect-call? (load-time-forms '(define t (make-eq-hashtable))))
                (not (exists effect-call?
                             (load-time-forms '(define f (lambda () (box 0))))))
                (null? (load-time-forms '(define (f) (display 1)))))))
   (cons "case-keys? looks at every clause"
         (lambda ()
           (and ((case-keys? char?) '(case c [(#\a) 1] [else 2]))
                (not ((case-keys? char?) '(case c [(#\a) 1] [(b) 2] [else 3])))
                (not ((case-keys? char?) '(case c [else 1])))
                (not ((case-keys? char?) '(case c))))))
   (cons "alist-datum? wants improper pairs"
         (lambda ()
           (and (alist-datum? '((a . 1) (b . 2)))
                (not (alist-datum? '((a 1))))
                (not (alist-datum? '(a b))))))
   (cons "pattern-has? looks inside"
         (lambda ()
           (and (pattern-has? (lambda (p) (eq? p '_)) '(core:app (core:lit _) args))
                (not (pattern-has? (lambda (p) (eq? p '_)) '(core:app f args))))))
   (cons "lit-then-app? wants both clauses and no else"
         (lambda ()
           (let ([lit '[(core:app (core:lit l) a) 1]] [app '[(core:app f a) 2]])
             (and (lit-then-app? (list 'match 'e lit app))
                  (not (lit-then-app? (list 'match 'e lit)))
                  (not (lit-then-app? (list 'match 'e app lit)))
                  (not (lit-then-app? (list 'match 'e lit app '[else 3])))))))
   (cons "test-positions goes into and, or, not"
         (lambda ()
           (and (member '(or a b) (test-positions '(unless (and x (or a b)) 1)))
                (member 'c (test-positions '(cond [(not c) 1] [else 2])))
                (null? (test-positions '(list (or a b)))))))
   (cons "assert-then-use? wants a later use"
         (lambda ()
           (and (assert-then-use? '(let () (assert b) (f b)))
                (not (assert-then-use? '(let () (f b) (assert b))))
                (not (assert-then-use? '(let () (assert b) (f c)))))))
   (cons "rest-define? wants apply of the rest"
         (lambda ()
           (and (rest-define? '(define (f . xs) (apply g xs)))
                (not (rest-define? '(define (f . xs) (apply g ys))))
                (not (rest-define? '(define (f x) (apply g x)))))))
   (cons "not-then-else? wants x in the else"
         (lambda ()
           (and (not-then-else? '(cond [(not x) 1] [else x]))
                (not (not-then-else? '(cond [(not x) 1] [else y]))))))
   (cons "an export or import list is not a use"
         (lambda ()
           (not (exists (symbol-used? 'f)
                        (forms-in '(library (a) (export f) (import (only (b) f))
                                     (define x 1)))))))
   (cons "a define header is not a use"
         (lambda ()
           (and (not (exists (symbol-used? 'f) (forms-in '(define (f x) x))))
                (exists (symbol-used? 'f) (forms-in '(define (g x) (f x)))))))
   (cons "sym-after-head? finds ,x after a dot"
         (lambda ()
           (and (exists (sym-after-head? 'unquote) (forms-in '`(,h . ,a)))
                (not (exists (sym-after-head? 'unquote) (forms-in '`(,h ,a))))
                (exists (sym-after-head? 'unquote-splicing) (forms-in '`(a . ,@b)))
                (not (exists (sym-after-head? 'unquote-splicing) (forms-in '`(a ,@b)))))))
   (cons "a quasiquote in a quasiquote is found"
         (lambda ()
           (let ([nested? (lambda (f) (mentions? (template f) 'quasiquote))])
             (and (nested? '`(a ,(f `b)))
                  (not (nested? '`(a ,(f b))))))))
   (cons "has-vector? looks inside"
         (lambda () (and (has-vector? '(a (b #(1)))) (not (has-vector? '(a (b)))))))
   (cons "exhaustive-match-on? wants every ctor and no else"
         (lambda ()
           (let ([ops '([(core:add) 0] [(core:sub) 1] [(core:mul) 2] [(core:less) 3])])
             (and ((exhaustive-match-on? 'op)
                   (cons* 'match 'o (append ops '([(core:num_eq) 4]))))
                  (not ((exhaustive-match-on? 'op) (cons* 'match 'o ops)))
                  (not ((exhaustive-match-on? 'op)
                        (cons* 'match 'o (append ops '([else 4])))))))))
   (cons "letrec-in-cond? looks in clause bodies only"
         (lambda ()
           (and (letrec-in-cond? '(cond [a (letrec ([f g]) f)] [else 1]))
                (not (letrec-in-cond? '(cond [a (let () (letrec ([f g]) f))] [else 1])))
                (not (letrec-in-cond? '(cond [a 1] [else 2]))))))
   (cons "a parameter call has no arguments"
         (lambda ()
           (let ([names (parameter-names '((define p (make-parameter 1)) (define q 2)))])
             (and (equal? names '(p))
                  ((no-arg-call-of? names) '(p))
                  (not ((no-arg-call-of? names) '(p 1)))
                  (not ((no-arg-call-of? names) '(q)))))))
   (cons "function-define? and variable-define? tell the defines apart"
         (lambda ()
           (and (function-define? '(define (f x) x))
                (not (function-define? '(define f 1)))
                (variable-define? '(define f 1))
                (not (variable-define? '(define (f x) x))))))
   (cons "plain-let? is not a named let"
         (lambda ()
           (and (plain-let? '(let ([x 1]) x))
                (not (plain-let? '(let loop ([x 1]) x))))))
   (cons "flat-list-datum? wants two atoms or more"
         (lambda ()
           (and (flat-list-datum? '(+ - *))
                (not (flat-list-datum? '(+)))
                (not (flat-list-datum? '((a . 1) (b . 2))))
                (not (flat-list-datum? '(a (b)))))))
   (cons "multi-values? wants two results"
         (lambda ()
           (and (multi-values? '(values 1 2))
                (not (multi-values? '(values 1))))))
   (cons "variable-pattern? wants a variable field"
         (lambda ()
           (and (variable-pattern? '(core:ref name _))
                (not (variable-pattern? '(core:lit _)))
                (not (variable-pattern? '(core:hole))))))
   (cons "parameterize-of? wants a known parameter"
         (lambda ()
           (and ((parameterize-of? '(p)) '(parameterize ([p 1]) 2))
                (not ((parameterize-of? '(p)) '(parameterize ([q 1]) 2)))
                (not ((parameterize-of? '()) '(parameterize () 2))))))
   (cons "bad-import-spec? sees except and rename, not a library name"
         (lambda ()
           (and (bad-import-spec? '(except (a b) f))
                (bad-import-spec? '(rename (a b) (f g)))
                (bad-import-spec? '(prefix (rename (a b) (f g)) p:))
                (not (bad-import-spec? '(tests sample rename)))
                (not (bad-import-spec? '(only (a b) f))))))
   (cons "code-form rows skip a quasiquote template"
         (lambda ()
           (let ([forms (apply append
                               (map (lambda (f)
                                      (walk f (lambda (g) (eq? (car g) 'quasiquote))))
                                    '((define (f x) `(begin ,x))
                                      (define (g) (if a b c)))))])
             (and (exists (head? 'if) forms)
                  (not (exists (head? 'begin) forms))))))
   (cons "form rows find a head"
         (lambda ()
           (and (exists (head? 'lambda) (forms-in '(define f (lambda (x) x))))
                (not (exists (head? 'lambda) (forms-in '(define f (quote lambda))))))))
   (cons "guard-without-else? sees an else"
         (lambda ()
           (and (guard-without-else? '(guard (c [(p? c) 1]) 2))
                (not (guard-without-else? '(guard (c [(p? c) 1] [else 3]) 2))))))))

(define schema-features
  (list
   (cons "nullary constructor"
         (lambda () (exists (lambda (k) (null? (cddddr k))) schema-ctors)))
   (cons "parametric type"
         (lambda () (exists (lambda (t) (pair? (caddr t))) schema-types)))
   (cons "nested type" (lambda () (some-field? own-type?)))
   (cons "box field" (lambda () (some-field? (lambda (t) (type-head? t 'scheme:box)))))
   (cons "opt field" (lambda () (some-field? (lambda (t) (type-head? t 'scheme:opt)))))
   (cons "symbol field" (lambda () (some-field? (lambda (t) (eq? t 'scheme:symbol)))))
   (cons "list field" (lambda () (some-field? (lambda (t) (type-head? t 'list)))))
   (cons "int field" (lambda () (some-field? (lambda (t) (eq? t 'int)))))
   (cons "string field" (lambda () (some-field? (lambda (t) (eq? t 'string)))))
   (cons "bool field" (lambda () (some-field? (lambda (t) (eq? t 'bool)))))
   (cons "every field labelled"
         (lambda () (for-all (lambda (f) (and (cadr f) #t)) schema-fields)))))

(define text-rules
  (list
   (cons "no #!chezscheme"
         (lambda () (not (exists (lambda (s) (contains? s "#!chezscheme")) sls-texts))))
   (cons "a % comment before each chr_type"
         (lambda ()
           (let loop ([prev ""] [rest (lines chr-text)])
             (cond
               [(null? rest) #t]
               [(and (starts-with? (car rest) ":- chr_type")
                     (not (starts-with? prev "%")))
                #f]
               [else (loop (car rest) (cdr rest))]))))))

;;; Running the rows

(define (run-rows! kind rows)
  (for-each (lambda (row)
              (check! (string-append kind ": " (car row))
                      (guard (e [else #f]) ((cdr row)))))
            rows))

(check! "corpus is not empty" (and (pair? sample-files) (pair? all-forms)))
(run-rows! "self" self-tests)
(run-rows! "feature" features)
(run-rows! "feature" name-features)
(run-rows! "feature" form-features)
(run-rows! "feature" (list quasiquote-feature))
(run-rows! "rule" rules)
(run-rows! "schema" schema-features)
(run-rows! "text" text-rules)
