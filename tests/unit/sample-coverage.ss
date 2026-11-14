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

(define (starts-with? str prefix)
  (let ([n (string-length str)] [m (string-length prefix)])
    (and (>= n m) (string=? (substring str 0 m) prefix))))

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

;; The parts of form f that are code.
(define (code-parts f)
  (cond
    [(eq? (car f) 'quote) '()]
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

;; (constructor NAME FUNCTOR FIELD ...) of every type.
(define schema-ctors (apply append (map cdddr schema-types)))

;; Every (field label type) in the schema.
(define schema-fields (apply append (map cdddr schema-ctors)))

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

;;; Rows: each is (name . test). A test that crashes is a FAIL.

;; Some form passes the test.
(define features
  (list
   ;; T01
   (cons "generated lib imported with prefix"
         (lambda ()
           (some-form? (lambda (f)
                         (equal? f '(prefix (ychr ground-types sample_core) core:))))))
   ;; T02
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
         (lambda () (some-form? (head-with? 'define internal-define?))))))

;; A row per name that some form must use, as a value or a call.
(define used-names
  '(datum-symbol datum-number datum-string datum-char datum-pair datum-vector
    datum-null? datum-true? datum-false?
    assq snd eq? char=? string=?))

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
   (cons "not-then-else? wants x in the else"
         (lambda ()
           (and (not-then-else? '(cond [(not x) 1] [else x]))
                (not (not-then-else? '(cond [(not x) 1] [else y]))))))))

(define schema-features
  (list
   (cons "nullary constructor"
         (lambda () (exists (lambda (k) (null? (cdddr k))) schema-ctors)))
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
(run-rows! "rule" rules)
(run-rows! "schema" schema-features)
(run-rows! "text" text-rules)
