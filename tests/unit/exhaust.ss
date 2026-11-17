;;; Tests for (checker exhaust): missing cases and redundant clauses on
;;; hand-written matrices, a property test against brute force, the
;;; helpers on real source, and the library typing clean.
(import (chezscheme) (tests harness) (tests unit-util) (vhc std)
        (checker exhaust)
        (checker schema)
        (only (tests front-end) ast-of)
        (prefix (ychr ground-types sx) sx:)
        (prefix (ychr ground-types xpat) xp:))

;;; Helpers

(define w xp:x_wild)

(define (sh c . args) (xp:make-x_con (xp:make-k_con 'shapes c) args))
(define (core c . args) (xp:make-x_con (xp:make-k_con 'sample_core c) args))
(define (nil) (xp:make-x_con xp:k_nil '()))
(define (kons a b) (xp:make-x_con xp:k_cons (list a b)))
(define (pr a b) (xp:make-x_con xp:k_pair (list a b)))

(define shapes-sc (read-schema "build/gen" 'shapes))
(define core-sc (read-schema "build/gen" 'sample_core))

;; family-of for the shapes and sample_core schemas.
(define (family-of m c)
  (case m
    [(shapes) (ctors->family m (schema-ctor-family shapes-sc c))]
    [(sample_core) (ctors->family m (schema-ctor-family core-sc c))]
    [else (error 'family-of "unknown module" m)]))

(define prefixes (list (pair 'shapes "sh:") (pair 'sample_core "core:")))

;; head-of for the shapes and sample_core schemas, and for pt below
;; (the name itself).
(define (head-of m c)
  (case m
    [(shapes) (schema-ctor-head shapes-sc c)]
    [(sample_core) (schema-ctor-head core-sc c)]
    [(pt) c]
    [else (error 'head-of "unknown module" m)]))

;; The missing case as a string, or #f.
(define (missing . rows)
  (let ([p (missing-case family-of rows)])
    (and p (example->string prefixes head-of p))))

;; The indexes of the redundant rows.
(define (dead . rows)
  (redundant-clauses family-of rows))

;;; Missing cases

;; An else after rows with no missing case (#f below) is never used.

(check-equal! "missing: no rows" "_" (missing))
(check-equal! "missing: enum, complete" #f (missing (sh 'red) (sh 'green) (sh 'blue)))
(check-equal! "missing: enum, last" "(sh:blue)" (missing (sh 'red) (sh 'green)))
(check-equal! "missing: enum, first in schema order" "(sh:red)" (missing (sh 'green)))
(check-equal! "missing: one constructor" #f (missing (sh 'point w w)))
(define all-shapes
  (list (sh 'dot) (sh 'circle w w) (sh 'square w w) (sh 'rect w w w) (sh 'group w w)))
(check-equal! "missing: all shapes" #f (apply missing all-shapes))
(check-equal! "missing: a shape" "(sh:group _ _)"
              (missing (sh 'dot) (sh 'circle w w) (sh 'square w w) (sh 'rect w w w)))
(define nested-rows
  (list (sh 'group (sh 'red) w)
        (sh 'group (sh 'green) w)
        (sh 'group (sh 'blue) (nil))
        (sh 'group (sh 'blue) (kons (sh 'dot) w))
        (sh 'group (sh 'blue) (kons (sh 'circle w w) w))
        (sh 'dot) (sh 'circle w w) (sh 'square w w) (sh 'rect w w w)))
(check-equal! "missing: nested 3 deep" "(sh:group (sh:blue) (cons (sh:square _ _) _))"
              (apply missing nested-rows))
(check-equal! "missing: list, () only" "(cons _ _)" (missing (nil)))
(check-equal! "missing: list, cons only" "()" (missing (kons w w)))
(check-equal! "missing: list, two elements" "(cons _ (cons _ _))"
              (missing (nil) (kons w (nil))))
(check-equal! "missing: list, one element" "(cons _ ())"
              (missing (nil) (kons w (kons w w))))
(define list-rows (list (nil) (kons w (nil)) (kons w (kons w w))))
(check-equal! "missing: list, complete" #f (apply missing list-rows))
(check-equal! "missing: list of pairs" "(cons (pair (sh:green) _) _)"
              (missing (nil) (kons (pr (sh 'red) w) w)))
(check-equal! "missing: pair of enums" "(pair (sh:green) (sh:green))"
              (missing (pr (sh 'red) w) (pr w (sh 'red))))
(check-equal! "missing: pair of enums, complete" #f
              (missing (pr (sh 'red) w) (pr (sh 'green) w) (pr (sh 'blue) w)))
(check-equal! "missing: parametric tree" "(sh:node (sh:node _ _ _) _ _)"
              (missing (sh 'leaf) (sh 'node (sh 'leaf) w w)))
(define tree-rows (list (sh 'leaf) (sh 'node w w w)))
(check-equal! "missing: tree, complete" #f (apply missing tree-rows))
(define rename-rows
  (list (core 'lit w) (core 'ref w w) (core 'prim w w) (core 'app (core 'lit w) w)
        (core 'lam w w w) (core 'branch w w w) (core 'local w w) (core 'seq w)
        (core 'hole)))
(check-equal! "missing: rename-expr! without its app clause" "(core:app (core:ref _ _) _)"
              (apply missing rename-rows))
(define rename-rows-full
  (append (list-head rename-rows 4) (list (core 'app w w)) (list-tail rename-rows 4)))
(check-equal! "missing: rename-expr!" #f (apply missing rename-rows-full))
(check-equal! "missing: a column of variables only" "(pair _ (sh:blue))"
              (missing (pr w (sh 'red)) (pr w (sh 'green))))

;;; Redundant clauses

(check-equal! "dead: by one row above" '(3)
              (dead (sh 'red) (sh 'green) (sh 'blue) (sh 'red)))
(check-equal! "dead: by two rows together" '(2)
              (dead (pr (sh 'red) w) (pr w (sh 'red)) (pr (sh 'red) (sh 'red))))
(check-equal! "dead: by three rows together" '(3)
              (dead (nil) (kons w (nil)) (kons w (kons w w)) (kons w w)))
(check-equal! "dead: a duplicate row deep" '(1)
              (dead (sh 'circle (sh 'point w w) w) (sh 'circle (sh 'point w w) w)))
(check-equal! "dead: after a wider row" '(1)
              (dead (sh 'group w w) (sh 'group (sh 'red) (nil))))
(check-equal! "dead: every dead row" '(1 2) (dead (sh 'red) (sh 'red) (sh 'red)))
(check-equal! "dead: none in all shapes" '() (apply dead all-shapes))
(check-equal! "dead: none in nested" '() (apply dead nested-rows))
(check-equal! "dead: none in list" '() (apply dead list-rows))
(check-equal! "dead: none in tree" '() (apply dead tree-rows))
(check-equal! "dead: none in rename-expr!" '() (apply dead rename-rows-full))
(check-equal! "dead: app clauses in the wrong order" '(1)
              (dead (core 'app w w) (core 'app (core 'lit w) w)))

;;; A catch-all: a variable or _ as the whole pattern
;;
;; The front end rejects these (its catch-all is else), but the rows
;; still work.

(check-equal! "catch-all: alone" #f (missing w))
(check-equal! "catch-all: last" #f (missing (sh 'red) w))
(check-equal! "catch-all: clauses after it" '(1 2) (dead w (sh 'red) (sh 'circle w w)))
(check-equal! "catch-all: a second one" '(2) (dead (sh 'red) w w))
(check-equal! "catch-all: last, nothing dead" '() (dead (sh 'red) (sh 'green) w))
(check-equal! "catch-all: covers a list" #f (missing (kons w (nil)) w))

;;; Printing

(check-equal! "example: nullary in parens" "(sh:dot)"
              (example->string prefixes head-of (sh 'dot)))
(check-equal! "example: ()" "()" (example->string prefixes head-of (nil)))
(check-equal! "example: cons" "(cons _ _)" (example->string prefixes head-of (kons w w)))
(check-equal! "example: pair" "(pair _ _)" (example->string prefixes head-of (pr w w)))
(check-equal! "example: _" "_" (example->string prefixes head-of w))
(check-equal! "example: another prefix" "(s2:circle (s2:point _ _) _)"
              (example->string (list (pair 'shapes "s2:")) head-of
                               (sh 'circle (sh 'point w w) w)))
(check-error! "example: a module with no prefix"
              (lambda () (example->string '() head-of (sh 'dot))))

;;; Property test
;;
;; Random matrices on the types t = a | b(t) | c(t, t), list(t) and
;; pair(t, list(t)), against brute force on every value of depth 4 at
;; most. Patterns have only _ at depth 4, so cutting a value at depth 4
;; value below depth 3 (to a or ()) keeps which rows match it: these
;; values decide every answer exactly.

;; Our own generator, so the numbers don't change with Chez.
(define seed 12345)
(define (rand n)
  (set! seed (mod (+ (* seed 1103515245) 12345) 2147483648))
  (mod (quotient seed 65536) n))

(define (pt c . args) (xp:make-x_con (xp:make-k_con 'pt c) args))

(define pt-family
  (list (xp:make-xctor (xp:make-k_con 'pt 'a) 0)
        (xp:make-xctor (xp:make-k_con 'pt 'b) 1)
        (xp:make-xctor (xp:make-k_con 'pt 'c) 2)))

(define (pt-family-of m c)
  (if (eq? m 'pt) pt-family (error 'pt-family-of "unknown module" m)))

(define pt-prefixes (list (pair 'pt "")))

(define (key-eq? a b)
  (if (and (xp:k_con? a) (xp:k_con? b))
      (and (eq? (xp:k_con-module a) (xp:k_con-module b))
           (eq? (xp:k_con-con a) (xp:k_con-con b)))
      (eq? a b)))

;; Does pattern p match value v?
(define (matches? p v)
  (or (xp:x_wild? p)
      (and (key-eq? (xp:x_con-key p) (xp:x_con-key v))
           (for-all matches? (xp:x_con-args p) (xp:x_con-args v)))))

(define (value-eq? a b)
  (and (key-eq? (xp:x_con-key a) (xp:x_con-key b))
       (for-all value-eq? (xp:x_con-args a) (xp:x_con-args b))))

;; A random pattern of type ty ('t, 'list or 'pair). Constructors only
;; while d > 0. Not _ when top?.
(define (gen-pat ty d top?)
  (if (and (not top?) (or (= d 0) (= (rand 3) 0)))
      w
      (case ty
        [(t) (case (rand 3)
               [(0) (pt 'a)]
               [(1) (pt 'b (gen-pat 't (- d 1) #f))]
               [else (let* ([x (gen-pat 't (- d 1) #f)] [y (gen-pat 't (- d 1) #f)])
                       (pt 'c x y))])]
        [(list) (if (= (rand 2) 0)
                    (nil)
                    (let* ([x (gen-pat 't (- d 1) #f)] [y (gen-pat 'list (- d 1) #f)])
                      (kons x y)))]
        [else (let* ([x (gen-pat 't (- d 1) #f)] [y (gen-pat 'list (- d 1) #f)])
                (pr x y))])))

;; Every value of type ty with depth d at most.
(define (values-of ty d)
  (define (cross f xs ys)
    (apply append (map (lambda (x) (map (lambda (y) (f x y)) ys)) xs)))
  (case ty
    [(t) (if (= d 1)
             (list (pt 'a))
             (let ([sub (values-of 't (- d 1))])
               (append (list (pt 'a))
                       (map (lambda (x) (pt 'b x)) sub)
                       (cross (lambda (x y) (pt 'c x y)) sub sub))))]
    [(list) (if (= d 1)
                (list (nil))
                (cons (nil)
                      (cross kons (values-of 't (- d 1)) (values-of 'list (- d 1)))))]
    [else (cross pr (values-of 't (- d 1)) (values-of 'list (- d 1)))]))

;; p with each _ replaced by the smallest value of its type.
(define (fill ty p)
  (if (xp:x_wild? p)
      (case ty [(t) (pt 'a)] [(list) (nil)] [else (pr (pt 'a) (nil))])
      (let ([k (xp:x_con-key p)] [args (xp:x_con-args p)])
        (cond
          [(xp:k_cons? k) (kons (fill 't (car args)) (fill 'list (cadr args)))]
          [(xp:k_pair? k) (pr (fill 't (car args)) (fill 'list (cadr args)))]
          [else (xp:make-x_con k (map (lambda (a) (fill 't a)) args))]))))

(define all-values
  (list (cons 't (values-of 't 4)) (cons 'list (values-of 'list 4))
        (cons 'pair (values-of 'pair 4))))

(check-equal! "property: values of each type" '(183 92 91)
              (map (lambda (e) (length (cdr e))) all-values))

;; Is there a cons inside the tail of a cons in p?
(define (nested-cons? p)
  (and (xp:x_con? p)
       (or (and (xp:k_cons? (xp:x_con-key p))
                (let ([tail (cadr (xp:x_con-args p))])
                  (and (xp:x_con? tail) (xp:k_cons? (xp:x_con-key tail)))))
           (exists nested-cons? (xp:x_con-args p)))))

(define (rows->string rows)
  (apply string-append
         (map (lambda (r) (string-append " " (example->string pt-prefixes head-of r)))
              rows)))

;; Does some row match v?
(define (covered? rows v)
  (exists (lambda (r) (matches? r v)) rows))

;; n random rows of type ty. A row is _ with chance 1/6.
(define (gen-rows ty n)
  (if (= n 0)
      '()
      (let ([r (if (= (rand 6) 0) w (gen-pat ty 3 #t))])
        (cons r (gen-rows ty (- n 1))))))

;; The redundant rows by brute force: every value of vs that a row
;; matches, a row above matches too.
(define (brute-dead rows vs)
  (let loop ([rs rows] [above '()] [i 0])
    (cond
      [(null? rs) '()]
      [(for-all (lambda (v) (or (not (matches? (car rs) v)) (covered? above v)))
                vs)
       (cons i (loop (cdr rs) (cons (car rs) above) (+ i 1)))]
      [else (loop (cdr rs) (cons (car rs) above) (+ i 1))])))

(define matrix-count 600)
(define tys '(t list pair))

;; What the matrices had, to check that the generator is not broken.
(define-record-type counts
  (fields (mutable missing) (mutable dead) (mutable nested) (mutable wild-col)
          (mutable wild-row) (mutable by-type)))

;; Checks one matrix against brute force. #f if it agrees, else a string
;; that says what failed. Counts it into c.
(define (check-matrix i c)
  (let* ([ty (list-ref tys (rand 3))]
         [rows (gen-rows ty (+ 1 (rand 6)))]
         [vs (cdr (assq ty all-values))]
         [mc (missing-case pt-family-of rows)]
         [rc (redundant-clauses pt-family-of rows)]
         [uncovered (filter (lambda (v) (not (covered? rows v))) vs)]
         [brute (brute-dead rows vs)])
    (define (fail what)
      (format "matrix ~a (~a):~a: ~a; missing-case ~a, redundant ~a"
              i ty (rows->string rows) what
              (if mc (example->string pt-prefixes head-of mc) "none") rc))
    (when mc (counts-missing-set! c (+ 1 (counts-missing c))))
    (unless (null? rc) (counts-dead-set! c (+ 1 (counts-dead c))))
    (when (exists nested-cons? rows)
      (counts-nested-set! c (+ 1 (counts-nested c))))
    (when (and (eq? ty 'pair)
               (for-all (lambda (r)
                          (or (xp:x_wild? r) (xp:x_wild? (car (xp:x_con-args r)))))
                        rows))
      (counts-wild-col-set! c (+ 1 (counts-wild-col c))))
    (when (exists xp:x_wild? rows)
      (counts-wild-row-set! c (+ 1 (counts-wild-row c))))
    (let ([e (assq ty (counts-by-type c))]) (set-cdr! e (+ 1 (cdr e))))
    (cond
      [(not (eq? (not mc) (null? uncovered)))
       (fail (format "~a values uncovered" (length uncovered)))]
      [(and mc (not (exists (lambda (v) (value-eq? v (fill ty mc))) vs)))
       (fail "the example is not a value of the type")]
      [(and mc (exists (lambda (v) (and (matches? mc v) (covered? rows v))) vs))
       (fail "a value of the example matches a row")]
      [(not (equal? rc brute))
       (fail (format "brute force says redundant ~a" brute))]
      [else #f])))

(let* ([c (make-counts 0 0 0 0 0 (map (lambda (ty) (cons ty 0)) tys))]
       [failed (let loop ([i 0])
                 (cond
                   [(= i matrix-count) #f]
                   [(check-matrix i c) => (lambda (msg) msg)]
                   [else (loop (+ i 1))]))])
  (printf "property: ~a matrices, ~a with a missing case, ~a with a dead row, "
          matrix-count (counts-missing c) (counts-dead c))
  (printf "~a with a nested cons, ~a pairs with an all-_ first column, "
          (counts-nested c) (counts-wild-col c))
  (printf "~a with a _ row, by type ~a\n" (counts-wild-row c) (counts-by-type c))
  (check! "property: agrees with brute force" (or failed #t))
  (let ([tenth (quotient matrix-count 10)])
    (check! "property: enough missing cases" (> (counts-missing c) tenth))
    (check! "property: enough exhaustive matrices"
            (< (counts-missing c) (- matrix-count tenth)))
    (check! "property: enough _ rows" (> (counts-wild-row c) tenth))
    (check! "property: enough dead rows" (> (counts-dead c) tenth))
    (check! "property: enough nested cons" (> (counts-nested c) (quotient tenth 2)))
    (check! "property: some all-_ columns" (> (counts-wild-col c) 5))
    (check! "property: every type"
            (for-all (lambda (e) (> (cdr e) (* 2 tenth))) (counts-by-type c)))))

;;; On real source

;; The patterns of the match in the second form of the library body.
(define (patterns-of body)
  (let-values ([(lib diags)
                (ast-of (string-append
                         "(library (t) (export)"
                         " (import (chezscheme) (vhc std) (vhc match)"
                         " (prefix (ychr ground-types shapes) sh:)"
                         " (prefix (ychr ground-types shapes) s2:))\n"
                         "(define s sh:dot)\n" body ")"))])
    (unless (null? diags) (error 'patterns-of "diags" diags))
    (let* ([b (sx:top_define-bind (sx:at-node (cadr (sx:library-body lib))))]
           [m (sx:at-node (sx:bind-value b))])
      (map sx:match_clause-pattern (map sx:at-node (sx:e_match-clauses m))))))

(define src-patterns
  (patterns-of
   (string-append "(define x (match s [(s2:group (sh:red) _) 0] [(sh:circle p _) 1]"
                  " [() 2] [(cons x _) 3] [(pair a b) 4]))")))

(check-equal! "source: rows"
              (map (lambda (p) (example->string prefixes head-of p))
                   (list (sh 'group (sh 'red) w) (sh 'circle w w)
                         (nil) (kons w w) (pr w w)))
              (map (lambda (p) (example->string prefixes head-of (pattern->xpat p)))
                   src-patterns))
(check-equal! "source: first prefix wins" '((shapes . "s2:"))
              (pattern-prefixes head-of src-patterns))
(check-equal! "source: another source"
              '((shapes . "sh:"))
              (pattern-prefixes
               head-of
               (patterns-of "(define x (match s [(sh:dot) 0] [(s2:circle _ _) 1]))")))

;; The keys and arities of a family, as strings.
(define (family->strings fam)
  (map (lambda (c)
         (format "~a/~a" (xp:k_con-con (xp:xctor-key c)) (xp:xctor-arity c)))
       fam))

;; The family of constructor c of the shapes schema.
(define (shapes-family c)
  (ctors->family 'shapes (schema-ctor-family shapes-sc c)))

(check-equal! "family: shape"
              '("dot/0" "circle/2" "square/2" "rect/3" "group/2")
              (family->strings (shapes-family 'circle)))
(check-equal! "family: color" '("red/0" "green/0" "blue/0")
              (family->strings (shapes-family 'red)))
(check-equal! "family: tree" '("leaf/0" "node/3")
              (family->strings (shapes-family 'node)))
(check-equal! "family: module" 'shapes
              (xp:k_con-module (xp:xctor-key (car (shapes-family 'red)))))
(check-equal! "schema-ctor-arity" '(0 2 3)
              (map (lambda (c) (schema-ctor-arity shapes-sc c)) '(dot circle node)))
(check-error! "schema-ctor-family: no such constructor"
              (lambda () (schema-ctor-family shapes-sc 'nope)))
(check-error! "schema-ctor-arity: no such constructor"
              (lambda () (schema-ctor-arity shapes-sc 'nope)))

;;; The library types clean

(let-values ([(status out err)
              (run-capture
               (string-append (scheme-bin)
                              " --script bin/vhc-check checker/exhaust.sls"))])
  (check-equal! "exhaust.sls types with no diag" "" (string-append out err))
  (check! "exhaust.sls: status 0" (= status 0)))

;;; Escaped names: the example uses the pattern head, not the source
;;; name (tests/unit/data/scope/ychr/ground-types/names.schema.scm).

(define names-sc (read-schema "tests/unit/data/scope" 'names))

(define (names-head-of m c)
  (if (eq? m 'names)
      (schema-ctor-head names-sc c)
      (error 'names-head-of "unknown module" m)))

(define (nm c . args) (xp:make-x_con (xp:make-k_con 'names c) args))

(define wild-at (sx:make-at (sx:make-loc "t.sls" 1 2) sx:p_wild))

(check-equal! "escaped: example" "(n:a__u2f__b _)"
              (example->string (list (pair 'names "n:")) names-head-of (nm 'a/b w)))
(check-equal! "escaped: family" '("a/b/1" "vhc-core/0")
              (family->strings (ctors->family 'names (schema-ctor-family names-sc 'a/b))))
(check-equal! "escaped: prefix of a pattern" '((names . "n:"))
              (pattern-prefixes
               names-head-of
               (list (sx:make-at (sx:make-loc "t.sls" 1 1)
                                 (sx:make-p_con 'n:a__u2f__b 'names 'a/b
                                                (list wild-at))))))
(check-error! "a pattern that doesn't end with its head raises"
              (lambda ()
                (pattern-prefixes
                 names-head-of
                 (list (sx:make-at (sx:make-loc "t.sls" 1 1)
                                   (sx:make-p_con 'n:a/b 'names 'a/b '()))))))
