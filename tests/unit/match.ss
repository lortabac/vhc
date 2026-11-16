;;; Tests for (vhc match), over the generated shapes library
;;; (tests/unit/chr/shapes.chr), lists and pairs.
(import (chezscheme) (tests harness) (tests unit-util) (vhc match) (vhc std)
        (prefix (ychr ground-types shapes) sh:))

;;; Helpers

(define (point x y) (sh:make-point x y))

;; The message of a condition, or #f.
(define (message-of e)
  (and (message-condition? e) (condition-message e)))

;; Runs thunk. Returns the condition it raises, or #f.
(define (raised thunk)
  (guard (e [else e])
    (thunk)
    #f))

;; Passes if expanding form raises a syntax violation from match whose
;; message has text in it.
(define (check-syntax-error! name text form)
  (let ([e (raised
            (lambda ()
              (eval form (environment '(chezscheme) '(vhc match) '(vhc std)
                                      '(prefix (ychr ground-types shapes) sh:)))))])
    (check! name (and (syntax-violation? e)
                      (eq? 'match (condition-who e))
                      (contains? (message-of e) text)))))

;;; Exports

(check-equal! "exports" '(match) (environment-symbols (environment '(vhc match))))

;;; Constructors

(define (area s)
  (match s
    [(sh:dot) 0]
    [(sh:circle _ r) (* 3 r r)]
    [(sh:square _ side) (* side side)]
    [(sh:rect _ w h) (* w h)]
    [(sh:group _ items) (fold-left + 0 (map area items))]))

(check-equal! "nullary" 0 (area sh:dot))
(check-equal! "circle" 12 (area (sh:make-circle (point 0 0) 2)))
(check-equal! "same arity, other constructor" 9 (area (sh:make-square (point 0 0) 3)))
(check-equal! "three fields" 6 (area (sh:make-rect (point 0 0) 2 3)))

(check-equal! "fields by position" '(1 2 3 4 5)
              (match (sh:make-rect (point 1 2) 3 4)
                [(sh:rect (sh:point x y) w h) (list x y w h 5)]))

(check-equal! "nested pattern" '(7 8 9)
              (match (sh:make-circle (point 7 8) 9)
                [(sh:circle (sh:point x y) r) (list x y r)]))

(check-equal! "nested pattern fails, next clause" 'other
              (match (sh:make-node (sh:make-node sh:leaf 1 sh:leaf) 2 sh:leaf)
                [(sh:node (sh:leaf) x _) 'left-leaf]
                [(sh:node _ _ _) 'other]))

(let ([p (point 1 1)])
  (check! "binds a whole field"
          (eq? p (match (sh:make-square p 2)
                   [(sh:square c _) c]))))

;;; Nullary constructors

(define (color-name c)
  (match c
    [(sh:red) "red"]
    [(sh:green) "green"]
    [(sh:blue) "blue"]))

(check-equal! "enum" '("red" "green" "blue")
              (map color-name (list sh:red sh:green sh:blue)))

(check-equal! "nullary field" "green"
              (match (sh:make-group sh:green '())
                [(sh:group (sh:red) _) "red"]
                [(sh:group (sh:green) _) "green"]
                [else "other"]))

;;; Parametric types

(define (tree-sum t)
  (match t
    [(sh:leaf) 0]
    [(sh:node l x r) (+ (tree-sum l) x (tree-sum r))]))

(define (tree-strings t)
  (match t
    [(sh:leaf) '()]
    [(sh:node l x r) (append (tree-strings l) (list x) (tree-strings r))]))

(check-equal! "tree of numbers" 6
              (tree-sum (sh:make-node (sh:make-node sh:leaf 1 sh:leaf) 2
                                      (sh:make-node sh:leaf 3 sh:leaf))))

(check-equal! "tree of strings" '("a" "b")
              (tree-strings (sh:make-node sh:leaf "a"
                                          (sh:make-node sh:leaf "b" sh:leaf))))

;;; Lists and pairs

(define (len xs)
  (match xs
    [() 0]
    [(cons _ rest) (+ 1 (len rest))]))

(check-equal! "list" 3 (len '(a b c)))
(check-equal! "empty list" 0 (len '()))

(define (two? xs)
  (match xs
    [(cons _ (cons _ ())) #t]
    [else #f]))

(check-equal! "exactly two" '(#f #f #t #f)
              (map two? '(() (a) (a b) (a b c))))

(check-equal! "second element" 'b
              (match '(a b c)
                [(cons _ (cons y _)) y]))

(check-equal! "list field" '(3 4)
              (match (sh:make-group sh:red
                                    (list (sh:make-circle (point 0 0) 3)
                                          (sh:make-square (point 0 0) 4)))
                [(sh:group _ (cons (sh:circle _ r) (cons (sh:square _ s) ())))
                 (list r s)]))

(check-equal! "pair" '(1 2)
              (match (pair 1 2)
                [(pair k v) (list k v)]))

(check-equal! "nested pair" '(1 2 3)
              (match (pair (pair 1 2) 3)
                [(pair (pair a b) c) (list a b c)]))

(define (lookup key alist)
  (match alist
    [() #f]
    [(cons (pair k v) rest) (if (eq? k key) v (lookup key rest))]))

(check-equal! "alist" 2 (lookup 'b (list (pair 'a 1) (pair 'b 2))))
(check-equal! "alist miss" #f (lookup 'z (list (pair 'a 1))))

;;; More than 8 fields

(check-equal! "wide" '(1 2 3 4 5 6 7 8 9)
              (match (sh:make-wide 1 2 3 4 5 6 7 8 9)
                [(sh:wide a b c d e f g h i) (list a b c d e f g h i)]))

;;; Clause order and else

(check-equal! "first match wins" 'first
              (match (sh:make-circle (point 0 0) 1)
                [(sh:circle _ _) 'first]
                [(sh:circle _ r) 'second]))

(check-equal! "else as the only clause" 'else
              (match sh:dot
                [else 'else]))

(let ([outer 'outer])
  (check-equal! "else sees outer variables" 'outer
                (match sh:dot
                  [(sh:circle _ _) 'circle]
                  [else outer])))

;;; No clause matches

(let ([e (raised (lambda () (match sh:dot [(sh:circle _ _) 'circle])))])
  (check! "no match: error" (error? e))
  (check-equal! "no match: who" 'match (condition-who e))
  (check-equal! "no match: message" "no clause matches" (message-of e))
  (check-equal! "no match: irritants" (list sh:dot) (condition-irritants e)))

(check! "no match: value of another type"
        (error? (raised (lambda () (match sh:red [(sh:circle _ _) 'circle])))))

(check! "no match: a list"
        (error? (raised (lambda () (match '(1) [() 'empty])))))

;;; Wrong number of fields

;; The checker checks the count (D151), so match has no runtime guard.
;; See Note [match expansion].

;; The names of the symbols in x, a tree of pairs and vectors. Names,
;; not symbols: expand gives library ids as gensyms.
(define (symbol-names x)
  (cond
    [(symbol? x) (list (symbol->string x))]
    [(pair? x) (append (symbol-names (car x)) (symbol-names (cdr x)))]
    [(vector? x) (symbol-names (vector->list x))]
    [else '()]))

(let ([names (symbol-names
              (expand '(lambda (s)
                         (match s
                           [(sh:dot) 0]
                           [(sh:circle _ r) r]
                           [(sh:wide a b c d e f g h i) i]))
                      (environment '(chezscheme) '(vhc match)
                                   '(prefix (ychr ground-types shapes) sh:))))])
  (check! "expansion reads with term-arg" (and (member "term-arg" names) #t))
  (check! "expansion has no term-arity" (not (member "term-arity" names)))
  (check! "expansion has no assertion-violation"
          (not (member "assertion-violation" names))))

;; What a wrong count does in unchecked code.
(check-equal! "too few fields: matches, the rest ignored" 1
              (match (sh:make-rect (point 0 0) 1 2) [(sh:rect _ w) w]))
(check-equal! "no fields on an n-ary: matches" 'c
              (match (sh:make-circle (point 0 0) 1) [(sh:circle) 'c]))
(check-equal! "an extra _ reads nothing" 'd
              (match sh:dot [(sh:dot _) 'd]))
(check! "too many fields: the last one again"
        (match (sh:make-circle (point 0 0) 1) [(sh:circle _ r x) (eq? r x)]))
(check! "too many fields, more than 8: Chez raises"
        (assertion-violation?
         (raised (lambda ()
                   (match (sh:make-wide 1 2 3 4 5 6 7 8 9)
                     [(sh:wide a b c d e f g h i j) j])))))
(check! "a field of a nullary: Chez raises"
        (assertion-violation? (raised (lambda () (match sh:dot [(sh:dot x) x])))))

;;; The scrutinee

(let ([count 0])
  (check-equal! "scrutinee evaluated once" 'dot
                (match (begin (set! count (+ count 1)) sh:dot)
                  [(sh:circle _ _) 'circle]
                  [(sh:square _ _) 'square]
                  [(sh:dot) 'dot]))
  (check-equal! "scrutinee count" 1 count))

;;; Bodies

(check-equal! "internal define" 6
              (match (pair 2 3)
                [(pair a b)
                 (define (times x y) (* x y))
                 (display "")
                 (times a b)]))

(check-equal! "multiple values" '(1 2)
              (call-with-values
               (lambda () (match (pair 1 2) [(pair a b) (values a b)]))
               list))

;;; Hygiene

(check-equal! "local names don't change match" '(1 2 3)
              (let ([v 'v] [t 't] [next 'next] [car 'car] [cdr 'cdr]
                    [null? 'null?] [pair? 'pair?] [term-arg 'term-arg]
                    [error 'error])
                (match (list (point 1 2) 3)
                  [() 'empty]
                  [(cons (sh:point x y) (cons z ())) (list x y z)])))

(check-equal! "a variable named v" 5
              (match (sh:make-circle (point 0 0) 5)
                [(sh:circle _ v) v]))

(check-equal! "a variable named next" 5
              (match (sh:make-circle (point 0 0) 5)
                [(sh:square _ _) 0]
                [(sh:circle _ next) next]))

(check-equal! "pattern variables named car, term-arg, if" '(1 2 3)
              (match (list (point 1 2) 3)
                [(cons (sh:point car term-arg) (cons if ())) (list car term-arg if)]))

;;; Other import forms

(check-equal! "another prefix" 2
              (eval '(match (s:make-circle (s:make-point 0 0) 2)
                       [(s:circle _ r) r])
                    (environment '(chezscheme) '(vhc match)
                                 '(prefix (ychr ground-types shapes) s:))))

(check-equal! "only, no prefix" 2
              (eval '(match (make-circle (make-point 0 0) 2)
                       [(circle _ r) r])
                    (environment '(chezscheme) '(vhc match)
                                 '(only (ychr ground-types shapes)
                                        make-circle make-point circle?))))

(check-equal! "prefixed cons, _ and else" 'one
              (eval '(match (c:list 1)
                       [(c:cons c:_ (c:cons c:_ c:_)) (c:quote many)]
                       [(c:cons c:_ c:_) (c:quote one)]
                       [c:else (c:quote none)])
                    (environment '(vhc match) '(prefix (chezscheme) c:))))

;;; Syntax errors

(check-syntax-error! "bare variable clause" "constructor pattern"
                     '(match 1 [x x]))
(check-syntax-error! "_ clause" "constructor pattern"
                     '(match 1 [_ 1]))
(check-syntax-error! "else not last" "last clause"
                     '(match '() [else 1] [() 2]))
(check-syntax-error! "duplicate variable" "twice"
                     '(match '(1 1) [(cons x x) x]))
(check-syntax-error! "duplicate variable, nested" "twice"
                     '(match (sh:make-circle (sh:make-point 1 2) 3)
                        [(sh:circle (sh:point x y) x) x]))
(check-syntax-error! "cons with one pattern" "two patterns"
                     '(match '(1) [(cons a) a]))
(check-syntax-error! "pair with three patterns" "two patterns"
                     '(match (pair 1 2) [(pair a b c) a]))
(check-syntax-error! "literal" "not a pattern"
                     '(match (sh:make-circle (sh:make-point 1 2) 3)
                        [(sh:circle 1 r) r]))
(check-syntax-error! "string literal" "not a pattern"
                     '(match '("a") [(cons "a" _) 1]))
(check-syntax-error! "non-identifier head" "not a pattern"
                     '(match '(1) [((cons a b)) a]))
(check-syntax-error! "list pattern" "nest cons"
                     '(match '(1 2) [(list a b) a]))
(check-syntax-error! "vector pattern" "nest cons"
                     '(match (vector 1) [(vector a) a]))
(check-syntax-error! "else as a pattern" "else"
                     '(match '(1) [(cons else _) 1]))
(check-syntax-error! "clause with no body" "no body"
                     '(match '() [()]))
(check-syntax-error! "no clauses" "no clauses"
                     '(match 1))
