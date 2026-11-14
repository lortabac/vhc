;;; Tests for checker/infer.chr: the types of top-level names and the
;;; type diags of small libraries, through check_library/4.
(import (chezscheme) (tests harness) (vhc std)
        (checker sigs)
        (checker schema)
        (checker scc)
        (only (tests front-end) ast-of)
        (prefix (ychr ground-types sx) sx:)
        (prefix (ychr ground-types sigs) sg:)
        (prefix (ychr ground-types check_diag) diag:)
        (only (ychr runtime) make-var deep-deref ground?)
        (only (ychr generated checker) checker sigs:tell_sigs/1
              checker:check_library/4 checker:top_text_of/3
              checker:any_local/1))

;;; Helpers

(define tables (load-sig-tables "checker/prims"))

;; The facts of the four real tables and of the shapes schema.
(define real-facts
  (append
   (apply append
          (map (lambda (lib)
                 (let ([t (sigs-for-library tables lib)])
                   (append (sig-table-facts t) (sig-table-special-facts t))))
               '((chezscheme) (vhc std) (ychr runtime) (ychr generated checker))))
   (let-values ([(facts msgs) (schema->sigs (read-schema "build/gen" 'shapes))])
     facts)))

;; A library (t) with these imports and body. The body starts at line
;; 2, col 1.
(define (lib-text imports body)
  (string-append "(library (t) (export) (import " imports ")\n" body ")"))

;; "LINE:COL: message".
(define (diag->string d)
  (let ([l (diag:diag-loc d)])
    (format "~a:~a: ~a" (sx:loc-line l) (sx:loc-col l) (diag:diag-message d))))

;; Checks the library with facts. Returns the "name : type" lines of
;; names, the diags as strings, and whether a local fact is left, as
;; one list: (lines diags left?).
(define (run-with facts imports body names)
  (let-values ([(lib diags) (ast-of (lib-text imports body))])
    (unless (and lib (null? diags))
      (error 'run-with "front-end diags" body))
    (let* ([s (checker)]
           [diags-var (make-var s)]
           [iface-var (make-var s)]
           [self (sx:make-o_library '(t))])
      (sigs:tell_sigs/1 s facts)
      (checker:check_library/4 s lib (library-groups lib) diags-var iface-var)
      (let ([ds (deep-deref diags-var)]
            [left (make-var s)])
        (checker:any_local/1 s left)
        (unless (ground? ds) (error 'run-with "diags not ground" ds))
        (list (map (lambda (n)
                     (let ([out (make-var s)])
                       (checker:top_text_of/3 s self n out)
                       (format "~a : ~a" n (deep-deref out))))
                   names)
              (map diag->string ds)
              (deep-deref left))))))

;; run-with on (chezscheme) and the real facts.
(define (run body names)
  (run-with real-facts "(chezscheme)" body names))

;; The types of names, with no diags.
(define (types-of body names)
  (let ([r (run body names)])
    (unless (null? (cadr r)) (error 'types-of "diags" (cadr r)))
    (car r)))

;; The diags of body.
(define (diags-of body)
  (cadr (run body '())))

;;; Functions and literals

(check-equal! "number function" '("f : number → number")
              (types-of "(define (f x) (+ x 1))" '(f)))
(check-equal! "identity" '("id : α → α" "k : α β → α")
              (types-of "(define (id x) x) (define (k x y) x)" '(id k)))
(check-equal! "literals"
              '("s : string" "c : char" "b : bool" "y : symbol" "n : number"
                "e : list(α)")
              (types-of "(define s \"x\") (define c #\\a) (define b #t) (define y 'y)
                         (define n 1) (define e '())"
                        '(s c b y n e)))
(check-equal! "compound quotes are a hole" '("a : α" "v : α")
              (types-of "(define a '(a b)) (define v '#(1))" '(a v)))
(check-equal! "quasiquote is a datum" '("g : α → datum")
              (types-of "(define (g x) `(a ,x ,@x))" '(g)))
(check-equal! "lambda as a value" '("f : string → number")
              (types-of "(define f (lambda (x) (string-length x)))" '(f)))
(check-equal! "no params" '("f : () → number")
              (types-of "(define (f) 1)" '(f)))

;;; Binders

(check-equal! "let, let*, letrec" '("f : number → α")
              (types-of "(define (f x)
                           (let ([y (+ x 1)])
                             (let* ([z y] [w z])
                               (letrec ([ev? (lambda (n) (if (= n 0) #t (od? (- n 1))))]
                                        [od? (lambda (n) (if (= n 0) #f (ev? (- n 1))))])
                                 (ev? w)))))"
                        '(f)))
(check-equal! "named let" '("count : number → α")
              (types-of "(define (count n)
                           (let loop ([i n] [acc '()]) (loop (- i 1) (cons i acc))))"
                        '(count)))
(check-equal! "named let result" '("len : list(α) → number")
              (types-of "(define (len xs)
                           (let loop ([xs xs] [n 0])
                             (if (null? xs) n (loop (cdr xs) (+ n 1)))
                             n))"
                        '(len)))
(check-equal! "internal define" '("f : number → number")
              (types-of "(define (f x) (define y (+ x 1)) (* y 2))" '(f)))
(check-equal! "begin: only the last counts" '("f : string → number")
              (types-of "(define (f x) (begin (string-length x) (+ 1 2)))" '(f)))
(check-equal! "local callee" '("f : (number → α) → α")
              (types-of "(define (f g) (g 1))" '(f)))
(check-equal! "each call through a variable has its own result"
              '("h : (number → α) (number → β) → β")
              (types-of "(define (h g k) (g 1) (k 2))" '(h)))
(check-equal! "mutual recursion" '("ev : number → α" "od : number → α")
              (types-of "(define (ev n) (if (= n 0) #t (od (- n 1))))
                         (define (od n) (if (= n 0) #f (ev (- n 1))))"
                        '(ev od)))
(check-equal! "no generalization yet" '("one : number → number" "f : () → number")
              (types-of "(define (one x) x) (define (f) (one 1))" '(one f)))

;;; Calls of the tables

(check-equal! "rest prim" '("s : string")
              (types-of "(define s (string-append \"a\" \"b\"))" '(s)))
(check-equal! "rest prim, no args" '("s : string")
              (types-of "(define s (string-append))" '(s)))
(check-equal! "rest prim: bad arg"
              '("2:30: this expression has type number, but string was expected")
              (diags-of "(define s (string-append \"a\" 1))"))
(check-equal! "mismatch at the arg"
              '("2:26: this expression has type number, but string was expected")
              (diags-of "(define n (string-length 5))"))
(check-equal! "mismatch at a nested call"
              '("2:49: this expression has type number, but string was expected")
              (diags-of "(define (f) (let ([xs (list 1)]) (string-length (car xs))))"))
(check-equal! "too many args" '("2:11: wrong number of arguments: expected 1, got 2")
              (diags-of "(define x (car '() '()))"))
(check-equal! "too few args for a rest"
              '("2:11: wrong number of arguments: expected at least 2, got 1")
              (diags-of "(define x (char=? #\\a))"))
(check-equal! "own function: too many args"
              '("2:32: wrong number of arguments: expected 1, got 2")
              (diags-of "(define (one x) x) (define (f) (one 1 2))"))
(check-equal! "infinite type" '("2:18: infinite type: α = α → β")
              (diags-of "(define (f x) (x x))"))
(check-equal! "not a function"
              '("2:14: this expression has type number, but α → β was expected")
              (diags-of "(define (f) (1 2))"))
(check-equal! "values where one is expected"
              '("2:16: multiple values where one value is expected")
              (diags-of "(define x (+ 1 (div-and-mod 7 2)))"))
(check-equal! "expected types flow into a lambda, error at the arg"
              '("2:56: this expression has type list(number), but list(string) \
was expected")
              (diags-of
               "(define x (filter (lambda (s) (= (string-length s) 0)) (list 1)))"))
(check-equal! "expected result of a lambda"
              '("2:31: this expression has type number, but bool was expected")
              (diags-of
               "(define x (filter (lambda (s) (string-length s)) (list \"a\")))"))

;;; Scoping: refs point at binder locs

(check-equal! "let shadows a parameter" '("f : number → number")
              (types-of "(define (f x) (let ([x \"a\"]) (string-length x)) (+ x 1))"
                        '(f)))
(check-equal! "let: inits see the outer names" '()
              (diags-of "(define (f) (let ([x 1]) (let ([x \"a\"] [y x]) (+ y 1))))"))
(check-equal! "let*: a name bound twice" '()
              (diags-of "(define (f) (let* ([x 1] [x \"a\"]) (string-length x)))"))
(check-equal! "inner lambda shadows a parameter" '("f : number → number")
              (types-of "(define (f x) (lambda (x) (string-length x)) (+ x 1))" '(f)))
(check-equal! "a local shadows an import" '("f : (number → α) → α")
              (types-of "(define (f car) (car 1))" '(f)))
(check-equal! "named let: inits are outside the loop" '("f : string → number")
              (types-of "(define (f n) (let loop ([n (string-length n)]) (+ n 1)))" '(f)))
(check-equal! "internal defines refer forward" '("f : number → number")
              (types-of "(define (f x) (define (g) (h 1)) (define (h y) (+ y x)) (g))"
                        '(f)))
(check-equal! "the last expression of a let body gets the expected type"
              '("2:41: this expression has type number, but string was expected")
              (diags-of "(define (f) (string-length (let ([y 1]) y)))"))
(check-equal! "no local is left after check_library" #f
              (caddr (run "(define (f x) (let ([y x]) (lambda (z) (let loop ([i z]) i))))"
                          '())))

;;; Names with no type

(check-equal! "no type: once per name"
              '("2:16: no type for list?")
              (diags-of "(define (f x) (list? x)) (define (g x) (list? x))"))
(check-equal! "no type: the call still types its args"
              '("2:16: no type for list?"
                "2:51: this expression has type number, but string was expected")
              (diags-of "(define (f x) (list? x)) (define y (string-length 1))"))
(check-equal! "local at two types"
              '("2:51: this expression has type string, but number was expected")
              (diags-of "(define (f) (let ([id (lambda (x) x)]) (id 1) (id \"a\")))"))

;; A project library: untyped_lib makes its names a hole.
(let ([body "(define (f) (map-in-order car '()))"])
  (check-equal! "project library: no type without untyped_lib"
                '("2:14: no type for map-in-order")
                (cadr (run-with real-facts "(chezscheme) (checker util)" body '())))
  (check-equal! "project library: untyped_lib, no diag" '(() ("f : () → α"))
                (let* ([facts (cons (sg:make-sf_untyped_lib '(checker util)) real-facts)]
                       [r (run-with facts "(chezscheme) (checker util)" body '(f))])
                  (list (cadr r) (car r)))))

;;; Holes

(check-equal! "holes: no diag" '()
              (diags-of "(define n 0)
                         (define (f x xs)
                           (if (= x 0) 1 \"a\")
                           (cond [(= x 0) 1] [(car xs) => (lambda (y) y)] [else \"b\"])
                           (case x [(1 2) 'a] [else 3])
                           (when (= x 0) 1)
                           (unless (= x 0) 1)
                           (and 1 \"a\")
                           (or 1 2)
                           (set! n \"s\")
                           (assert (= x 1))
                           (guard (e [#t (condition-message e)]) (string-length \"a\"))
                           (let-values ([(q r) (div-and-mod 7 2)]) (+ q r))
                           (let*-values ([(q r) (div-and-mod 7 2)] [(u) (values q)]) u)
                           (parameterize ([n 1]) n))
                         (define (g x . r) (car r) (string-length x))
                         (define cl (case-lambda [(x) x] [(x y . z) z]))"))
(check-equal! "match: arms share the result, vars at depth" '("f : α → number")
              (car (run-with real-facts "(chezscheme) (vhc std) (vhc match)"
                             "(define (f xs)
                                (match xs [() 0] [(cons x (cons (pair a b) _)) x]))"
                             '(f))))
(check-equal! "match: mixed arms"
              '("2:39: this expression has type string, but number was expected")
              (cadr (run-with real-facts "(chezscheme) (vhc match)"
                              "(define (f xs) (match xs [() 0] [else \"a\"]))" '())))
(check-equal! "specials: no diag" '()
              (diags-of "(define (f x) (values x x) (error 'f \"m\" 1) (not x))
                         (define v values)"))
(check-equal! "records: a predicate on two types" '()
              (diags-of "(define-record-type job (fields id))
                         (define (f) (job? 1) (job? \"a\"))"))
(check-equal! "records: fresh names, no diag" '("f : α → β")
              (types-of "(define-record-type job (fields id (mutable state)))
                         (define (f j) (job-state-set! j 1) (job-id j))"
                        '(f)))
(check-equal! "parameter call is a hole" '("cur : parameter(number)" "f : () → α")
              (types-of "(define cur (make-parameter 0)) (define (f) (cur))" '(cur f)))
(check-equal! "several signatures: a hole" '("f : α → β")
              (types-of "(define (f x) (map car x))" '(f)))
(check-equal! "rest prim as a value: a hole" '("f : α")
              (types-of "(define f +)" '(f)))
(check-equal! "a hole fits any expected type" '()
              (diags-of "(define (f) (string-length (if #t 1 2)))"))
(check-equal! "top-level expression" '()
              (diags-of "(define x 1) (string-length \"a\")"))

;; str with each E replaced by e.
(define (fill-e str e)
  (apply string-append
         (map (lambda (c) (if (char=? c #\E) e (string c))) (string->list str))))

;; Each child of a hole is inferred: E has an error, in every child
;; position of every hole form.
(let* ([e "(string-length 1)"]
       [body (string-append
              "(define n 0) (define cur (make-parameter 0))
               (define (f x xs)
                 (if E E E)
                 (cond [E E] [E => E] [else E])
                 (case E [(1) E] [else E])
                 (when E E) (unless E E) (and E E) (or E E)
                 (set! n E) (assert E)
                 (guard (e [E E] [else E]) E)
                 (let-values ([(q . r) (begin E (div-and-mod 7 2))]) E)
                 (let-values ([r (begin E (div-and-mod 7 2))]) E)
                 (let*-values ([(q r) (begin E (div-and-mod 7 2))]) E)
                 (parameterize ([E E]) E)
                 `(a ,E ,@E)
                 (match E [() E] [else E])
                 (values E E) (map E E) (cur E))
               (define (g y . r) E)
               (define cl (case-lambda [(y) E] [(y . z) E]))
               E")]
       [text (fill-e body e)]
       [ds (cadr (run-with real-facts "(chezscheme) (vhc match)" text '()))]
       [msg "this expression has type number, but string was expected"])
  (check-equal! "holes: an error in each child is reported" 48 (length ds))
  (check! "holes: all are the mismatch"
          (for-all (lambda (d) (string=? msg (substring d (- (string-length d)
                                                             (string-length msg))
                                                        (string-length d))))
                   ds)))

;;; Schemas

(define shapes-imports "(chezscheme) (prefix (ychr ground-types shapes) sh:)")

(check-equal! "schema maker" '("p : shapes:point")
              (car (run-with real-facts shapes-imports "(define p (sh:make-point 1 2))"
                             '(p))))
(check-equal! "schema maker: bad arg"
              '("2:26: this expression has type string, but number was expected")
              (cadr (run-with real-facts shapes-imports
                              "(define p (sh:make-point \"a\" 2))" '())))
