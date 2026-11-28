;;; Tests for checker/infer.chr: the types of top-level names and the
;;; type diags of small libraries, through check_library/4.
(import (chezscheme) (tests harness) (vhc std)
        (checker sigs)
        (checker schema)
        (checker scc)
        (only (tests front-end) ast-of)
        (prefix (ychr ground-types sx) sx:)
        (prefix (ychr ground-types check_diag) diag:)
        (prefix (ychr ground-types ty) ty:)
        (only (ychr runtime) make-var deep-deref ground?)
        (only (ychr generated checker) checker sigs:tell_sigs/1
              checker:check_library/4 checker:top_text_of/3
              checker:any_local/1 checker:any_open_res/1 checker:any_deferred/1
              checker:deferred_count/1))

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
;; names, the diags as strings, whether a local fact is left, and the
;; iface, as one list: (lines diags left? iface). Raises when an open
;; result is left (every result closes at its group end), or a deferred
;; constraint or an opt_elem (all go by the library end).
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
            [iface (deep-deref iface-var)]
            [left (make-var s)]
            [open-left (make-var s)]
            [deferred-left (make-var s)])
        (checker:any_local/1 s left)
        (checker:any_open_res/1 s open-left)
        (checker:any_deferred/1 s deferred-left)
        (when (deep-deref open-left) (error 'run-with "open result left" body))
        (when (deep-deref deferred-left)
          (error 'run-with "deferred constraint left" body))
        (unless (ground? ds) (error 'run-with "diags not ground" ds))
        (unless (ground? iface) (error 'run-with "iface not ground" iface))
        (list (map (lambda (n)
                     (let ([out (make-var s)])
                       (checker:top_text_of/3 s self n out)
                       (format "~a : ~a" n (deep-deref out))))
                   names)
              (map diag->string ds)
              (deep-deref left)
              iface)))))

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

;; The records of a run result's iface, as "name = text" strings.
(define (iface-records r)
  (map (lambda (rec) (format "~a = ~a" (ty:iface_rec-name rec) (ty:iface_rec-text rec)))
       (ty:iface-records (cadddr r))))

;; The iface records of body.
(define (records-of body)
  (iface-records (run body '())))

;; run-with on (chezscheme) (vhc std).
(define (run-std body names)
  (run-with real-facts "(chezscheme) (vhc std)" body names))

;; The types of names, with (vhc std), and no diags.
(define (std-types-of body names)
  (let ([r (run-std body names)])
    (unless (null? (cadr r)) (error 'std-types-of "diags" (cadr r)))
    (car r)))

;; The diags of body, with (vhc std).
(define (std-diags-of body)
  (cadr (run-std body '())))

;; A diag string without its "LINE:COL: ".
(define (drop-loc d)
  (let loop ([i 0] [colons 0])
    (cond
      [(= colons 2) (substring d (+ i 1) (string-length d))]
      [(char=? (string-ref d i) #\:) (loop (+ i 1) (+ colons 1))]
      [else (loop (+ i 1) colons)])))

;; The not_a_test message for a number.
(define not-test-number
  "this expression has type number, but a test was expected (a bool or an opt)")

;; Is a deferred constraint left after check_library, and how many were
;; posted?
(define (deferred-of body)
  (let-values ([(lib diags) (ast-of (lib-text "(chezscheme)" body))])
    (unless (and lib (null? diags))
      (error 'deferred-of "front-end diags" body))
    (let* ([s (checker)] [d (make-var s)] [i (make-var s)] [left (make-var s)]
           [n (make-var s)])
      (sigs:tell_sigs/1 s real-facts)
      (checker:check_library/4 s lib (library-groups lib) d i)
      (checker:any_deferred/1 s left)
      (checker:deferred_count/1 s n)
      (list (deep-deref left) (deep-deref n)))))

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
(check-equal! "a quoted list" '("a : list(symbol)")
              (types-of "(define a '(a b))" '(a)))
(check-equal! "quasiquote is a datum" '("g : datum list(datum) → datum")
              (types-of "(define (g x y) `(a ,x ,@y))" '(g)))
(check-equal! "lambda as a value" '("f : string → number")
              (types-of "(define f (lambda (x) (string-length x)))" '(f)))
(check-equal! "no params" '("f : () → number")
              (types-of "(define (f) 1)" '(f)))

;;; Quotes and quasiquote

;; A bad_unquote diag at pos for type ty: form, then the seven types.
(define unquote-seven "datum, symbol, number, string, char, bool or bytevector")
(define (unquote-text pos ty form)
  (format "~a: this expression has type ~a, but ~a ~a" pos ty form unquote-seven))

(check-equal! "quote types"
              '("a : list(symbol)" "b : list(pair(symbol, number))"
                "c : pair(number, number)" "d : pair(symbol, pair(symbol, symbol))"
                "e : vector(number)" "f : list(list(number))" "g : list(list(number))"
                "h : () → vector(α)")
              (types-of "(define a '(a b)) (define b '((a . 1) (b . 2)))
                         (define c '(1 . 2)) (define d '(a b . c)) (define e '#(1 2))
                         (define f '(() (1))) (define g '((1) ())) (define (h) '#())"
                        '(a b c d e f g h)))
(check-equal! "quote: chars, bools, vectors"
              '("c : list(char)" "b : list(bool)" "v : () → list(vector(number))")
              (types-of "(define c '(#\\a #\\b)) (define b '(#t #f))
                         (define (v) '(#(1) #()))"
                        '(c b v)))
(check-equal! "quote: a quote inside a quote" '("q : list(list(symbol))")
              (types-of "(define q '('a 'b))" '(q)))
(check-equal! "quote: a quote and a symbol"
              '("2:16: this expression has type symbol, but list(symbol) was expected")
              (diags-of "(define x '('a b))"))
(check-equal! "quote: a list of lists in an alist"
              '("2:16: this expression has type number, but symbol was expected")
              (diags-of "(define x '((a 1 2)))"))
(check-equal! "quote: one error per list"
              '("2:15: this expression has type number, but symbol was expected")
              (diags-of "(define x '(a 1 2 3))"))
(check-equal! "quote: a string after a symbol"
              '("2:15: this expression has type string, but symbol was expected")
              (diags-of "(define x '(a \"b\"))"))
(check-equal! "quote: a mixed vector"
              '("2:16: this expression has type symbol, but number was expected")
              (diags-of "(define x '#(1 a))"))
(check-equal! "quote: lists of two types"
              '("2:17: this expression has type list(number), but list(symbol) was \
expected")
              (diags-of "(define x '((a) (1)))"))
(check-equal! "quote: an error inside a later item still shows"
              '("2:15: this expression has type number, but symbol was expected"
                "2:20: this expression has type number, but symbol was expected")
              (diags-of "(define x '(a 1 (b 2)))"))
(check-equal! "quote in context"
              '("2:21: this expression has type list(symbol), but list(number) was \
expected")
              (diags-of "(define (f) (cons 1 '(a)))"))
(check-equal! "quote: '() is not a datum"
              '("2:26: this expression has type list(α), but datum was expected")
              (std-diags-of "(define (f) (datum-null? '()))"))
(check-equal! "quasiquote: `() is a datum" '("f : () → bool")
              (std-types-of "(define (f) (datum-null? `()))" '(f)))

(check-equal! "unquote: a symbol" '("f : symbol → datum")
              (types-of "(define (f x) (symbol->string x) `(a ,x))" '(f)))
(check-equal! "unquote: a bytevector" '("f : bytevector → datum")
              (types-of "(define (f bv) (bytevector-length bv) `(quote ,bv))" '(f)))
(check-equal! "unquote: a list"
              (list (unquote-text "2:18" "list(number)" "unquote takes a"))
              (diags-of "(define (f) `(a ,(list 1 2)))"))
(check-equal! "unquote: an opt"
              (list (unquote-text "2:20" "opt(list(symbol))" "unquote takes a"))
              (diags-of "(define (f k) `(a ,(memq k '(a b))))"))
(check-equal! "unquote and splice of one variable"
              (list (unquote-text "2:20" "list(α)" "unquote takes a"))
              (diags-of "(define (g x) `(a ,x ,@x))"))
(check-equal! "unquote: free, defaults to datum" '("gen-ref : datum → datum")
              (types-of "(define (gen-ref v) `(unbox ,v))" '(gen-ref)))
(check-equal! "unquote: the default rejects a symbol caller"
              '("3:22: this expression has type symbol, but datum was expected")
              (diags-of "(define (gen-ref v) `(unbox ,v))
(define (f) (gen-ref 'x))"))
(check-equal! "unquote: a whole template" '("f : symbol → datum")
              (types-of "(define (f x) (symbol->string x) `,x)" '(f)))
(check-equal! "unquote: posts one constraint each, none left" '(#f 2)
              (deferred-of "(define (f x y) `(,x ,@y))"))

(check-equal! "splice: a list of symbols" '("f : () → datum")
              (types-of "(define (f) `(a ,@(list 'b)))" '(f)))
(check-equal! "splice: a list of lists"
              (list (unquote-text "2:19" "list(list(symbol))"
                                  "unquote-splicing takes a list of"))
              (diags-of "(define (f) `(a ,@(list (list 'b))))"))
(check-equal! "splice: not a list, one error"
              '("2:19: this expression has type number, but list(α) was expected")
              (diags-of "(define (f) `(a ,@1))"))
(check-equal! "splice: free, defaults to datum" '("f : list(datum) → datum")
              (types-of "(define (f xs) `(a ,@xs))" '(f)))

(check-equal! "after a dot: a list of symbols" '("f : list(symbol) → datum")
              (types-of "(define (f xs) (map symbol->string xs) `(a . ,xs))" '(f)))
(check-equal! "after a dot: free, defaults to datum" '("f : datum → datum")
              (types-of "(define (f xs) `(a . ,xs))" '(f)))
(check-equal! "after a dot: a datum tail, the codegen shape"
              '("gen-call : datum datum → datum" "f : () → datum")
              (types-of "(define (gen-call head args) `(,head . ,args))
                         (define (f) (gen-call `a `(b c)))"
                        '(gen-call f)))
;; An atom after a dot makes an improper list, a datum too.
(check-equal! "after a dot: a symbol, as in a lambda list" '("f : symbol → datum")
              (types-of "(define (f x) (symbol->string x) `(lambda (a . ,x) a))" '(f)))
(check-equal! "after a dot: a number" '("f : () → datum")
              (types-of "(define (f) `(a . ,1))" '(f)))
(check-equal! "after a dot: bound to a list later" '("f : list(symbol) → datum")
              (types-of "(define (f xs) (let ([d `(a . ,xs)]) (map symbol->string xs) d))"
                        '(f)))
(check-equal! "after a dot: a list of lists"
              '("2:20: this expression has type list(list(number)), but unquote after a \
dot takes a datum, symbol, number, string, char, bool or bytevector, or a list of one of them")
              (diags-of "(define (f) `(a . ,(list (list 1))))"))
(check-equal! "after a dot: bound to a list of lists later"
              '("2:32: this expression has type list(list(α)), but unquote after a \
dot takes a datum, symbol, number, string, char, bool or bytevector, or a list of one of them")
              (diags-of "(define (f xs) (let ([d `(a . ,xs)]) (+ 1 (car (car xs))) d))"))
(check-equal! "after a dot: an opt"
              '("2:22: this expression has type opt(list(symbol)), but unquote after a \
dot takes a datum, symbol, number, string, char, bool or bytevector, or a list of one of them")
              (diags-of "(define (f k) `(a . ,(memq k '(a b))))"))

;; Source order with a test on the same variable.
(check-equal! "unquote: the test is forced first" '("f : bool → datum")
              (types-of "(define (f x) (if x `(,x) `()))" '(f)))
(check-equal! "unquote: forced before the test"
              '(("f : datum → number")
                ("2:25: this expression has type datum, but a test was expected (a bool \
or an opt)"))
              (let ([r (run "(define (f x) `(,x) (if x 1 0))" '(f))])
                (list (car r) (cadr r))))
;; Unquotes on fields and env variables, and on opt elements.
(check-equal! "unquote: a record field waits for the library end"
              '(() ("r = (v : symbol)"))
              (let ([r (run "(define-record-type r (fields v))
                             (define (g p) `(a ,(r-v p)))
                             (define (h) (make-r 'a))"
                            '())])
                (list (cadr r) (iface-records r))))
(check-equal! "unquote: a record field defaults at the library end"
              '(() ("r = (v : datum)"))
              (let ([r (run "(define-record-type r (fields v))
                             (define (g p) `(a ,(r-v p)))"
                            '())])
                (list (cadr r) (iface-records r))))
(check-equal! "unquote: an opt element defaults to symbol" '("f : symbol → datum")
              (std-types-of "(define (f x) (some x) `(a ,x))" '(f)))
(check-equal! "unquote: an opt element bound to bool"
              '("2:15: opt(bool) is not allowed: bool can be #f")
              (std-diags-of "(define (f x) (some x) `(a ,x) (eq? x #t))"))
(check-equal! "splice: an opt element defaults to symbol" '("f : list(symbol) → datum")
              (std-types-of "(define (f xs) (some (car xs)) `(a ,@xs))" '(f)))
(check-equal! "after a dot: an opt element defaults to symbol" '("f : symbol → datum")
              (std-types-of "(define (f x) (some x) `(a . ,x))" '(f)))
(check-equal! "after a dot: an env variable bound to a list later"
              '("store : box(list(symbol))")
              (std-types-of "(define store (box (unsafe-cast 0)))
                             (define (f) `(a . ,(unbox store)))
                             (define (g) (set-box! store (list 'x)))"
                            '(store)))
(check-equal! "after a dot: an env list forced at the library end"
              '("store : box(list(datum))")
              (std-types-of "(define store (box (unsafe-cast 0)))
                             (define (f) `(a . ,(unbox store)))
                             (define (g) (car (unbox store)))"
                            '(store)))

;;; Binders

(check-equal! "let, let*, letrec" '("f : number → bool")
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
(check-equal! "mutual recursion" '("ev : number → bool" "od : number → bool")
              (types-of "(define (ev n) (if (= n 0) #t (od (- n 1))))
                         (define (od n) (if (= n 0) #f (ev (- n 1))))"
                        '(ev od)))
(check-equal! "one function at two types" '("one : α → α" "f : () → number")
              (types-of "(define (one x) x) (define (f) (one 1))" '(one f)))

;;; Generalization

(check-equal! "generalized, used at two types"
              '("id : α → α" "a : number" "b : string")
              (types-of "(define (id x) x) (define a (id 1)) (define b (id \"s\"))"
                        '(id a b)))
(check-equal! "a quoted constant at two types" '("e : list(α)")
              (types-of "(define e '()) (define (f) (cons 1 e) (cons \"a\" e))" '(e)))
(check-equal! "a vector quote is not generalized"
              '("3:51: this expression has type number, but string was expected")
              (diags-of "(define v '#(1))
(define (f) (+ 1 (vector-ref v 0)) (string-length (vector-ref v 0)))"))
(check-equal! "a set! target is not generalized"
              '("3:72: this expression has type list(number), but list(string) \
was expected")
              (diags-of "(define e '())
                         (define (f) (set! e '()) (cons 1 e) (cons \"a\" e))"))
(check-equal! "a mono member of the group keeps the shared variable"
              '("4:54: this expression has type list(string), but list(number) \
was expected")
              (diags-of "(define (f xs) (if (null? xs) 0 (g (cdr xs))))
                         (define g f)
                         (define (h) (f (list 1)) (f (list \"a\")))"))
(check-equal! "env variables stay shared"
              '("t : box(list(symbol))" "push : symbol → void")
              (types-of "(define t (box '()))
                         (define (push x) (set-box! t (cons x (unbox t))))
                         (push 'a)"
                        '(t push)))
;; t's type is a variable at first, then a hashtable. So env must be
;; refreshed before put is generalized.
(check-equal! "env is refreshed at group end"
              '("t : hashtable(symbol, number)" "put : symbol → void")
              (types-of "(define t (make-eq-hashtable))
                         (define (put k) (hashtable-set! t k 1))
                         (put 'a)"
                        '(t put)))
(check-equal! "env is refreshed: a second key type"
              '("4:52: this expression has type string, but symbol was expected")
              (diags-of "(define t (make-eq-hashtable))
                         (define (put k) (hashtable-set! t k 1))
                         (define (f) (put 'a) (put \"b\"))"))
(check-equal! "one-clause case-lambda: generalized" '("cl : α → α")
              (types-of "(define cl (case-lambda [(x) x])) (define (f) (cl 1) (cl \"a\"))"
                        '(cl)))
(check-equal! "no polymorphic recursion inside a group"
              '("2:24: this expression has type string, but number was expected")
              (diags-of "(define (f x) (g 1) (g \"a\") x) (define (g y) (f y))"))
(check-equal! "not solved by the end of the library"
              '("2:9: the type of t, box(list(α)), is not solved by the end of \
the library")
              (diags-of "(define t (box '()))"))
(check-equal! "not solved: other names still type" '("t : list(α)" "f : α → list(α)")
              (car (run "(define t (list)) (define (f k) (cons k t))" '(t f))))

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
;; After a count error the call still has the function's result, so x
;; is solved: only the count error.
(check-equal! "too many args" '("2:11: wrong number of arguments: expected 1, got 2")
              (diags-of "(define x (car (list 1) '()))"))
(check-equal! "too many args: the result and the first arg still type"
              '("x : number" "y : number")
              (car (run "(define x (car (list 1) '())) (define y (+ x 1))" '(x y))))
(check-equal! "too few args for a rest"
              '("2:11: wrong number of arguments: expected at least 2, got 1")
              (diags-of "(define x (char=? #\\a))"))
(check-equal! "too few args: the args that are there still type"
              '("2:11: wrong number of arguments: expected at least 2, got 1"
                "2:19: this expression has type number, but char was expected")
              (diags-of "(define x (char=? 1))"))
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
              (caddr (run "(define p (make-parameter 0))
                           (define (f x)
                             (let ([y x])
                               (set! y 1)
                               (parameterize ([p y]) (lambda (z) (let loop ([i z]) i)))))"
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

;; A project library: a name with no fact has no type.
(check-equal! "project library: no type without a fact"
              '("2:14: no type for map-in-order")
              (cadr (run-with real-facts "(chezscheme) (checker util)"
                              "(define (f) (map-in-order car '()))" '())))

;;; Conditionals and tests

(check-equal! "if" '("f : number → symbol")
              (types-of "(define (f x) (if (= x 0) 'a 'b))" '(f)))
(check-equal! "if: arms differ"
              '("2:23: this expression has type string, but number was expected")
              (diags-of "(define (f c) (if c 1 \"a\"))"))
(check-equal! "if: a number as test"
              (list (string-append "2:17: " not-test-number))
              (diags-of "(define (f) (if 1 'a 'b))"))
(check-equal! "if: arms agree in a body position"
              '("2:23: this expression has type string, but number was expected")
              (diags-of "(define (f c) (if c 1 \"a\") 2)"))
(check-equal! "if: the context type goes into both arms"
              '("2:36: this expression has type number, but string was expected")
              (diags-of "(define (f c) (string-length (if c 1 \"a\")))"))
(check-equal! "cond" '("f : number → symbol")
              (types-of "(define (f n) (cond [(< n 0) 'neg] [(= n 0) 'zero] [else 'pos]))"
                        '(f)))
(check-equal! "cond: a clause differs"
              '("2:39: this expression has type string, but number was expected")
              (diags-of "(define (f n) (cond [(= n 0) 1] [else \"a\"]))"))
(check-equal! "cond: a number as test"
              (list (string-append "2:22: " not-test-number))
              (diags-of "(define (f n) (cond [(+ n 1) 'a] [else 'b]))"))
(check-equal! "cond =>: the test is an opt, the receiver gets its value"
              '("f : opt(α) → number")
              (types-of "(define (f x) (cond [x => (lambda (y) 1)] [else 2]))" '(f)))
(check-equal! "cond =>: a test that is not an opt"
              '("2:20: this expression has type number, but opt(α) was expected")
              (diags-of "(define (f) (cond [1 => (lambda (y) y)] [else 2]))"))
(check-equal! "cond =>: the receiver's result and else agree"
              '("2:51: this expression has type number, but string was expected")
              (diags-of "(define (f x) (cond [x => (lambda (y) \"a\")] [else 2]))"))
(check-equal! "cond =>: a receiver of the wrong arg type"
              '("4:71: this expression has type pair(α, string) → number, but \
pair(number, number) → β was expected")
              (cadr (run-with real-facts "(chezscheme) (vhc std)"
                              "(define (t p) (string-length (snd p)))
                               (define (f)
                                 (cond [(assv 1 (list (pair 1 2))) => t] [else 2]))"
                              '())))
(check-equal! "cond =>: the context type goes into a lambda receiver"
              '("3:67: this expression has type number, but string was expected")
              (diags-of "(define (f x)
                           (string-length (cond [x => (lambda (y) 1)] [else \"a\"])))"))
(check-equal! "case: symbol keys" '("f : symbol → number")
              (types-of "(define (f x) (case x [(a b) 1] [(c) 2] [else 3]))" '(f)))
(check-equal! "case: number and char keys" '("f : number → symbol" "g : char → symbol")
              (types-of "(define (f x) (case x [(1 2) 'a] [else 'b]))
                         (define (g c) (case c [(#\\a) 'a] [else 'b]))"
                        '(f g)))
(check-equal! "case: mixed keys"
              '("2:33: this expression has type number, but symbol was expected")
              (diags-of "(define (f x) (case x [(a) 1] [(2) 2] [else 3]))"))
(check-equal! "case: a list scrutinee gives one error"
              '("3:46: this expression has type list(α), but symbol was expected")
              (diags-of "(define (f xs)
                           (length xs) (case xs [(a) 1] [(b c) 2] [else 3]))"))
(check-equal! "case: a string key"
              '("2:25: case keys must be symbols, numbers or chars")
              (diags-of "(define (f s) (case s [(\"a\") 1] [else 2]))"))
(check-equal! "case: a bad key next to good ones"
              '("2:29: case keys must be symbols, numbers or chars"
                "3:66: case keys must be symbols, numbers or chars"
                "3:59: this expression has type list(α), but symbol was expected")
              (diags-of "(define (f xs) (case xs [(a \"b\" c) 1] [else 2]))
                         (define (g xs) (length xs) (case xs [(a \"b\") 1] [else 2]))"))
(check-equal! "case: no keys, the scrutinee takes any type" '("f : α → number")
              (types-of "(define (f x) (case x [else 1]))" '(f)))
(check-equal! "case: clauses and else share the result"
              '("2:37: this expression has type string, but number was expected")
              (diags-of "(define (f x) (case x [(a) 1] [else \"b\"]))"))
(check-equal! "when and unless" '("f : bool → void" "g : bool → void")
              (types-of "(define (f c) (when c 1)) (define (g c) (unless c 1))" '(f g)))
(check-equal! "when: used as a number"
              '("2:20: this expression has type void, but number was expected")
              (diags-of "(define (f c) (+ 1 (when c 2)))"))
(check-equal! "and, or" '("f : bool bool → bool" "g : bool bool → bool")
              (types-of "(define (f a b) (and a b)) (define (g a b) (or a b))" '(f g)))
(check-equal! "(and), (or)" '("a : bool" "o : bool")
              (types-of "(define a (and)) (define o (or))" '(a o)))
(check-equal! "and: a number arg"
              (list (string-append "2:28: " not-test-number))
              (diags-of "(define (f n) (+ n 1) (and n #t))"))
(check-equal! "guard: clauses share a result"
              '("2:36: this expression has type string, but number was expected")
              (diags-of "(define (f) (guard (e [#t 1] [else \"a\"]) 2))"))
(check-equal! "guard: the body shares the result"
              '("2:31: this expression has type string, but number was expected"
                "2:54: this expression has type symbol, but number was expected")
              (diags-of "(define (f) (guard (e [#t 1]) \"a\") (guard (e [#t 1]) 'b))"))
(check-equal! "guard: one result" '("f : () → number")
              (types-of "(define (f) (guard (e [#t 1] [else 2]) 3))" '(f)))

;;; Tests and deferred constraints

(check-equal! "test: an unknown test defaults to bool" '("f : bool → number")
              (types-of "(define (f x) (if x 1 0))" '(f)))
(check-equal! "test: an opt" '("f : string → number")
              (types-of "(define (f x) (if (string->number x) 1 0))" '(f)))
(check-equal! "test: assq, memq, cond"
              '("f : α list(pair(α, β)) → number" "g : α list(α) → void"
                "h : string → number")
              (types-of "(define (f k al) (if (assq k al) 1 2))
                         (define (g x live) (when (memq x live) (display 1)))
                         (define (h s) (cond [(string->number s) 1] [else 0]))"
                        '(f g h)))
(check-equal! "test: an and as a value has the type of its last arg"
              '("f : list(α) → opt(list(α))")
              (types-of "(define (f xs) (and (pair? xs) (memq (car xs) xs)))" '(f)))
(check-equal! "test: two tests on one variable" '("f : bool → number")
              (types-of "(define (f x) (if x 1 0) (if x 2 3))" '(f)))
(check-equal! "test: a number, decided before the test"
              (list (string-append "2:27: " not-test-number))
              (diags-of "(define (f x) (+ x 1) (if x 1 0))"))
(check-equal! "test: a number, decided after the test"
              (list (string-append "2:19: " not-test-number))
              (diags-of "(define (f x) (if x 1 0) (+ x 1))"))
(check-equal! "test: no constraint left, ids counted" '(#f 3)
              (deferred-of "(define (f x y) (if x 1 0) (when y 1) (assert (= 1 2)))"))

(check-equal! "test: unless and assert take an opt" '("f : α list(α) → void")
              (types-of "(define (f x live)
                           (assert (memq x live)) (unless (memq x live) 1))"
                        '(f)))
(check-equal! "test: a record field waits for the library end" '("r = (v : bool)")
              (records-of "(define-record-type r (fields v))
                           (define (f x) (if (r-v x) 1 0))"))
(check-equal! "test: not on an env variable" '("flag : box(bool)" "f : () → bool")
              (std-types-of "(define flag (box (unsafe-cast 0)))
                             (define (f) (not (unbox flag)))"
                            '(flag f)))

;; The opt side condition.
(check-equal! "opt side condition: an opt of a type that can be #f"
              '("2:11: opt(bool) is not allowed: bool can be #f"
                "3:40: opt(opt(number)) is not allowed: opt(number) can be #f"
                "4:47: opt(opt(pair(α, β))) is not allowed: opt(pair(α, β)) can be #f"
                "5:45: opt(bool) is not allowed: bool can be #f")
              (std-diags-of "(define a (some #f))
                             (define b (some (some 1)))
                             (define (f k al) (some (assq k al)))
                             (define (g xs) (some (null? xs)))"))
(check-equal! "opt side condition: an opt tested, reported once"
              '("2:17: opt(bool) is not allowed: bool can be #f")
              (std-diags-of "(define (f) (if (some #f) 1 0))"))
(check-equal! "opt side condition: a bound opt tested, reported at the some only"
              '("2:35: opt(bool) is not allowed: bool can be #f")
              (std-diags-of "(define (f x) (eq? x #t) (let ([y (some x)]) (if y 1 0)))"))
(check-equal! "opt side condition: fine"
              '("f : bool → opt(number)" "g : α → opt(α)")
              (std-types-of "(define (f c) (some (if c 1 2)))
                             (define (g x) (some x))"
                            '(f g)))
;; x is wrapped (never #f) and tested: alt 1 gives opt(bool), alt 2
;; opt(opt(α)). Both orders give the same diag, at the some.
(check-equal! "opt side condition: some, then a test of the same var"
              '("2:15: opt(opt(α)) is not allowed: opt(α) can be #f")
              (std-diags-of "(define (f x) (some x) (if x 1 0))"))
(check-equal! "opt side condition: a test, then some of the same var"
              '("2:26: opt(opt(α)) is not allowed: opt(α) can be #f")
              (std-diags-of "(define (f x) (if x 1 0) (some x))"))
(check-equal! "opt side condition: from a cond =>"
              '("2:22: opt(bool) is not allowed: bool can be #f")
              (diags-of "(define (f x) (cond [x => (lambda (y) (eq? y #t))] [else #f]))"))
(check-equal! "opt side condition: a cond => on assq"
              '("f : α list(pair(α, number)) → number")
              (std-types-of "(define (f k al) (cond [(assq k al) => snd] [else 0]))"
                            '(f)))

;; Defaulting order.
(check-equal! "defaulting: a test on an env variable waits for a later group"
              '("store : box(opt(number))" "f : () → number" "g : () → void")
              (std-types-of "(define store (box (unsafe-cast 0)))
                             (define (f) (if (unbox store) 1 0))
                             (define (g) (set-box! store (some 1)))"
                            '(store f g)))
(check-equal! "defaulting: the same, with the groups swapped"
              '("store : box(opt(number))" "f : () → number" "g : () → void")
              (std-types-of "(define store (box (unsafe-cast 0)))
                             (define (g) (set-box! store (some 1)))
                             (define (f) (if (unbox store) 1 0))"
                            '(store f g)))
(check-equal! "defaulting: a test on an env variable, at the library end"
              '("store : box(bool)" "f : () → number")
              (std-types-of "(define store (box (unsafe-cast 0)))
                             (define (f) (if (unbox store) 1 0))"
                            '(store f)))
(let ([a "(define (f x) (if x 1 0) (+ x 1))"]
      [b "(define (g x) (some (some x)))"]
      [c "(define (h x) (if x 1 0) (some x))"]
      [d "(define (k x) (if x 1 0))"])
  (define (texts body)
    (let ([r (run-std body '(f g h k))])
      (list (car r) (list-sort string<? (map drop-loc (cadr r))))))
  (check-equal! "defaulting: the order of the defines doesn't matter"
                (texts (string-append a " " b " " c " " d))
                (texts (string-append d " " c " " b " " a))))

;; not.
(check-equal! "not" '("f : bool → bool" "g : α list(pair(α, β)) → bool")
              (types-of "(define (f x) (not x)) (define (g k al) (not (assq k al)))"
                        '(f g)))
(check-equal! "not: a number"
              (list (string-append "2:20: " not-test-number))
              (diags-of "(define (f x) (not x) (+ x 1))"))
(check-equal! "not: wrong count, the result is still bool"
              '(("f : () → bool") ("2:13: wrong number of arguments: expected 1, got 2"))
              (let ([r (run "(define (f) (not 1 2))" '(f))])
                (list (car r) (cadr r))))
(check-equal! "not as a value" '("f : list(bool) → list(bool)" "g : () → (bool → bool)")
              (types-of "(define (f bs) (map not bs)) (define (g) not)" '(f g)))
(check-equal! "not as a mono value: defaulted at the library end" '("h : bool → bool")
              (types-of "(define h not)" '(h)))
(check-equal! "not as a value: an opt" '("f : list(pair(number, α)) → bool")
              (types-of "(define (f al) (let ([t not]) (t (assv 1 al))))" '(f)))

;;; Refinement

;; The types of names and the diags of body, with (vhc std). Raises
;; when a local, refined or set_local fact is left.
(define (refine-of body names)
  (let ([r (run-std body names)])
    (when (caddr r) (error 'refine-of "a local fact left" body))
    (list (car r) (cadr r))))

;; The not_a_test diag for a number at pos.
(define (not-test-at pos)
  (list (string-append pos ": " not-test-number)))

;; The some's opt_elem lands on the test's B: the join on B.
(check-equal! "refine: the join on B" '(("f : opt(α) → opt(α)") ())
              (refine-of "(define (f x) (if x (some x) none))" '(f)))
(check-equal! "refine: if" '(("f : opt(number) → number") ())
              (refine-of "(define f (lambda (x) (if x (+ x 1) 0)))" '(f)))
(check-equal! "refine: a bool" '(("f : bool → bool") ())
              (refine-of "(define (f x) (if x (eq? x #t) #f))" '(f)))
(check-equal! "refine: not" '(("f : opt(number) → number") ())
              (refine-of "(define (f x) (if (not x) 0 (+ x 1)))" '(f)))
(check-equal! "refine: not not" '(("f : opt(number) → number") ())
              (refine-of "(define (f x) (if (not (not x)) (+ x 1) 0))" '(f)))
(check-equal! "refine: and" '(("f : opt(number) opt(number) → number") ())
              (refine-of "(define (f x y) (if (and x y) (+ x y) 0))" '(f)))
(check-equal! "refine: or of nots" '(("f : opt(number) opt(number) → number") ())
              (refine-of "(define (f x y) (if (or (not x) (not y)) 0 (+ x y)))" '(f)))
(check-equal! "refine: an or arg sees the fails before it"
              '(("f : opt(number) (number → bool) → number") ())
              (refine-of "(define (f x p) (if (or (not x) (p x)) 0 (+ x 1)))" '(f)))
(check-equal! "refine: an and arg sees the holds before it"
              '(("f : opt(symbol) → number") ())
              (refine-of "(define (f x) (if (and x (eq? x 'a)) 1 0))" '(f)))
(check-equal! "refine: (and x)" '(("f : opt(number) → number") ())
              (refine-of "(define (f x) (if (and x) (+ x 1) 0))" '(f)))
;; An or holds nothing.
(check-equal! "refine: (or x)"
              (list '("f : number → number") (not-test-at "2:23"))
              (refine-of "(define (f x) (if (or x) (+ x 1) 0))" '(f)))
(check-equal! "refine: and as a value, args refined"
              '(("f : opt(number) → opt(number)") ())
              (refine-of "(define (f x) (and x (some (+ x 1))))" '(f)))
(check-equal! "refine: the fail side of a variable refines nothing"
              (list '("f : number → number") (not-test-at "2:19"))
              (refine-of "(define (f x) (if x 0 (+ x 1)))" '(f)))

;; cond and guard.
(check-equal! "refine: cond, an earlier clause failed"
              '(("f : opt(number) → number") ())
              (refine-of "(define (f ty) (cond [(not ty) 0] [else (+ ty 1)]))" '(f)))
(check-equal! "refine: cond, a clause body" '(("f : opt(number) → number") ())
              (refine-of "(define (f x) (cond [x (+ x 1)] [else 0]))" '(f)))
(check-equal! "refine: cond, two earlier clauses"
              '(("f : opt(number) opt(number) → number") ())
              (refine-of "(define (f a b) (cond [(not a) 0] [(not b) 1] [else (+ a b)]))"
                         '(f)))
;; k is refined in the assq arg, to a type nothing fixes: defaulted.
(check-equal! "refine: cond =>, after a failed clause"
              '(("f : bool list(pair(bool, number)) → number") ())
              (refine-of "(define (f k al)
                            (cond [(not k) 0] [(assq k al) => snd] [else 1]))"
                         '(f)))
(check-equal! "refine: guard clauses" '(("f : opt(number) → number") ())
              (refine-of "(define (f x) (guard (c [(not x) 0] [else (+ x 1)]) 1))" '(f)))
(check-equal! "refine: a guard body is not under the clauses"
              (list '("f : number → number") (not-test-at "2:31"))
              (refine-of "(define (f x) (guard (c [(not x) 0]) (+ x 1)))" '(f)))

;; when, unless, assert.
(check-equal! "refine: when" '(("f : opt(number) box(number) → void") ())
              (refine-of "(define (f x n) (when x (set-box! n (+ x 1))))" '(f)))
(check-equal! "refine: unless body is not refined"
              (list '("f : number → void") (not-test-at "2:23"))
              (refine-of "(define (f x) (unless x (+ x 1)))" '(f)))
(check-equal! "refine: unless not" '(("f : opt(number) → number") ())
              (refine-of "(define (f x) (unless (not x) (+ x 1)) 0)" '(f)))
(check-equal! "refine: a when's refinement ends with it"
              (list '("f : number → number") (not-test-at "2:26"))
              (refine-of "(define (f x) (when (not x) (display 1)) (+ x 1))" '(f)))
(check-equal! "refine: assert, the rest of the body" '(("f : opt(pair(α, β)) → β") ())
              (refine-of "(define (f b) (assert b) (snd b))" '(f)))
(check-equal! "refine: assert in a begin ends with it"
              '(("f : pair(α, β) → β")
                ("2:30: this expression has type pair(α, β), but a test was expected \
(a bool or an opt)"))
              (refine-of "(define (f b) (begin (assert b) 1) (snd b))" '(f)))
(check-equal! "refine: assert of an and" '(("f : opt(number) opt(number) → number") ())
              (refine-of "(define (f a b) (assert (and a b)) (+ a b))" '(f)))
(check-equal! "refine: assert last" '(("f : bool → void") ())
              (refine-of "(define (f x) (assert x))" '(f)))

;; No leak.
(check-equal! "refine: no leak after the if"
              '(("f : opt(number) → number")
                ("2:35: this expression has type opt(number), but number was expected"))
              (refine-of "(define (f x) (if x (+ x 1) 0) (+ x 2))" '(f)))
(check-equal! "refine: nested, both bool" '(("f : bool → number") ())
              (refine-of "(define (f x) (if x (if x 1 2) 3))" '(f)))
(check-equal! "refine: nested, both bool, as a value" '(("f : bool → bool") ())
              (refine-of "(define (f x) (if x (not x) #t))" '(f)))
;; The inner test makes x an opt(number) where the outer test holds:
;; an opt of an opt.
(check-equal! "refine: nested, the inner test makes an opt of an opt"
              '(("f : α → number")
                ("2:19: opt(opt(number)) is not allowed: opt(number) can be #f"))
              (refine-of "(define (f x) (if x (if x (+ x 1) 0) 0))" '(f)))
(check-equal! "refine: a let in the arm shadows the tested name"
              '(("f : bool number → number") ())
              (refine-of "(define (f x y) (if x (let ([x y]) (+ x 1)) 0))" '(f)))
(check-equal! "refine: an inner test that is not a variable"
              '(("f : opt(number) → symbol") ())
              (refine-of "(define (f x) (if x (if (eq? x 1) 'a 'b) 'c))" '(f)))
(check-equal! "refine: in a lambda in the arm" '(("f : opt(number) → (() → number)") ())
              (refine-of "(define (f x) (if x (lambda () (+ x 1)) (lambda () 0)))" '(f)))
(check-equal! "refine: an error in the arm still pops"
              '(("f : opt(string) → number")
                ("2:45: this expression has type opt(string), but number was expected"))
              (refine-of "(define (f x) (if x (string-length x) 0) (+ x 1))" '(f)))

;; Calls and apply.
(check-equal! "refine: a call of a refined local"
              '(("f : opt(number → number) → number") ())
              (refine-of "(define (f h) (if h (h 1) 0))" '(f)))
;; The refined type is a variable: no rest signature.
(check-equal! "refine: apply of a refined local"
              '(("f : bool α → number")
                ("2:31: apply needs a function with a rest parameter"))
              (refine-of "(define (f h xs) (if h (apply h xs) 0))" '(f)))

;; What is never refined.
(check-equal! "refine: a set! local"
              '(("f : α list(pair(α, β)) → number")
                ("3:77: this expression has type opt(pair(α, β)), but pair(γ, δ) \
was expected"))
              (refine-of "(define (f k al)
                            (let ([x (assq k al)]) (set! x none) (if x (snd x) 0)))"
                         '(f)))
(check-equal! "refine: a set! local, the set! after the test"
              '(("f : α list(pair(α, β)) → number")
                ("4:42: this expression has type opt(pair(α, β)), but pair(γ, δ) \
was expected"))
              (refine-of "(define (f k al)
                            (let ([x (assq k al)])
                              (if x (snd x) (begin (set! x (assq k al)) 0))))"
                         '(f)))
(check-equal! "refine: a set! local, the set! in a lambda"
              (list '("f : number → number") (not-test-at "3:67"))
              (refine-of "(define (f x)
                            (let ([g (lambda () (set! x 1))]) (if x (+ x 1) 0)))"
                         '(f)))
(check-equal! "refine: a top-level name"
              '(("t : opt(pair(symbol, number))" "f : () → number")
                ("3:50: this expression has type opt(pair(symbol, number)), but \
pair(α, β) was expected"))
              (refine-of "(define t (assq 'a (list (pair 'a 1))))
                          (define (f) (if t (snd t) 0))"
                         '(t f)))
(check-equal! "refine: not a variable"
              (list '("f : list(number) → number") (not-test-at "2:20"))
              (refine-of "(define (f xs) (if (car xs) (+ (car xs) 1) 0))" '(f)))
(check-equal! "refine: a test on a shaped local is not_a_test"
              '(("f : () → number")
                ("3:76: g is a function, but a test was expected (a bool or an opt): \
it has α → α | β γ → β"))
              (refine-of "(define (f)
                            (let ([g (case-lambda [(a) a] [(a b) a])]) (if g 1 0)))"
                         '(f)))

;; STYLE.md shapes and limits.
(check-equal! "refine: a bound assq" '(("f : α list(pair(α, number)) → number") ())
              (refine-of "(define (f k al) (let ([b (assq k al)]) (if b (snd b) 0)))"
                         '(f)))
(check-equal! "refine: a bound assq, and" '(("f : α list(pair(α, number)) → number") ())
              (refine-of "(define (f k al)
                            (let ([b (assq k al)])
                              (if (and b (eq? (fst b) k)) (snd b) 0)))"
                         '(f)))
(check-equal! "refine: lookup-all"
              '(("f : list(α) list(pair(α, β)) → list(pair(α, β))") ())
              (refine-of "(define (f names env)
                            (let loop ([ns names] [acc '()])
                              (cond
                                [(null? ns) (reverse acc)]
                                [else
                                 (let ([v (assq (car ns) env)])
                                   (loop (cdr ns) (if v (cons v acc) acc)))])))"
                         '(f)))
(check-equal! "refine: the opt->list limit" '(("opt->list : bool → list(bool)") ())
              (refine-of "(define (opt->list x) (if x (list x) '()))" '(opt->list)))
(check-equal! "refine: the order of a use and a test doesn't matter"
              (list (list (string-append "2:27: " not-test-number))
                    (list (string-append "2:19: " not-test-number)))
              (list (cadr (refine-of "(define (f x) (+ x 1) (if x 2 3))" '()))
                    (cadr (refine-of "(define (f x) (if x 2 3) (+ x 1))" '()))))
(check-equal! "refine: no constraint left" '(#f 4)
              (deferred-of "(define (f x y)
                              (if (and x y) (+ x y) 0) (cond [(not x) 1] [else 2]))
                            (define (g h) (if h (h 1) 0))"))

;;; and, or as values

;; The diags of body with (vhc std), without their locs, sorted.
(define (texts-of body)
  (list-sort string<? (map drop-loc (std-diags-of body))))

(check-equal! "or: a default" '(("f : opt(number) → number") ())
              (refine-of "(define (f x) (or x 0))" '(f)))
(check-equal! "or: a default of a known type"
              '(("f : opt(number) number → number") ())
              (refine-of "(define (f x d) (or x (+ d 0)))" '(f)))
(check-equal! "or: the default fixed before or after"
              '((("f : opt(number) number → number") ())
                (("f : opt(number) number → number") ()))
              (list (refine-of "(define (f x d) (or x d) (+ d 1))" '(f))
                    (refine-of "(define (f x d) (+ d 1) (or x d))" '(f))))
(check-equal! "or: two opts, alt 3"
              '(("search : α α list(pair(α, β)) → opt(pair(α, β))") ())
              (refine-of "(define (search a b al) (or (assq a al) (assq b al)))"
                         '(search)))
(check-equal! "or: a variable and an opt"
              '(("f : opt(pair(α, β)) α list(pair(α, β)) → opt(pair(α, β))") ())
              (refine-of "(define (f x k al) (or x (assq k al)))" '(f)))
(check-equal! "or: a bool last" '(("f : bool → bool") ())
              (refine-of "(define (f x) (or x #t))" '(f)))
;; The spec's known limit: f should not take a bool, and g should be an
;; error.
(check-equal! "or: the known limit" '(("f : α α → α" "g : () → bool") ())
              (refine-of "(define (f x d) (or (some x) d)) (define (g) (f #f #t))"
                         '(f g)))
(check-equal! "or: no alternative, the last arg free"
              '(("f : string string → number")
                ("2:21: this expression has type string, but each argument of the or \
but the last must be a bool or an opt"))
              (refine-of "(define (f x d) (or x d) (string-length x) (string-length d))"
                         '(f)))
(check-equal! "or: an arg that is a string later"
              '(("f : string → string")
                ("2:37: this expression has type string, but opt(string) was expected: \
the result of the or has type string"))
              (refine-of "(define (f x) (string-length x) (or x \"s\"))" '(f)))
;; The same, the other order: the verdict is the same, the error moves.
(check-equal! "or: an arg used as a string after"
              '(("f : opt(string) → number")
                ("2:41: this expression has type opt(string), but string was expected"))
              (refine-of "(define (f x) (or x \"s\") (string-length x))" '(f)))
(check-equal! "or: a bool, a number last"
              '(("f : list(α) → number")
                ("2:19: this expression has type bool, but opt(number) was expected: \
the result of the or has type number"))
              (refine-of "(define (f s) (or (null? s) 0))" '(f)))
(check-equal! "or: a number, the last arg free"
              '(("f : α → α")
                ("2:19: this expression has type number, but each argument of the or \
but the last must be a bool or an opt"))
              (refine-of "(define (f d) (or 1 d))" '(f)))
(check-equal! "or: a bool last, an opt first"
              '(("f : α list(pair(α, β)) → bool")
                ("2:22: this expression has type opt(pair(α, β)), but bool was expected: \
the result of the or has type bool"))
              (refine-of "(define (f k al) (or (assq k al) #f))" '(f)))
(check-equal! "or: an opt last, another opt first"
              '(("f : string → opt(number)")
                ("2:19: this expression has type opt(string), but opt(number) was \
expected: the result of the or has type opt(number)"))
              (refine-of "(define (f s) (or (getenv s) (string->number s)))" '(f)))
(check-equal! "or: a datum last"
              '(("f : α list(pair(α, number)) datum → datum")
                ("3:69: this expression has type opt(pair(α, number)), but the result \
of the or has type datum, and opt(datum) is not allowed"))
              (refine-of "(define (f k al d)
                           (+ (snd (car al)) 1) (datum-null? d) (or (assq k al) d))"
                         '(f)))
(check-equal! "or: an error last" '(("f : α list(pair(α, β)) → pair(α, β)") ())
              (refine-of "(define (f k al) (or (assq k al) (error 'f \"none\")))" '(f)))
(check-equal! "or: the STYLE let" '(("f : α list(pair(α, β)) → β") ())
              (refine-of "(define (f k env)
                           (let ([b (or (assq k env) (error 'f \"unbound\"))]) (snd b)))"
                         '(f)))
(check-equal! "or: one arg" '(("f : α → α" "g : number → number") ())
              (refine-of "(define (f x) (or x)) (define (g x) (or (+ x 1)))" '(f g)))
(check-equal! "or: one arg, no constraint" '(#f 0)
              (deferred-of "(define (f x) (or x)) (define (g x) (or (+ x 1)))"))
(check-equal! "or: three args, no constraint left" '(#f 2)
              (deferred-of "(define (f a b) (or a b 0))"))
(check-equal! "or: three args" '("f : opt(number) opt(number) → number")
              (types-of "(define (f a b) (or a b 0))" '(f)))
(check-equal! "or: G is an opt element, either order"
              '((("f : opt(α) α → α") ()) (("f : opt(α) α → opt(α)") ()))
              (list (refine-of "(define (f x d) (some d) (or x d))" '(f))
                    (refine-of "(define (f x d) (or x d) (some d))" '(f))))
(check-equal! "or: A is an opt element, either order"
              '(("opt(opt(α)) is not allowed: opt(α) can be #f")
                ("opt(opt(α)) is not allowed: opt(α) can be #f"))
              (list (texts-of "(define (f x d) (some x) (or x d))")
                    (texts-of "(define (f x d) (or x d) (some x))")))
(check-equal! "or: not, the fails refine" '(("ok? : opt(number) → bool") ())
              (refine-of "(define (ok? x) (or (not x) (> x 0)))" '(ok?)))
(check-equal! "or: a nested or passes its fails"
              '(("f : opt(number) opt(number) → bool") ())
              (refine-of "(define (f x y) (or (or (not x) (not y)) (> (+ x y) 0)))" '(f)))
;; A == G when the or_arg is posted: alt 2 is dead, it waits. The
;; assq then makes it alt 3.
(check-equal! "or: the same type twice"
              '(("search : list(α) β list(pair(β, γ)) → opt(pair(β, γ))") ())
              (refine-of "(define (search ts k al)
                           (if (pair? ts)
                               (or (search (cdr ts) k al) (search (cdr ts) k al))
                               (assq k al)))"
                         '(search)))
(check-equal! "or: the same variable twice" '(("f : bool → bool") ())
              (refine-of "(define (f x) (or x x))" '(f)))
(check-equal! "or: a test position is as before"
              '(("f : bool number → number") ())
              (refine-of "(define (f x n) (if (or x (= n 0)) 1 n))" '(f)))

(check-equal! "or: an and arg gives no fails"
              '(("f : bool opt(number) → number") ())
              (refine-of "(define (f x y) (or (and x y) 0))" '(f)))
;; The context makes the or a bool before its args are seen.
(check-equal! "or: G fixed by the context"
              '(("g : bool → number" "h : α list(pair(α, β)) bool → number")
                ("3:53: this expression has type opt(pair(α, β)), but bool was expected: \
the result of the or has type bool"))
              (refine-of "(define (g b) (if b 1 0))
                          (define (h k al d) (g (or (assq k al) d)))"
                         '(g h)))
;; The join on A adds no side condition to G: one error, and d is
;; still free for the test.
(check-equal! "or: the join on A, then a test on G"
              '(("f : opt(bool) bool → number")
                ("2:17: opt(opt(α)) is not allowed: opt(α) can be #f"))
              (refine-of "(define (f x d) (some x) (or x d) (if d 1 0))" '(f)))
(check-equal! "test: the join on A, then a test on B"
              '(("f : opt(bool) → number")
                ("2:15: opt(opt(α)) is not allowed: opt(α) can be #f"))
              (refine-of "(define (f x) (some x) (if x (if x 1 0) 0))" '(f)))

;; and.
(check-equal! "and: some of a pair's snd" '(("f : opt(pair(α, β)) → opt(β)") ())
              (refine-of "(define (f p) (and p (some (snd p))))" '(f)))
(check-equal! "and: the last arg is not a test"
              '(("f : α list(pair(α, string)) → string")
                ("3:79: this expression has type string, but a test was expected \
(a bool or an opt)"))
              (refine-of "(define (f k al) (string-length (snd (car al)))
                                                (let ([p (assq k al)]) (and p (snd p))))"
                         '(f)))
(check-equal! "and: the last test defaults" '(("f : opt(pair(α, bool)) → bool") ())
              (refine-of "(define (f p) (and p (snd p)))" '(f)))
(check-equal! "and: one arg" '(("f : α list(α) → opt(list(α))") ())
              (refine-of "(define (f x xs) (and (memq x xs)))" '(f)))
(check-equal! "and: in a cond =>" '(("f : condition → number") ())
              (refine-of "(define (f e)
                           (cond
                             [(and (message-condition? e) (some (condition-message e)))
                              => string-length]
                             [else 0]))"
                         '(f)))
(check-equal! "and: the same variable twice" '(("f : bool → bool") ())
              (refine-of "(define (f x) (and x x))" '(f)))
;; The second x is refined to number, then tested.
(check-equal! "and: an opt twice"
              '(("f : opt(number) → number")
                ("2:37: this expression has type number, but a test was expected \
(a bool or an opt)"))
              (refine-of "(define (f x) (+ (or x 0) 1) (and x x))" '(f)))
(check-equal! "and: the context's type flows into the last arg"
              '(("f : bool → number")
                ("2:27: this expression has type number, but a test was expected \
(a bool or an opt)"))
              (refine-of "(define (f c) (+ 1 (and c 2)))" '(f)))

;; The forcing order: two or_args with an opt arg on one env variable.
;; By loc, not by id: f2's group runs first, so its id is lower.
(check-equal! "or: forced by loc over two groups"
              '(("store : box(number)")
                ("4:45: this expression has type opt(string), but opt(number) was \
expected: the result of the or has type number"))
              (refine-of "(define store (box (unsafe-cast 0)))
                         (define (f1 s) (f2 s) (or (string->number s) (unbox store)))
                         (define (f2 s) (or (getenv s) (unbox store)))"
                         '(store)))
(check-equal! "or: forced by loc over two groups, swapped"
              '(("store : box(string)")
                ("4:52: this expression has type opt(number), but opt(string) was \
expected: the result of the or has type string"))
              (refine-of "(define store (box (unsafe-cast 0)))
                         (define (f2 s) (or (getenv s) (unbox store)))
                         (define (f1 s) (f2 s) (or (string->number s) (unbox store)))"
                         '(store)))
;; The inner or_arg is posted first, the outer goes first by loc.
(check-equal! "or: forced by loc in one group"
              '(("f : string string number → number")
                ("2:46: this expression has type opt(string), but opt(number) was \
expected: the result of the or has type number"))
              (refine-of "(define (f s t d) (or (string->number s) (or (getenv t) d)))"
                         '(f)))
;; Two kinds: the test is forced first in the first, the or_arg in the
;; second.
(check-equal! "or: a test forced before the or_arg"
              '(("f : α bool → bool")
                ("2:32: this expression has type opt(α), but bool was expected: \
the result of the or has type bool"))
              (refine-of "(define (f x d) (if d 1 0) (or (some x) d))" '(f)))
(check-equal! "or: the or_arg forced before a test"
              '(("f : opt(α) opt(α) → number")
                ("2:21: opt(opt(α)) is not allowed: opt(α) can be #f"))
              (refine-of "(define (f x d) (or (some x) d) (if d 1 0))" '(f)))
(check-equal! "or: no constraint left" '(#f 4)
              (deferred-of "(define (f x d) (or x d 0) (and x d))"))

;;; set!, assert and parameters

(check-equal! "set! of a local" '("f : () → number")
              (types-of "(define (f) (let ([n 0]) (set! n 2) n))" '(f)))
(check-equal! "set! of a top-level name" '("n : number" "reset-n : () → void")
              (types-of "(define n 0) (define (reset-n) (set! n 1))" '(n reset-n)))
(check-equal! "set! of a local: mismatch at the value"
              '("2:34: this expression has type string, but number was expected")
              (diags-of "(define (f) (let ([n 0]) (set! n \"a\") n))"))
(check-equal! "set! of a top-level name: mismatch at the value"
              '("2:34: this expression has type symbol, but number was expected")
              (diags-of "(define n 0) (define (f) (set! n 'a))"))
(check-equal! "set! in an inner lambda" '("f : number → number")
              (types-of "(define (f x)
                           (let ([t 0])
                             (let ([add (lambda (y) (set! t (+ t y)))]) (add x) t)))"
                        '(f)))
(check-equal! "set! two lambdas deep" '("f : number → number")
              (types-of "(define (f x)
                           (let ([t 0])
                             (let ([add (lambda (y) ((lambda (z) (set! t (+ t z))) y))])
                               (add x)
                               t)))"
                        '(f)))
(check-equal! "set! two lambdas deep: mismatch at the value"
              '("3:73: this expression has type string, but number was expected")
              (diags-of "(define (f)
                           (let ([t 0]) (lambda (y) (lambda (z) (set! t \"a\")))))"))
(check-equal! "set! is void"
              '("2:31: this expression has type void, but number was expected")
              (diags-of "(define n 0) (define (f) (+ 1 (set! n 2)))"))
(check-equal! "assert" '("f : number → number")
              (types-of "(define (f x) (assert (= x 1)) x)" '(f)))
(check-equal! "assert: a number"
              (list (string-append "2:21: " not-test-number))
              (diags-of "(define (f) (assert 1))"))
(check-equal! "parameter call" '("cur : parameter(number)" "f : () → number")
              (types-of "(define cur (make-parameter 0)) (define (f) (cur))" '(cur f)))
(check-equal! "Chez parameters" '("p : textual_port" "c : list(string)")
              (types-of "(define p (current-output-port)) (define c (command-line))"
                        '(p c)))
(check-equal! "parameter call with an arg"
              '("3:38: wrong number of arguments: expected 0, got 1"
                "3:70: this expression has type number, but string was expected")
              (diags-of "(define p (make-parameter 0))
                         (define (f) (p (error 'e \"m\" (string-length 1))))"))
(check-equal! "make-parameter with a filter"
              '("2:11: wrong number of arguments: expected 1, got 2")
              (diags-of "(define p (make-parameter 0 (lambda (x) x)))"))
(check-equal! "parameterize" '("f : () → string" "g : textual_port → void")
              (types-of "(define cur (make-parameter 0))
                         (define (f) (parameterize ([cur 1]) \"a\"))
                         (define (g p)
                           (parameterize ([current-output-port p]) (put-char p #\\a)))"
                        '(f g)))
(check-equal! "parameterize: value mismatch"
              '("3:58: this expression has type string, but number was expected")
              (diags-of "(define cur (make-parameter 0))
                         (define (f) (parameterize ([cur \"a\"]) 1))"))
(check-equal! "parameterize: several binds, a later one wrong"
              '("3:62: this expression has type string, but number was expected")
              (diags-of "(define a (make-parameter 0)) (define b (make-parameter 0))
                         (define (f) (parameterize ([a 1] [b \"x\"]) (+ (a) (b))))"))
(check-equal! "parameterize: not a parameter"
              '("2:42: this expression has type number, but parameter(α) was expected")
              (diags-of "(define n 0) (define (f) (parameterize ([n 1]) 2))"))

;;; Multiple values

(check-equal! "values: a helper and its let-values"
              '("two : () → values(number, string)" "f : () → number")
              (types-of "(define (two) (values 1 \"a\"))
                         (define (f)
                           (let-values ([(n s) (two)]) (+ n (string-length s))))"
                        '(two f)))
(check-equal! "values: (values e) is e"
              '("one-of : α → α" "f : () → values(number, number)")
              (types-of "(define (one-of x) (values x))
                         (define (f) (values (values 1 2)))"
                        '(one-of f)))
(check-equal! "values: none" '("none : () → values()")
              (types-of "(define (none) (values))" '(none)))
(check-equal! "values: recursive through let-values"
              '("split : list(number) → values(list(number), list(number))")
              (types-of "(define (split xs)
                           (cond
                             [(null? xs) (values '() '())]
                             [else
                              (let-values ([(neg pos) (split (cdr xs))])
                                (if (< (car xs) 0)
                                    (values (cons (car xs) neg) pos)
                                    (values neg (cons (car xs) pos))))]))"
                        '(split)))
(check-equal! "values: let*-values with 2, 1 and 0 formals" '("f : list(α) → number")
              (types-of "(define (f xs)
                           (let*-values ([(a b) (values 1 2)]
                                         [(n) (length xs)]
                                         [() (values)])
                             (+ a b n)))"
                        '(f)))
(check-equal! "values: named let" '("f : number → values(number, number)")
              (types-of "(define (f n)
                           (let loop ([i n] [acc 0])
                             (if (= i 0) (values i acc) (loop (- i 1) (+ acc i)))))"
                        '(f)))
(check-equal! "values: not the last of a body, and a top-level expression"
              '("f : () → number")
              (types-of "(define (f) (values 1 2) 3) (values 1 2)" '(f)))
(check-equal! "values: an error arm" '("f : bool → values(number, number)"
                                       "g : symbol → values(number, string)"
                                       "h : number → values(string, bool)")
              (types-of "(define (f c) (if c (values 1 2) (error 'f \"x\")))
                         (define (g k)
                           (case k [(a) (values 1 \"a\")] [else (error 'g \"x\" k)]))
                         (define (h n)
                           (cond [(= n 0) (error 'h \"x\")] [else (values \"a\" #t)]))"
                        '(f g h)))
(check-equal! "values: an error as a let value" '()
              (diags-of "(define (f) (let ([x (error 'f \"x\")]) (+ x 1)))"))
(check-equal! "values: a define of values"
              '("2:11: multiple values where one value is expected"
                "2:9: the type of x, α, is not solved by the end of the library")
              (diags-of "(define x (values 1 2))"))
(check-equal! "values: bound by let"
              '("2:22: multiple values where one value is expected")
              (diags-of "(define (f) (let ([x (values 1 2)]) x))"))
(check-equal! "values: one value for two formals"
              '("2:33: one value where 2 values are expected")
              (diags-of "(define (f) (let-values ([(a b) 1]) a))"))
(check-equal! "values: two values for one formal"
              '("2:31: multiple values where one value is expected")
              (diags-of "(define (f) (let-values ([(x) (values 1 2)]) x))"))
(check-equal! "values: wrong count"
              '("3:60: wrong number of values: expected 3, got 2")
              (diags-of "(define (two) (values 1 2))
                         (define (f) (let-values ([(a b c) (two)]) a))"))
(check-equal! "values: an arm of one value"
              '("2:34: one value where 2 values are expected")
              (diags-of "(define (f c) (if c (values 1 2) 1))"))
;; call-thunk is generalized at the end of its group, with one(β): a
;; later thunk can't return two values.
(check-equal! "values: a thunk in a later group"
              '("3:61: multiple values where one value is expected")
              (diags-of "(define (call-thunk f) (f))
                         (define (g) (call-thunk (lambda () (values 1 2))))"))
;; In one group the result is shared until the group end.
(check-equal! "values: a thunk in the same group"
              '("call-thunk : (() → values(number, number)) → values(number, number)"
                "g : () → values(number, number)")
              (types-of "(define (call-thunk f) (if #t (f) (g)))
                         (define (g) (call-thunk (lambda () (values 1 2))))"
                        '(call-thunk g)))
(check-equal! "values: a thunk of one value in a later group" '("g : () → number")
              (types-of "(define (call-thunk f) (f))
                         (define (g) (call-thunk (lambda () 1)))"
                        '(g)))

;; Value positions take one value.
(check-equal! "values: a call arg"
              '("2:16: multiple values where one value is expected")
              (diags-of "(define (f) (+ (values 1 2) 1))"))
(check-equal! "values: a set! value"
              '("2:34: multiple values where one value is expected")
              (diags-of "(define (f) (let ([n 0]) (set! n (values 1 2)) n))"))
(check-equal! "values: a record constructor arg and a mutator value"
              '("3:49: multiple values where one value is expected"
                "4:55: multiple values where one value is expected"
                "2:34: field v of cell has no type")
              (diags-of "(define-record-type cell (fields (mutable v)))
                         (define (f) (make-cell (values 1 2)))
                         (define (g c) (cell-v-set! c (values 1 2)))"))
(check-equal! "values: a parameterize value"
              '("3:56: multiple values where one value is expected")
              (diags-of "(define p (make-parameter 0))
                         (define (f) (parameterize ([p (values 1 2)]) (p)))"))
(check-equal! "values: tests"
              '("2:17: multiple values where one value is expected"
                "2:43: multiple values where one value is expected")
              (diags-of "(define (f) (if (values #t #f) 1 2) (when (values #t #f) 1))"))
(check-equal! "values: a case scrutinee"
              '("2:19: multiple values where one value is expected")
              (diags-of "(define (f) (case (values 1 2) [(1) 'a] [else 'b]))"))
(check-equal! "values: a callee"
              '("2:14: multiple values where one value is expected")
              (diags-of "(define (f) ((values car 1) '(1)))"))
(check-equal! "values: no value as an arg"
              '("2:21: no value where one value is expected")
              (diags-of "(define (f) (vector (values)))"))
(check-equal! "values: one value for no formals"
              '("2:38: one value where 0 values are expected")
              (diags-of "(define (f) (let-values ([() (values 1)]) 1))"))
;; Results reachable only through env (a mono top, a record field, a
;; top-level expression) are closed too: no panic, one(α) later.
(check-equal! "values: a thunk in a table"
              '("6:48: one value where 2 values are expected")
              (diags-of "(define t (make-eq-hashtable))
                         (define (reg!)
                           (hashtable-set! t 'k (lambda () (error 'x \"y\"))))
                         (define (use)
                           (let-values ([(a b) ((hashtable-ref t 'k (lambda () 1)))])
                             a))"))
(check-equal! "values: a thunk in a record field"
              (list "5:48: one value where 2 values are expected"
                    (string-append "2:34: the type of field v of cell, () → α, "
                                   "is not solved by the end of the library"))
              (diags-of "(define-record-type cell (fields v))
                         (define b (make-cell (lambda () (error 'x \"y\"))))
                         (define (use)
                           (let-values ([(a c) ((cell-v b))]) a))"))
(check-equal! "values: a thunk stored by a top-level expression"
              '("5:48: one value where 2 values are expected")
              (diags-of "(define t (make-eq-hashtable))
                         (hashtable-set! t 'k (lambda () (error 'x \"y\")))
                         (define (use)
                           (let-values ([(a b) ((hashtable-ref t 'k (lambda () 1)))])
                             a))"))
(check-equal! "values: a lambda returned by a lambda" '("mk : () → (() → α)")
              (types-of "(define (mk) (lambda () (error 'x \"y\")))" '(mk)))
(check-equal! "values: guard" '("f : () → values(number, number)")
              (types-of "(define (f) (guard (e [#t (values 1 2)]) (values 3 4)))" '(f)))
(check-equal! "values: guard, one value against two"
              '("2:31: multiple values where one value is expected")
              (diags-of "(define (f) (guard (e [#t 1]) (values 3 4)))"))
(check-equal! "values: a => receiver"
              '("f : list(pair(symbol, α)) → values(number, number)")
              (types-of "(define (f al)
                           (cond
                             [(assq 'k al) => (lambda (p) (values 1 2))]
                             [else (values 3 4)]))"
                        '(f)))
;; A result that holds its own type: an infinite type.
(check-equal! "values: a function that returns itself"
              '("2:13: infinite type: α = () → α"
                "3:51: infinite type: α = () → α"
                "4:49: infinite type: α = () → α"
                "5:46: infinite type: α = β → α")
              (diags-of "(define (f) f)
                         (define (g) (let loop () loop))
                         (define (k) (lambda () (k)))
                         (define (m x) (if x m (lambda (y) 1)))"))

(check-equal! "top-level expression" '()
              (diags-of "(define x 1) (string-length \"a\")"))

;;; Match

(define match-imports
  "(chezscheme) (vhc std) (vhc match) (prefix (ychr ground-types shapes) sh:)")

;; real-facts and the sample_core schema.
(define core-facts
  (append real-facts
          (let-values ([(facts msgs)
                        (schema->sigs (read-schema "build/gen" 'sample_core))])
            facts)))

(define core-imports
  "(chezscheme) (vhc std) (vhc match) (prefix (ychr ground-types sample_core) core:)")

;; The types of names with match-imports, and no diags.
(define (match-types-of body names)
  (let ([r (run-with real-facts match-imports body names)])
    (unless (null? (cadr r)) (error 'match-types-of "diags" (cadr r)))
    (car r)))

;; The diags of body with match-imports.
(define (match-diags-of body)
  (cadr (run-with real-facts match-imports body '())))

(check-equal! "match: constructors, nested" '("size : shapes:shape → number")
              (match-types-of
               "(define (size s)
                  (match s
                    [(sh:dot) 0]
                    [(sh:circle (sh:point x _) r) (+ x r)]
                    [(sh:square _ side) side]
                    [(sh:rect _ w h) (* w h)]
                    [(sh:group _ items) (length items)]))"
               '(size)))
(check-equal! "match: a var gets its field type"
              '("2:56: this expression has type number, but string was expected")
              (match-diags-of
               "(define (f s) (match s [(sh:circle _ r) (string-length r)] [else 0]))"))
(check-equal! "match: a parametric type"
              '("vals : shapes:tree(α) → list(α)" "sum : shapes:tree(number) → number")
              (match-types-of
               "(define (vals t)
                  (match t
                    [(sh:leaf) '()]
                    [(sh:node l v r) (append (vals l) (list v) (vals r))]))
                (define (sum t)
                  (match t [(sh:leaf) 0] [(sh:node l v r) (+ (sum l) v (sum r))]))"
               '(vals sum)))
(check-equal! "match: a list of pairs" '("keys : list(pair(α, β)) → list(α)")
              (match-types-of
               "(define (keys al)
                  (match al [() '()] [(cons (pair k _) rest) (cons k (keys rest))]))"
               '(keys)))
(check-equal! "match: an opt field, tested" '("lam-name : sample_core:expr → string")
              (car (run-with core-facts core-imports
                             "(define (lam-name e)
                                (match e
                                  [(core:lam name _ _)
                                   (if name (symbol->string name) \"\")]
                                  [else \"\"]))"
                             '(lam-name))))
(check-equal! "match: an opt field, not tested"
              '("3:77: this expression has type opt(symbol), but symbol was expected")
              (cadr (run-with core-facts core-imports
                              "(define (f e)
                                 (match e [(core:lam n _ _) (symbol->string n)]
                                   [else \"\"]))"
                              '())))
(check-equal! "match: () then a constructor"
              '("2:32: this pattern has type shapes:shape, but list(α) was expected")
              (match-diags-of "(define (f x) (match x [() 0] [(sh:dot) 1]))"))
(check-equal! "match: a list pattern on a point"
              '("2:41: this pattern has type list(α), but shapes:point was expected")
              (match-diags-of "(define (f) (match (sh:make-point 1 2) [(cons a _) a]))"))
(check-equal! "match: a sub-pattern of the wrong type, vars still bound"
              '("2:38: this pattern has type list(α), but number was expected")
              (match-diags-of
               "(define (f s) (match s [(sh:circle c ()) (sh:point-x c)] [else 1]))"))
(check-equal! "match: arms of two types"
              '("2:43: this expression has type string, but number was expected")
              (match-diags-of "(define (f s) (match s [(sh:dot) 0] [else \"a\"]))"))
(check-equal! "match: a tested subject" '("f : opt(list(number)) → number")
              (match-types-of "(define (f ps) (if ps (match ps [() 0] [(cons x _) x]) 0))"
                              '(f)))
(check-equal! "match: a pattern var, tested" '("g : list(opt(number)) → number")
              (match-types-of
               "(define (g ps) (match ps [(cons x _) (if x (+ x 1) 0)] [() 0]))" '(g)))
(check-equal! "match: two families on one subject"
              (list (string-append "2:38: this pattern has type sample_core:expr,"
                                   " but shapes:shape was expected"))
              (cadr (run-with
                     core-facts
                     (string-append match-imports
                                    " (prefix (ychr ground-types sample_core) core:)")
                     "(define (f x) (match x [(sh:dot) 0] [(core:lit v) 1]))"
                     '())))
(check-equal! "match: a pair subject" '("f : () → number")
              (match-types-of
               "(define (f) (match (pair 1 \"a\") [(pair a b) (+ a (string-length b))]))"
               '(f)))
(check-equal! "match: cons on a pair"
              (list (string-append "2:34: this pattern has type list(α),"
                                   " but pair(number, string) was expected"))
              (match-diags-of "(define (g) (match (pair 1 \"a\") [(cons a b) a]))"))
(check-equal! "match: a pattern var shadows a parameter"
              '("f : shapes:shape string → number")
              (match-types-of
               "(define (f s r)
                  (match s [(sh:circle _ r) (+ r 1)] [else (string-length r)]))"
               '(f)))
(check-equal! "match: a tested subject, a constructor first"
              '("f : opt(shapes:shape) → number")
              (match-types-of "(define (f e) (if e (match e [(sh:dot) 0] [else 1]) 2))"
                              '(f)))
(check-equal! "match: an opt subject"
              '("3:71: this pattern has type list(α), but opt(symbol) was expected")
              (cadr (run-with core-facts core-imports
                              "(define (f e)
                                 (match e [(core:lam n _ _) (match n [() 0] [else 1])]
                                   [else 2]))"
                              '())))
(check-equal! "match: set! of a pattern var" '("h : list(number) → number")
              (match-types-of
               "(define (h ps) (match ps [(cons x _) (set! x 1) x] [() 0]))" '(h)))

;;; Argument counts

(define area "(define area (case-lambda [(w) (* w w)] [(w h) (* w h)]))\n")

(check-equal! "shaped defines: no diag" '()
              (diags-of "(define (g x . r) (car r) (string-length x))
                         (define cl (case-lambda [(x) x] [(x y . z) z]))"))

;; Shapes and clauses.
(check-equal! "case-lambda: one type per clause"
              '("area : number → number | number number → number")
              (types-of area '(area)))
(check-equal! "case-lambda: poly clauses" '("cl : α → α | α β → β")
              (types-of "(define cl (case-lambda [(x) x] [(x y) y]))" '(cl)))
(check-equal! "case-lambda: a clause calls another"
              '("f : number → number | number number → number")
              (types-of "(define f (case-lambda [(x) (f x 0)] [(x y) (+ x y)]))" '(f)))
(check-equal! "case-lambda: a shared variable is generalized apart"
              '("f : α → α | α number → α")
              (types-of "(define f (case-lambda [(x) (f x 1)] [(x y) x]))
                         (define (g) (f \"a\") (f 1 2))"
                        '(f)))
(check-equal! "rest top" '("f : α α* → list(α)")
              (types-of "(define (f x . r) (cons x r))" '(f)))
(check-equal! "a rest parameter is a list" '("g : string* → number")
              (types-of "(define (g . r) (string-length (car r)))" '(g)))
(check-equal! "a call before the rest lambda is inferred"
              '("g : () → list(number)" "f : number* → list(number)")
              (types-of "(define (g) (f 1 2)) (define (f . xs) (g) xs)" '(g f)))
(check-equal! "local case-lambda: called by count" '("f : () → number")
              (types-of "(define (f)
                           (let ([h (case-lambda [(x) x] [(x y) (+ x y)])])
                             (h 1)
                             (h 1 2)))"
                        '(f)))
(check-equal! "local rest lambda: mono"
              '("2:44: this expression has type string, but number was expected")
              (diags-of "(define (f) (let ([h (lambda xs xs)]) (h 1 \"a\")))"))
(check-equal! "letrec rest lambda: a call before its value" '("f : () → number")
              (types-of "(define (f)
                           (letrec ([a (lambda () (b 1 2))]
                                    [b (lambda xs (length xs))])
                             (a)))"
                        '(f)))
(check-equal! "internal define with a rest" '("f : () → number")
              (types-of "(define (f) (define (g x . r) (length r)) (g 1 2 3))" '(f)))
(check-equal! "one-clause case-lambda as a value" '("f : () → list(number)")
              (types-of "(define one (case-lambda [(x) (+ x 1)]))
                         (define (f) (map one (list 1)))"
                        '(f)))
(check-equal! "argument counts: no local left" #f
              (caddr (run (string-append
                           area
                           "(define (r x . ys) ys)
                            (define (f)
                              (let ([h (case-lambda [(x) x] [(x . y) x])])
                                (define (g . zs) zs)
                                (h 1) (h 1 2) (g 1) (r 1) (area 1 2)))")
                          '())))
(check-equal! "case-lambda: not solved"
              '("3:44: set! of g is not supported: it has several signatures"
                "2:9: the type of g, α → α | β γ → β, is not solved by the end of the \
library")
              (diags-of "(define g (case-lambda [(x) x] [(x y) x]))
                         (define (h) (set! g 1))"))

;; letrec: a case-lambda and a rest lambda that call each other.
(check-equal! "letrec: a case-lambda calls a rest lambda" '("f : () → number")
              (types-of "(define (f)
                           (letrec ([a (case-lambda [() (b 1)] [(x) x])]
                                    [b (lambda (y . z) (a y))])
                             (a)))"
                        '(f)))
(check-equal! "case-lambda: a clause returns values"
              '("v : () → values(number, number) | α → values(number, number)")
              (types-of "(define v (case-lambda [() (values 1 2)] [(x) (v)]))" '(v)))

;; Calls.
(check-equal! "map: by count" '("f : list(list(α)) → list(α)")
              (types-of "(define (f x) (map car x))" '(f)))
(check-equal! "map: no signature takes the count"
              '("2:13: no signature of map takes 1 argument: it takes 2, 3 or 4")
              (diags-of "(define (f) (map car))"))
(check-equal! "map: a mismatch in the picked signature"
              '("2:32: this expression has type list(number), but list(string) was \
expected")
              (diags-of "(define (f) (map string-length (list 1)))"))
(check-equal! "newline and display: by count" '("f : textual_port → void")
              (types-of "(define (f p) (newline) (display 1 p) (newline p))" '(f)))
(check-equal! "own case-lambda: no signature takes the count"
              '("3:13: no signature of area takes 3 arguments: it takes 1 or 2")
              (diags-of (string-append area "(define (f) (area 1 2 3))")))
(check-equal! "own case-lambda: a wrong arg in clause 2"
              '("3:21: this expression has type string, but number was expected")
              (diags-of (string-append area "(define (f) (area 1 \"a\"))")))
(check-equal! "local case-lambda: no signature takes the count"
              '("2:56: no signature of h takes 0 arguments: it takes 1 or 2")
              (diags-of "(define (f) (let ([h (case-lambda [(x) x] [(x y) y])]) (h)))"))
(check-equal! "overlapping clauses: the first that fits" '("a : number" "b : string")
              (types-of "(define g (case-lambda [(x) 1] [(x . r) \"a\"]))
                         (define a (g 1))
                         (define b (g 1 2))"
                        '(a b)))
(check-equal! "one rest signature: the plain count message"
              '("2:36: wrong number of arguments: expected at least 2, got 1")
              (diags-of "(define (f x y . r) x) (define (h) (f 1))"))
(check-equal! "no fit: the result is left free"
              '("3:11: no signature of area takes 3 arguments: it takes 1 or 2"
                "3:9: the type of x, α, is not solved by the end of the library")
              (diags-of (string-append area "(define x (area 1 2 3))")))

;;; value-of

(check-equal! "several signatures as a value: open at group end"
              '("2:13: map has several signatures, and this use does not say which: \
(α → β) list(α) → list(β) | (α β → γ) list(α) list(β) → list(γ) | \
(α β γ → δ) list(α) list(β) list(γ) → list(δ)")
              (diags-of "(define (f) map)"))
(check-equal! "own shaped names as values: open at group end"
              '("4:39: area has several signatures, and this use does not say which: \
number → number | number number → number"
                "4:44: r has a rest parameter, and this use does not say how many \
arguments it takes: α* → list(α)"
                "4:72: h has a rest parameter, and this use does not say how many \
arguments it takes: α* → list(α)")
              (diags-of (string-append
                         area
                         "(define (r . xs) xs)
                          (define (f) area r (let ([h (lambda xs xs)]) h))")))
;; g's type is still a variable when f uses it as a value: it must be
;; typed, not taken for a rest name (a value-of would give another
;; diag).
(check-equal! "a group member as a value before its define"
              '("3:44: this expression has type number, but string was expected")
              (diags-of "(define (f) (let ([h g]) (string-length (h 1))))
                         (define (g x) (f) x)"))

;; By count: types.
(check-equal! "value-of: + at fold-left" '("f : list(number) → number")
              (types-of "(define (f xs) (fold-left + 0 xs))" '(f)))
(check-equal! "value-of: < at sort" '("f : list(number) → list(number)")
              (types-of "(define (f xs) (sort < xs))" '(f)))
(check-equal! "value-of: display's 1-arg sig" '("f : list(α) → void")
              (types-of "(define (f xs) (for-each display xs))" '(f)))
(check-equal! "value-of: display's 2-arg sig"
              '("f : list(α) list(textual_port) → void")
              (types-of "(define (f xs ps) (for-each display xs ps))" '(f)))
(check-equal! "value-of: own case-lambda" '("f : list(number) → list(number)")
              (types-of (string-append area "(define (f ws) (map area ws))") '(f)))
(check-equal! "value-of: local case-lambda picks its clause" '("f : list(α) → list(α)")
              (types-of "(define (f xs)
                           (let ([h (case-lambda [(x) x] [(x y) y])]) (map h xs)))"
                        '(f)))
(check-equal! "value-of: rest lambda at 2 args" '("t : list(number) → number")
              (types-of "(define (add . xs) (apply + xs))
                         (define (t xs) (fold-left add 0 xs))"
                        '(t)))
(check-equal! "value-of: apply is not a value-of" '("f : list(number) → number")
              (types-of "(define (f xs) (apply + xs))" '(f)))
(check-equal! "value-of: overlap takes the first clause" '("f : list(α) → list(number)")
              (types-of "(define h (case-lambda [(x) 1] [(x) \"a\"]))
                         (define (f xs) (map h xs))"
                        '(f)))
(check-equal! "value-of: decided later in the group" '("f : () → number")
              (types-of (string-append area "(define (f) (let ([h area]) (h 1)))") '(f)))
(check-equal! "value-of: decided by a later group" '("g : number number → number")
              (types-of "(define g +) (define (k) (g 1 2))" '(g)))
(check-equal! "value-of: in an if" '("f : bool → number")
              (types-of "(define (f c) ((if c + -) 1 2))" '(f)))
(check-equal! "value-of: not is still a test" '("f : () → (bool → bool)")
              (types-of "(define (f) not)" '(f)))
(check-equal! "value-of: a 2-sig name with an opt result"
              '("f : list(string) → list(opt(number))")
              (types-of "(define (f xs) (map string->number xs))" '(f)))
(let ([r (run "(define cl (case-lambda [(x) x] [(x y) (map cl (list x))]))" '(cl))])
  (check-equal! "value-of: own shaped name in its own group"
                '(("cl : α → α | α β → list(α)") ())
                (list (car r) (cadr r)))
  (check-equal! "value-of: own shaped name in its own group: no local left" #f (caddr r)))

;; Errors.
(check-equal! "value-of: the picked clause does not unify"
              '("3:23: this expression has type list(string), but list(number) was \
expected")
              (diags-of (string-append area "(define (f) (map area (list \"a\")))")))
(check-equal! "value-of: no signature takes the count"
              '("3:21: no signature of area takes 3 arguments: it takes 1 or 2")
              (diags-of (string-append area "(define (f xs) (map area xs xs xs))")))
(check-equal! "value-of: not a function"
              '("3:16: no signature of area has type number: it has number → number | \
number number → number")
              (diags-of (string-append area "(define (f) (+ area 1))")))
(check-equal! "value-of: several signatures, open at group end"
              '("3:13: area has several signatures, and this use does not say which: \
number → number | number number → number")
              (diags-of (string-append area "(define (f) area)")))
(check-equal! "value-of: a rest signature, open at group end"
              '("2:13: + has a rest parameter, and this use does not say how many \
arguments it takes: number* → number")
              (diags-of "(define (f) +)"))
(check-equal! "value-of: open at the library end, then unsolved"
              '("3:11: area has several signatures, and this use does not say which: \
number → number | number number → number"
                "3:9: the type of g, α, is not solved by the end of the library")
              (diags-of (string-append area "(define g area)")))
(check-equal! "value-of: the count is never known"
              '("2:18: + has a rest parameter, and this use does not say how many \
arguments it takes: number* → number")
              (diags-of "(define (f g) (g +))"))
(check-equal! "value-of: specials are not values"
              '("2:21: values cannot be used as a value"
                "3:46: error cannot be used as a value"
                "4:38: format cannot be used as a value")
              (diags-of "(define (f xs) (map values xs))
                         (define (g xs) (map error xs))
                         (define (v) format)"))
(check-equal! "value-of: no deferred left after an error" '(#f 1)
              (deferred-of (string-append area "(define (f) area)")))
(check-equal! "specials: calls, no diag" '()
              (diags-of "(define (f x) (values x x) (error 'f \"m\" 1) (not x))"))
(check-equal! "value-of: a special as a mono value is not solved either"
              '("2:11: values cannot be used as a value"
                "2:9: the type of v, α, is not solved by the end of the library")
              (diags-of "(define v values)"))
(check-equal! "value-of: not a function, schemes and use type named together"
              '("2:18: no signature of map has type list(ε): it has \
(α → β) list(α) → list(β) | (α β → γ) list(α) list(β) → list(γ) | \
(α β γ → δ) list(α) list(β) list(γ) → list(δ)")
              (diags-of "(define (f) (car map))"))

;; A test on a shaped name: the test reports, the value_of is dropped.
(check-equal! "value-of: a test on an own shaped name"
              '(("f : () → number")
                ("3:17: area is a function, but a test was expected (a bool or an \
opt): it has number → number | number number → number"))
              (let ([r (run (string-append area "(define (f) (if area 1 0))") '(f))])
                (list (car r) (cadr r))))
(check-equal! "value-of: a test on an import with a rest"
              '("2:19: + is a function, but a test was expected (a bool or an opt): \
it has number* → number")
              (diags-of "(define (f) (when + 1))"))
(check-equal! "value-of: the last arg of an and as a value"
              '("3:22: area is a function, but a test was expected (a bool or an \
opt): it has number → number | number number → number")
              (diags-of (string-append area "(define (f x) (and x area))")))
(check-equal! "value-of: a test on a shaped name, no deferred left" '(#f 2)
              (deferred-of (string-append area "(define (f) (if area 1 0))")))

;; All four kinds on env variables, in one library: a test, an or_arg
;; and an unquote on the element of a mono box, and a value_of on
;; another. Later groups decide them. The order of the defines doesn't
;; change the types or the diags.
(let ([defs '("(define cell (box '()))"
              "(define (t) (if (car (unbox cell)) 1 0))"
              "(define (o n) (or (car (unbox cell)) n))"
              "(define (u) `(,(car (unbox cell))))"
              "(define (d) (set-box! cell (list (some 1))))"
              "(define fcell (box (unsafe-cast 0)))"
              "(define (sf) (set-box! fcell +))"
              "(define (w) ((unbox fcell) 1 2))"
              "(define (i x) x)")]
      [names '(cell t o u d fcell sf w i)])
  (define (texts ds)
    (let ([r (run-std (apply string-append (map (lambda (d) (string-append d " ")) ds))
                      names)])
      (list (car r) (list-sort string<? (map drop-loc (cadr r))))))
  (define (pick is) (map (lambda (i) (list-ref defs i)) is))
  (define expected (texts defs))
  (check-equal! "four kinds: the types and the diag"
                '(("cell : box(list(opt(number)))" "t : () → number" "o : number → number"
                   "u : () → datum" "d : () → void" "fcell : box(number number → number)"
                   "sf : () → void" "w : () → number" "i : α → α")
                  ("this expression has type opt(number), but unquote takes a datum, \
symbol, number, string, char, bool or bytevector"))
                expected)
  (check-equal! "four kinds: reversed" expected (texts (reverse defs)))
  (check-equal! "four kinds: the deciders first" expected
                (texts (pick '(4 7 0 5 1 2 3 6 8))))
  (check-equal! "four kinds: the deciders last" expected
                (texts (pick '(8 6 3 2 1 5 0 7 4)))))

;; More counts.
(check-equal! "value-of: one import at two counts in one function"
              '("f : list(number) list(number) → list(list(number))")
              (types-of "(define (f xs ys) (list (map + xs) (map + xs ys)))" '(f)))
(check-equal! "value-of: a rest with fixed params widened to 3"
              '("k : list(number) list(number) list(number) → list(number)")
              (types-of "(define (sf a . xs) (fold-left + a xs))
                         (define (k xs ys zs) (map sf xs ys zs))"
                        '(k)))
(check-equal! "value-of: a rest clause before a fixed one" '("k : () → list(number)")
              (types-of "(define (k) (let ([x (case-lambda [xs 1] [(x) \"a\"])])
                                       (map x (list 1))))"
                        '(k)))
;; The signatures of cl hold b's env variable, but the use type at q
;; does not meet env: an error at q's group end, and s and s2 are fine.
(check-equal! "value-of: signatures in env do not make it wait"
              '("4:43: cl has several signatures, and this use does not say which: \
() → list(α) | α → α")
              (diags-of "(define b (box '()))
                         (define cl (case-lambda [() (unbox b)] [(x) x]))
                         (define (q k) (k cl))
                         (define (s) (q (lambda (h) (h 1))))
                         (define (s2) (q (lambda (h) (h))))
                         (define (r) (set-box! b (list 1)))"))

;; apply.
(check-equal! "apply: a rest prim" '("f : list(string) → string")
              (types-of "(define (f xs) (apply string-append xs))" '(f)))
(check-equal! "apply: fixed args first" '("f : list(number) → number")
              (types-of "(define (f xs) (apply + 1 2 xs))" '(f)))
(check-equal! "apply: too few args before the list"
              '("2:16: apply of - needs at least 1 argument before the list, got 0")
              (diags-of "(define (f xs) (apply - xs))"))
(check-equal! "apply: too few args before the list, plural"
              '("2:16: apply of char=? needs at least 2 arguments before the list, got 1")
              (diags-of "(define (f xs) (apply char=? #\\a xs))"))
(check-equal! "apply: no list"
              '("2:13: wrong number of arguments: expected at least 2, got 1")
              (diags-of "(define (f) (apply car))"))
(check-equal! "apply: own rest names"
              '("f : list(number) → list(number)" "g : list(α) → number")
              (types-of "(define (r x . ys) (cons x ys))
                         (define (f xs) (apply r 1 xs))
                         (define (g xs) (let ([h (lambda ys (length ys))]) (apply h xs)))"
                        '(f g)))
(check-equal! "apply: overlapping clauses"
              '("4:48: apply of g is ambiguous: with 0 arguments before the list, its \
signature for 1 argument could run"
                "5:48: apply of g is ambiguous: with 1 argument before the list, its \
signature for 1 argument could run")
              (diags-of "(define g (case-lambda [(x) 1] [(x . r) 2]))
                         (define (f xs) (apply g 1 2 xs))
                         (define (h xs) (apply g xs))
                         (define (k xs) (apply g 1 xs))"))
;; Stricter than needed: first fit never reaches the fixed clause.
(check-equal! "apply: the rest clause first"
              '("3:48: apply of g is ambiguous: with 1 argument before the list, its \
signature for 2 arguments could run")
              (diags-of "(define g (case-lambda [(x . r) 1] [(x y) 2]))
                         (define (f xs) (apply g 1 xs))
                         (define (h xs) (apply g 1 2 3 xs))"))
(check-equal! "apply: several rest signatures"
              '("3:48: apply of g is ambiguous: it has several signatures with a rest \
parameter")
              (diags-of "(define g (case-lambda [(x . r) 1] [(x y . r) 2]))
                         (define (f xs) (apply g 1 2 xs))"))
(check-equal! "apply: a local case-lambda" '("f : list(α) → number")
              (types-of "(define (f xs)
                           (let ([h (case-lambda [(x) x] [(x y . r) (+ x y)])])
                             (apply h 1 2 xs)))"
                        '(f)))
(check-equal! "apply: no rest"
              '("2:23: apply needs a function with a rest parameter"
                "3:48: apply needs a function with a rest parameter"
                "4:48: apply needs a function with a rest parameter"
                "5:48: apply needs a function with a rest parameter"
                "7:48: apply needs a function with a rest parameter"
                "8:48: apply needs a function with a rest parameter")
              (diags-of "(define (f xs) (apply car xs))
                         (define (g xs) (apply values xs))
                         (define (h xs) (apply not xs))
                         (define (k xs) (apply (if #t car cadr) xs))
                         (define (two a b) (+ a b))
                         (define (m xs) (apply two xs))
                         (define (r xs) (apply raise xs))"))
(check-equal! "apply: a name with no type" '("2:23: no type for list?")
              (diags-of "(define (f xs) (apply list? xs))"))
(check-equal! "apply: format, printf and error"
              '("f : list(α) → string" "g : list(α) → void"
                "h : bool list(α) → values(number, number)")
              (types-of "(define (f xs) (apply format \"~a\" 1 xs))
                         (define (g xs) (apply printf \"~a\" xs))
                         (define (h x xs) (if x (values 1 2) (apply error 'f \"m\" xs)))"
                        '(f g h)))
(check-equal! "apply: format, printf and error, bad args"
              '("2:30: this expression has type number, but string was expected"
                "3:54: this expression has type string, but symbol was expected"
                "4:41: apply of printf needs at least 1 argument before the list, got 0")
              (diags-of "(define (f xs) (apply format 1 xs))
                         (define (g xs) (apply error \"f\" \"m\" xs))
                         (define (h xs) (apply printf xs))"))
(check-equal! "apply: the fixed args, then the list"
              '("2:34: this expression has type number, but string was expected"
                "2:36: this expression has type list(number), but list(string) was \
expected")
              (diags-of "(define (f) (apply string-append 1 (list 2)))"))

;; set!.
(check-equal! "set! of a rest name"
              '("3:44: set! of f is not supported: it has a rest parameter"
                "2:10: the type of f, α* → list(α), is not solved by the end of the \
library")
              (diags-of "(define (f . xs) xs)
                         (define (g) (set! f 1))"))
(check-equal! "set! of a local case-lambda"
              '("3:77: set! of h is not supported: it has several signatures")
              (diags-of "(define (g)
                           (let ([h (case-lambda [(x) x] [(x y) y])]) (set! h 1)))"))

;;; Errors and format

(check-equal! "errors and format: types"
              '("f : α → β" "g : () → string" "h : () → void" "k : condition → α")
              (types-of "(define (f x) (error 'f \"m\" x 1 \"s\"))
                         (define (g) (format \"~a ~a\" 1 'a))
                         (define (h) (printf \"x\"))
                         (define (k c) (raise c))"
                        '(f g h k)))
(check-equal! "raise: an arm next to values"
              '("f : bool condition → values(number, number)")
              (types-of "(define (f b c) (if b (values 1 2) (raise c)))" '(f)))
(check-equal! "raise: not a condition"
              '("2:20: this expression has type symbol, but condition was expected")
              (diags-of "(define (f) (raise 'oops))"))
(check-equal! "errors and format: too few args"
              '("2:13: wrong number of arguments: expected at least 2, got 1"
                "3:38: wrong number of arguments: expected at least 1, got 0"
                "4:38: wrong number of arguments: expected 1, got 0"
                "5:40: wrong number of arguments: expected 1, got 2"
                "6:38: wrong number of arguments: expected at least 1, got 0"
                "7:38: wrong number of arguments: expected 1, got 2"
                "7:45: this expression has type symbol, but condition was expected")
              (diags-of "(define (f) (error 'f))
                         (define (g) (format))
                         (define (h) (raise))
                         (define (k c) (raise c c))
                         (define (p) (printf))
                         (define (q) (raise 'a 'b))"))
(check-equal! "format: count error keeps the result"
              '(("s : string")
                ("2:11: wrong number of arguments: expected at least 1, got 0"))
              (let ([r (run "(define s (format))" '(s))])
                (list (car r) (cadr r))))
(check-equal! "error: args checked after a count error"
              '("2:13: wrong number of arguments: expected at least 2, got 1"
                "2:25: this expression has type string, but number was expected"
                "2:20: this expression has type number, but symbol was expected")
              (diags-of "(define (f) (error (+ 1 \"a\")))"))
(check-equal! "error: who and msg"
              '("2:20: this expression has type string, but symbol was expected"
                "3:48: this expression has type symbol, but string was expected")
              (diags-of "(define (f) (error \"f\" \"m\"))
                         (define (g) (error 'g 'm))"))
(check-equal! "format: the first arg is the string"
              '("2:21: this expression has type bool, but string was expected")
              (diags-of "(define (f) (format #f \"~a\" 1))"))
(check-equal! "specials and apply in one library" '()
              (diags-of "(define (f x xs c)
                           (not x) (values x x) (apply + xs) (raise c)
                           (error 'f \"m\") (format \"~a\" x) (printf \"~a\" x))"))
;; guard.
(check-equal! "guard: the var is a condition" '("f : () → string")
              (types-of "(define (f) (guard (c [#t (condition-message c)]) \"a\"))" '(f)))
(check-equal! "guard: the var is not a number"
              '("2:30: this expression has type condition, but number was expected")
              (diags-of "(define (f) (guard (c [#t (+ c 1)]) 0))"))
(check-equal! "guard: an => clause" '("f : (() → number) → number")
              (car (run-with real-facts "(chezscheme) (vhc std)"
                             "(define (f t)
                                (guard (c [(lexical-error-position c) => (lambda (n) n)])
                                  (t)))"
                             '(f))))
(check-equal! "guard: no else, no diag" '()
              (diags-of "(define (f t)
                           (guard (e [(error? e) (condition-message e)]) \"a\"))"))
(check-equal! "guard: the first clause fixes the result"
              '("2:33: this expression has type number, but string was expected")
              (diags-of "(define (f) (guard (c [#t \"a\"]) 1))"))
(check-equal! "guard: open results next to values"
              '("f : () → values(number, number)" "g : () → values(number, string)"
                "h : (() → α) → α")
              (types-of "(define (f) (guard (e [(error? e) (raise e)]) (values 1 2)))
                         (define (g) (guard (e [#t (values 1 \"a\")]) (error 'g \"m\")))
                         (define (h t) (guard (e [(error? e) (raise e)]) (t)))"
                        '(f g h)))
;; The var shadows an outer c in the clauses only. In nested guards the
;; inner body sees the outer var.
(check-equal! "guard: scope of the var"
              '("f : string → string" "g : string → string")
              (types-of "(define (f c)
                           (guard (c [#t (condition-message c)]) (string-append c \"!\")))
                         (define (g c)
                           (guard (c [#t (guard (c [#t (condition-message c)])
                                           (condition-message c))])
                             (string-append c \"!\")))"
                        '(f g)))

;;; Records

(check-equal! "records: the types of the names"
              '("make-job : number symbol → job" "job? : α → bool" "job-id : job → number"
                "job-state : job → symbol" "job-state-set! : job symbol → void")
              (types-of "(define-record-type job (fields id (mutable state)))
                         (define (f) (make-job 1 'a))"
                        '(make-job job? job-id job-state job-state-set!)))
(check-equal! "records: names given in the form"
              '("new-job : number symbol → job" "is-job? : α → bool"
                "job-num : job → number" "set-job-num! : job number → void"
                "job-st : job → symbol")
              (types-of "(define-record-type (job new-job is-job?)
                           (fields (mutable id job-num set-job-num!)
                                   (immutable state job-st)))
                         (define (f) (new-job 1 'a))"
                        '(new-job is-job? job-num set-job-num! job-st)))
(check-equal! "records: a predicate on two types" '()
              (diags-of "(define-record-type job (fields id))
                         (define (f) (job? 1) (job? \"a\") (make-job 1))"))
(check-equal! "records: no fields" '("make-unit : () → unit")
              (types-of "(define-record-type unit (fields)) (define (f) (make-unit))"
                        '(make-unit)))
(check-equal! "records: a field fixed in a later group" '("get : job → number")
              (types-of "(define-record-type job (fields id))
                         (define (get j) (job-id j))
                         (define (f) (+ (get (make-job 1)) 1))"
                        '(get)))
;; get is not generalized over the field: two types are an error, and a
;; plain mismatch (neither f nor g uses the field directly).
(check-equal! "records: a field is not generalized"
              '("5:55: this expression has type number, but string was expected")
              (diags-of "(define-record-type job (fields id))
                         (define (get j) (job-id j))
                         (define (f j) (+ (get j) 1))
                         (define (g j) (string-length (get j)))"))
(check-equal! "records: conflict with the constructor"
              '("4:53: field state of job used as symbol at t.sls:3:48 and as string at t.sls:4:53")
              (diags-of "(define-record-type job (fields id state))
                         (define j (make-job 1 'a))
                         (define (f) (string-length (job-state j)))"))
(check-equal! "records: conflict at a mutator"
              '("4:56: field state of job used as symbol at t.sls:3:48 and as string at t.sls:4:56")
              (diags-of "(define-record-type job (fields id (mutable state)))
                         (define j (make-job 1 'a))
                         (define (f) (job-state-set! j \"x\"))"))
;; Link in get, fixed in mk, conflict in bad: the message cites mk.
(check-equal! "records: the use that fixed the field is cited"
              '("5:57: field id of job used as number at t.sls:4:49 and as string at t.sls:5:57")
              (diags-of "(define-record-type job (fields id))
                         (define (get j) (job-id j))
                         (define (mk) (make-job 1))
                         (define (bad j) (string-length (job-id j)))"))
;; '() gives list(α), the accessor inside the cons makes it
;; list(string): the accessor is cited, not the '().
(check-equal! "records: the use that made the field more precise is cited"
              '("7:45: field tags of bx used as list(string) at t.sls:6:55 and as list(number) at t.sls:7:45")
              (diags-of "(define-record-type bx (fields f (mutable tags)))
                         (define (mk x) (make-bx x '()))
                         (define b1 (mk \"s\"))
                         (define (tags-bad)
                           (bx-tags-set! b1 (cons \"x\" (bx-tags b1)))
                           (bx-tags-set! b1 (list 1)))"))
;; The accessor in the let links the field, string-length fixes it
;; through s: the let's accessor is cited.
(check-equal! "records: a field fixed through a let"
              '("4:43: field id of job used as string at t.sls:3:49 and as number at t.sls:4:43")
              (diags-of "(define-record-type job (fields id))
                         (define (f j) (let ([s (job-id j)]) (string-length s)))
                         (define (g j) (+ (job-id j) 1))
                         (define (h) (make-job \"a\"))"))
(check-equal! "records: names as values"
              '("ids : job → number" "m : number → job")
              (types-of "(define-record-type job (fields id))
                         (define (ap f x) (f x))
                         (define (ids j) (ap job-id j))
                         (define m make-job)
                         (define j (m 1))"
                        '(ids m)))
(check-equal! "records: another record to an accessor"
              '("5:43: this expression has type b, but a was expected")
              (diags-of "(define-record-type a (fields x))
                         (define-record-type b (fields y))
                         (define v (make-b 1)) (define w (make-a 1))
                         (define (f) (a-x v))"))
(check-equal! "records: an accessor's result unused" '()
              (diags-of "(define-record-type job (fields id))
                         (define (f j) (job-id j) 1)
                         (define (g) (make-job 1))"))
(check-equal! "records: wrong counts"
              '("3:40: wrong number of arguments: expected 1, got 2"
                "3:55: wrong number of arguments: expected 1, got 2"
                "3:68: wrong number of arguments: expected 1, got 0")
              (diags-of "(define-record-type job (fields id))
                         (define (f j) (make-job 1 2) (job-id j j) (job?))
                         (define (g) (make-job 1))"))
(let ([r (run "(define-record-type job (fields id tags x))
               (define j (make-job 1 '() (job-x j)))"
              '())])
  (check-equal! "records: unsolved fields"
                '("2:36: the type of field tags of job, list(α), is not solved by the end of the library"
                  "2:41: field x of job has no type")
                (cadr r))
  (check-equal! "records: unsolved fields, the iface"
                '("job = (id : number, tags : list(α), x : β)")
                (iface-records r)))
(check-equal! "records: a top whose type holds an unsolved field"
              '("2:31: the type of field v of r, list(α), is not solved by the end of the library"
                "3:34: the type of y, list(α), is not solved by the end of the library")
              (diags-of "(define-record-type r (fields v w))
                         (define y (r-v (make-r '() 1)))"))
(check-equal! "records: every record in the iface, in source order"
              '("b = (y : string, z : a)" "a = (x : number)" "c = ()")
              (records-of "(define-record-type b (fields y z))
                           (define-record-type a (fields x))
                           (define-record-type c (fields))
                           (define v (make-b \"s\" (make-a 1)))"))
(check-equal! "records: no local left" #f
              (caddr (run "(define-record-type job (fields id))
                           (define (f) (let ([x 1]) (make-job x)))"
                          '())))

;;; Any child, any form

(check-equal! "a fresh result fits any expected type" '()
              (diags-of "(define (f) (string-length (error 'f \"m\")))"))

;; str with each E replaced by e.
(define (fill-e str e)
  (apply string-append
         (map (lambda (c) (if (char=? c #\E) e (string c))) (string->list str))))

;; Each child of every form is inferred: E has an error, in every
;; child position. E's result is fresh (it's an error call), so it
;; fits any position.
(let* ([e "(error 'e \"m\" (string-length 1))"]
       [body (string-append
              "(define n 0) (define cur (make-parameter 0))
               (define (f x xs)
                 (if E E E)
                 (cond [E E] [E => E] [else E])
                 (case E [(1) E] [else E])
                 (when E E) (unless E E) (and E E) (or E E)
                 (set! n E) (assert E)
                 (guard (e [E E] [else E]) E)
                 (let*-values ([(q r) (begin E (div-and-mod 7 2))]) E)
                 (parameterize ([E E]) E)
                 `(a ,E ,@E)
                 (match E [() E] [else E])
                 (values E E) (map E E) (not E))
               (define (g y . r) E)
               (define cl (case-lambda [(y) E] [(y . z) E]))
               E")]
       [text (fill-e body e)]
       [ds (cadr (run-with real-facts "(chezscheme) (vhc match)" text '()))]
       [msg "this expression has type number, but string was expected"])
  (check-equal! "an error in each child of every form is reported" 44 (length ds))
  (check! "all are the mismatch"
          (for-all (lambda (d) (string=? msg (substring d (- (string-length d)
                                                             (string-length msg))
                                                        (string-length d))))
                   ds)))
;; A rest formal: the binding is an error, its children are still
;; inferred.
(check-equal! "rest formals in let-values: children still inferred"
              '("2:26: rest formals in let-values are not supported"
                "2:57: this expression has type number, but string was expected"
                "3:46: this expression has type number, but string was expected"
                "4:42: rest formals in let-values are not supported"
                "4:60: this expression has type number, but string was expected")
              (diags-of
               "(define (f) (let-values ([(q . r) (begin (string-length 1) (values 1 2))])
                              (string-length 1))
                            (let-values ([r (string-length 1)]) (car r)))"))

;;; Schemas

(define shapes-imports "(chezscheme) (prefix (ychr ground-types shapes) sh:)")

(check-equal! "schema maker" '("p : shapes:point")
              (car (run-with real-facts shapes-imports "(define p (sh:make-point 1 2))"
                             '(p))))
(check-equal! "schema maker: bad arg"
              '("2:26: this expression has type string, but number was expected")
              (cadr (run-with real-facts shapes-imports
                              "(define p (sh:make-point \"a\" 2))" '())))
