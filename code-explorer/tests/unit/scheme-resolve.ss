;;; Tests for (code-explorer scheme-resolve): a file's top-level
;;; definitions and what every name site in it is (spec §5.3). Data only:
;;; a site compares as (name line role) and a definition as (anchor kind),
;;; never as HTML and never as a token record. Every fixture is a string in
;;; this file (T01's precedent: a fixture under tests/fixtures/ would move
;;; the goldens), plus three real files of the repo.
(import (chezscheme) (code-explorer scheme-resolve) (code-explorer scheme-read)
        (code-explorer text) (code-explorer tests harness)
        (vhc std) (vhc match) (prefix (ychr ground-types cx_scheme) cs:))

;;; Views

;; A role as the checks compare it: the keyword word, the name at a
;; definition, the line of a binder and of the binder a use goes to, and the
;; anchor of a top-level definition.
(define (role-view role)
  (match role
    [(cs:keyword) 'keyword]
    [(cs:definition_name def) (list 'define (cs:token-text (cs:definition-token def)))]
    [(cs:binder b) (list 'binder (cs:token-line (cs:binding-token b)))]
    [(cs:top def) (list 'top (cs:definition-anchor def))]
    [(cs:local b) (list 'local (cs:token-line (cs:binding-token b)))]
    [(cs:unresolved) 'unresolved]))

;; A site as the checks compare it: the name, its line, and its role.
(define (site-view occ)
  (let ([tok (cs:occurrence-token occ)])
    (list (cs:token-text tok) (cs:token-line tok)
          (role-view (cs:occurrence-role occ)))))

;; The sites of a text, or 'no-file for a text the reader gives up on.
(define (sites-of text)
  (let ([r (resolve-file (read-scheme text))])
    (if r (map site-view (cs:resolved-occurrences r)) 'no-file)))

;; The anchors of a text's definitions, in file order.
(define (anchors-of text)
  (let ([r (resolve-file (read-scheme text))])
    (if r (map (lambda (def) (cs:definition-anchor def))
               (cs:resolved-definitions r))
        'no-file)))

;; A definition as the checks compare it: its anchor and its kind.
(define (definition-view def)
  (list (cs:definition-anchor def) (kind-view (cs:definition-kind def))))

;; A definition's kind as a word. T03 knows one: a value or a procedure.
(define (kind-view kind)
  (match kind
    [(cs:def_value) 'value]))

;; A site without its line, for the checks about one rule.
(define (name-roles sites)
  (map (lambda (s) (list (car s) (car (cdr (cdr s))))) sites))

;; The sites of the one name in a text.
(define (named-sites text name)
  (filter (lambda (s) (string=? (car s) name)) (sites-of text)))

;; The resolution of a file of the repo.
(define (resolve-text text)
  (resolve-file (read-scheme text)))

;; The role of the first site of name on line in a file of the repo, or
;; 'none when the file has no such site.
(define (role-at path name line)
  (let ([r (resolve-text (read-file->string path))])
    (if r
        (let loop ([rest (cs:resolved-occurrences r)])
          (cond
            [(null? rest) 'none]
            [else
             (let ([tok (cs:occurrence-token (car rest))])
               (if (and (string=? (cs:token-text tok) name)
                        (= (cs:token-line tok) line))
                   (role-view (cs:occurrence-role (car rest)))
                   (loop (cdr rest))))]))
        'no-file)))

;;; The three define shapes

(check-equal! "scheme-resolve: the three define shapes"
              (list (list "define" 1 'keyword)
                    (list "x" 1 (list 'define "x"))
                    (list "define" 2 'keyword)
                    (list "f" 2 (list 'define "f"))
                    (list "a" 2 (list 'binder 2))
                    (list "a" 2 (list 'local 2))
                    (list "define" 3 'keyword)
                    (list "g" 3 (list 'define "g"))
                    (list "lambda" 3 'keyword)
                    (list "b" 3 (list 'binder 3))
                    (list "b" 3 (list 'local 3)))
              (sites-of (string-append "(define x 1)\n"
                                       "(define (f a) a)\n"
                                       "(define g (lambda (b) b))\n")))

;; A definition is its anchor and the kind of name it is (T03 knows one
;; kind; T04 and T06 add the others).
(check-equal! "scheme-resolve: a definition's anchor and kind"
              (list (list "def:f" 'value))
              (map definition-view
                   (cs:resolved-definitions (resolve-text "(define f 1)"))))

;; A library is often the whole file, but a program may open with one and go
;; on: the forms after it are top-level forms like any other.
(check-equal! "scheme-resolve: the forms after a library are read too"
              (list "def:f" "def:g")
              (anchors-of (string-append
                           "(library (a)
"
                           "  (export)
"
                           "  (import (chezscheme))
"
                           "  (define f 1))
"
                           "(define g 2)\n")))

;;; lambda

(check-equal! "scheme-resolve: lambda's fixed, dotted, single and empty formals"
              (list (list "lambda" 1 'keyword)
                    (list "x" 1 (list 'binder 1))
                    (list "x" 1 (list 'local 1))
                    (list "lambda" 2 'keyword)
                    (list "x" 2 (list 'binder 2))
                    (list "rest" 2 (list 'binder 2))
                    (list "rest" 2 (list 'local 2))
                    (list "lambda" 3 'keyword)
                    (list "xs" 3 (list 'binder 3))
                    (list "xs" 3 (list 'local 3))
                    (list "lambda" 4 'keyword))
              (sites-of (string-append "(lambda (x) x)\n"
                                       "(lambda (x . rest) rest)\n"
                                       "(lambda xs xs)\n"
                                       "(lambda () 1)\n")))

;; Two clauses that reuse w: each use goes to its own clause's binder.
(check-equal! "scheme-resolve: case-lambda's clauses bind their own formals"
              (list (list "define" 1 'keyword)
                    (list "area" 1 (list 'define "area"))
                    (list "case-lambda" 2 'keyword)
                    (list "w" 3 (list 'binder 3))
                    (list "*" 3 'unresolved)
                    (list "w" 3 (list 'local 3))
                    (list "w" 3 (list 'local 3))
                    (list "w" 4 (list 'binder 4))
                    (list "h" 4 (list 'binder 4))
                    (list "*" 4 'unresolved)
                    (list "w" 4 (list 'local 4))
                    (list "h" 4 (list 'local 4)))
              (sites-of (string-append "(define area\n"
                                       "  (case-lambda\n"
                                       "    [(w) (* w w)]\n"
                                       "    [(w h) (* w h)]))\n")))

;;; let, let*, letrec, named let

;; A use before the binder: a let's inits are outside its names, so the
;; init's b is the top-level definition and the body's b is the local.
(check-equal! "scheme-resolve: a let's init is resolved before its binders"
              (list (list "define" 1 'keyword)
                    (list "b" 1 (list 'define "b"))
                    (list "let" 2 'keyword)
                    (list "b" 2 (list 'binder 2))
                    (list "a" 2 (list 'binder 2))
                    (list "b" 2 (list 'top "def:b"))
                    (list "list" 2 'unresolved)
                    (list "a" 2 (list 'local 2))
                    (list "b" 2 (list 'local 2)))
              (sites-of (string-append "(define b 2)\n"
                                       "(let ([b 1] [a b]) (list a b))\n")))

;; The same text with let*: no site of b is the top-level definition, so
;; the init went to the pair before it.
(check-equal! "scheme-resolve: a let*'s init sees the pairs before it"
              (list (list "b" 1 (list 'define "b"))
                    (list "b" 2 (list 'binder 2))
                    (list "b" 2 (list 'local 2))
                    (list "b" 2 (list 'local 2)))
              (named-sites (string-append "(define b 2)\n"
                                          "(let* ([b 1] [a b]) (list a b))\n")
                           "b"))

;; letrec: each name resolves the other, in both directions.
(check-equal! "scheme-resolve: a letrec resolves a mutual pair both ways"
              (list (list "letrec" 1 'keyword)
                    (list "ev?" 1 (list 'binder 1))
                    (list "lambda" 1 'keyword)
                    (list "k" 1 (list 'binder 1))
                    (list "od?" 1 (list 'local 2))
                    (list "k" 1 (list 'local 1))
                    (list "od?" 2 (list 'binder 2))
                    (list "lambda" 2 'keyword)
                    (list "k" 2 (list 'binder 2))
                    (list "ev?" 2 (list 'local 1))
                    (list "k" 2 (list 'local 2))
                    (list "ev?" 3 (list 'local 1)))
              (sites-of (string-append "(letrec ([ev? (lambda (k) (od? k))]\n"
                                       "         [od? (lambda (k) (ev? k))])\n"
                                       "  (ev? 1))\n")))

;; A named let: the name binds the body, and not the inits.
(check-equal! "scheme-resolve: a named let binds its body"
              (list (list "let" 1 'keyword)
                    (list "loop" 1 (list 'binder 1))
                    (list "i" 1 (list 'binder 1))
                    (list "acc" 1 (list 'binder 1))
                    (list "if" 2 'keyword)
                    (list "=" 2 'unresolved)
                    (list "i" 2 (list 'local 1))
                    (list "acc" 2 (list 'local 1))
                    (list "loop" 2 (list 'local 1))
                    (list "i" 2 (list 'local 1))
                    (list "acc" 2 (list 'local 1)))
              (sites-of (string-append "(let loop ([i 0] [acc '()])\n"
                                       "  (if (= i 0) acc (loop i acc)))\n")))

(check-equal! "scheme-resolve: a named let's init does not see its name"
              (list (list "loop" 1 (list 'binder 1)) (list "loop" 1 'unresolved))
              (named-sites "(let loop ([i (loop 1)]) i)" "loop"))

;;; let-values and let*-values

(check-equal! "scheme-resolve: let-values and a one-name let*-values formal list"
              (list (list "let-values" 1 'keyword)
                    (list "q" 1 (list 'binder 1))
                    (list "r" 1 (list 'binder 1))
                    (list "div-and-mod" 1 'unresolved)
                    (list "n" 1 'unresolved)
                    (list "let*-values" 2 'keyword)
                    (list "a" 2 (list 'binder 2))
                    (list "b" 2 (list 'binder 2))
                    (list "values" 2 'unresolved)
                    (list "q" 2 (list 'local 1))
                    (list "r" 2 (list 'local 1))
                    (list "c" 2 (list 'binder 2))
                    (list "values" 2 'unresolved)
                    (list "+" 2 'unresolved)
                    (list "a" 2 (list 'local 2))
                    (list "b" 2 (list 'local 2))
                    (list "c" 3 (list 'local 2)))
              (sites-of (string-append
                         "(let-values ([(q r) (div-and-mod n 3)])\n"
                         "  (let*-values ([(a b) (values q r)]"
                         " [(c) (values (+ a b))])\n"
                         "    c))\n")))

;;; guard, parameterize

;; The guard's var binds the clauses only: the body's e is unresolved.
(check-equal! "scheme-resolve: a guard's var binds its clauses, not its body"
              (list (list "define" 1 'keyword)
                    (list "guarded" 1 (list 'define "guarded"))
                    (list "n" 1 (list 'binder 1))
                    (list "guard" 2 'keyword)
                    (list "e" 2 (list 'binder 2))
                    (list "error?" 2 'unresolved)
                    (list "e" 2 (list 'local 2))
                    (list "condition-message" 2 'unresolved)
                    (list "e" 2 (list 'local 2))
                    (list "else" 2 'keyword)
                    (list "if" 3 'keyword)
                    (list ">" 3 'unresolved)
                    (list "n" 3 (list 'local 1))
                    (list "e" 3 'unresolved)
                    (list "n" 3 (list 'local 1)))
              (sites-of (string-append
                         "(define (guarded n)\n"
                         "  (guard (e [(error? e) (condition-message e)]"
                         " [else \"other\"])\n"
                         "    (if (> n 0) e n)))\n")))

(check-equal! "scheme-resolve: a parameter's position is an expression"
              (list (list "define" 1 'keyword)
                    (list "p" 1 (list 'define "p"))
                    (list "make-parameter" 1 'unresolved)
                    (list "parameterize" 2 'keyword)
                    (list "p" 2 (list 'top "def:p"))
                    (list "p" 2 (list 'top "def:p")))
              (sites-of (string-append "(define p (make-parameter 0))\n"
                                       "(parameterize ([p 1]) (p))\n")))

;;; begin

;; The dialect has no definitions inside a begin (docs/checker.md), so a
;; top-level begin mints none and its name is a use.
(check-equal! "scheme-resolve: a begin mints no definition"
              (list (list "begin" 1 'keyword)
                    (list "define" 1 'keyword)
                    (list "a" 1 'unresolved)
                    (list "a" 1 'unresolved))
              (sites-of "(begin (define a 1) a)"))

(check-equal! "scheme-resolve: a begin sequences expressions"
              (list (list "begin" 1 'keyword)
                    (list "f" 1 'unresolved)
                    (list "g" 1 'unresolved))
              (sites-of "(begin (f) (g))"))

(check-equal! "scheme-resolve: a begin mints no definition, and no anchor"
              '() (anchors-of "(begin (define a 1) a)"))

;; meta-cond is a compile-time choice: its clauses hold no definition
;; (vhc/runtime/prims.sls) and no expression of the file.
(check-equal! "scheme-resolve: a meta-cond mints no definition"
              (list "def:b")
              (anchors-of (string-append
                           "(meta-cond [(prims-variant) (define a 1)])\n"
                           "(define b 2)\n")))

(check-equal! "scheme-resolve: a meta-cond's parts have no site"
              (list (list "meta-cond" 1 'keyword)
                    (list "define" 2 'keyword)
                    (list "b" 2 (list 'define "b")))
              (sites-of (string-append
                         "(meta-cond [(prims-variant) (define a 1)])\n"
                         "(define b 2)\n")))

;;; Internal defines (G7)

;; limit is a binder, not a definition, and its use is local to it.
(check-equal! "scheme-resolve: an internal define binds to the end of its body"
              (list (list "define" 1 'keyword)
                    (list "report" 1 (list 'define "report"))
                    (list "n" 1 (list 'binder 1))
                    (list "define" 2 'keyword)
                    (list "limit" 2 (list 'binder 2))
                    (list "when" 3 'keyword)
                    (list ">" 3 'unresolved)
                    (list "n" 3 (list 'local 1))
                    (list "limit" 3 (list 'local 2))
                    (list "limit" 3 (list 'local 2)))
              (sites-of (string-append "(define (report n)\n"
                                       "  (define limit 10)\n"
                                       "  (when (> n limit) limit))\n")))

;; Every internal define is in scope for every value: b's value is before
;; b's define, and a's use is after it.
(check-equal! "scheme-resolve: a body's defines see each other"
              (list (list "define" 1 'keyword)
                    (list "f" 1 (list 'define "f"))
                    (list "define" 2 'keyword)
                    (list "a" 2 (list 'binder 2))
                    (list "h" 2 'unresolved)
                    (list "b" 2 (list 'local 3))
                    (list "define" 3 'keyword)
                    (list "b" 3 (list 'binder 3))
                    (list "a" 4 (list 'local 2)))
              (sites-of (string-append "(define (f)\n"
                                       "  (define a (h b))\n"
                                       "  (define b 1)\n"
                                       "  a)")))

;; G7: a define binds the rest of its body, wherever it stands, so a define
;; after an expression is a binder like any other.
(check-equal! "scheme-resolve: a define after an expression binds the rest"
              (list (list "define" 1 'keyword)
                    (list "f" 1 (list 'define "f"))
                    (list "g" 2 'unresolved)
                    (list "define" 3 'keyword)
                    (list "h" 3 (list 'binder 3))
                    (list "h" 4 (list 'local 3)))
              (sites-of (string-append "(define (f)\n"
                                       "  (g)\n"
                                       "  (define h 1)\n"
                                       "  h)\n")))

;;; Shadowing

(check-equal! "scheme-resolve: a formal beats a top-level name"
              (list (list "define" 1 'keyword)
                    (list "x" 1 (list 'define "x"))
                    (list "define" 2 'keyword)
                    (list "f" 2 (list 'define "f"))
                    (list "x" 2 (list 'binder 2))
                    (list "x" 2 (list 'local 2)))
              (sites-of (string-append "(define x 1)\n(define (f x) x)\n")))

(check-equal! "scheme-resolve: a let beats a formal"
              (list (list "a" 1 (list 'binder 1))
                    (list "a" 2 (list 'binder 2))
                    (list "a" 2 (list 'local 2))
                    (list "a" 3 (list 'local 1)))
              (named-sites (string-append "(define (f a)\n"
                                          "  (let ([a 2]) a)\n"
                                          "  a)\n")
                           "a"))

;;; Two definitions of one name, and a forward reference

(check-equal! "scheme-resolve: two definitions of one name get :2"
              (list "def:f" "def:f:2")
              (anchors-of (string-append "(define (f) 1)\n(define (f) 2)\n")))

(check-equal! "scheme-resolve: a use of two definitions goes to the first"
              (list (list "f" 1 (list 'define "f"))
                    (list "f" 2 (list 'define "f"))
                    (list "f" 3 (list 'top "def:f")))
              (named-sites (string-append "(define (f) 1)\n(define (f) 2)\n(f)\n")
                           "f"))

(check-equal! "scheme-resolve: a forward reference at the top level"
              (list (list "g" 1 (list 'top "def:g"))
                    (list "g" 2 (list 'define "g")))
              (named-sites (string-append "(define (f) (g))\n(define (g) 1)\n")
                           "g"))

;;; Rules

(check-equal! "scheme-resolve: an unknown head is a call"
              (list (list "frobnicate" 1 'unresolved) (list "x" 1 'unresolved))
              (sites-of "(frobnicate x)"))

(check-equal! "scheme-resolve: a head that is no atom is a call too"
              (list (list "f" 1 'unresolved)
                    (list "x" 1 'unresolved)
                    (list "y" 1 'unresolved))
              (sites-of "((f x) y)"))

;; A match clause's pattern is T06's: its variables are binders there, so T03
;; records no site in it rather than guessing one. The scrutinee and the body
;; are expressions.
(check-equal! "scheme-resolve: a match pattern has no site"
              (list (list "match" 1 'keyword)
                    (list "e" 1 'unresolved)
                    (list "f" 1 'unresolved)
                    (list "u" 1 'unresolved))
              (sites-of "(match e [(core:e u m o) (f u)])"))

;; A pattern variable is no name site, so a top-level name of the same name
;; is not linked from the pattern.
(check-equal! "scheme-resolve: a pattern variable is no site"
              (list (list "define" 1 'keyword)
                    (list "reps" 1 (list 'define "reps"))
                    (list "define" 2 'keyword)
                    (list "has-sum?" 2 (list 'define "has-sum?"))
                    (list "rep" 2 (list 'binder 2))
                    (list "match" 3 'keyword)
                    (list "rep" 3 (list 'local 2))
                    (list "exists" 3 'unresolved)
                    (list "has-sum?" 3 (list 'top "def:has-sum?"))
                    (list "reps" 3 (list 'top "def:reps")))
              (sites-of (string-append
                         "(define reps 1)\n"
                         "(define (has-sum? rep)\n"
                         "  (match rep [(core:tuple reps) (exists has-sum? reps)]\n"
                         "    [else #f]))\n")))

;; A clause body that uses a pattern variable still links to the top-level
;; name until T06 mints the binder: one wrong link, reported for T06.
(check-equal! "scheme-resolve: a match body is an expression"
              (list (list "define" 1 'keyword)
                    (list "f" 1 (list 'define "f"))
                    (list "x" 1 (list 'binder 1))
                    (list "match" 2 'keyword)
                    (list "x" 2 (list 'local 1))
                    (list "g" 2 'unresolved))
              (sites-of (string-append "(define (f x)\n"
                                       "  (match x [(a) (g)]))\n")))

;; #' is an other literal, so the group after it is a live sibling.
(check-equal! "scheme-resolve: #'(a b) leaves a and b live"
              (list (list "a" 1 'unresolved) (list "b" 1 'unresolved))
              (sites-of "#'(a b)"))

(check-equal! "scheme-resolve: a quoted form is data"
              (list (list "define" 1 'keyword) (list "x" 1 (list 'define "x"))
                    (list "define" 2 'keyword) (list "y" 2 (list 'define "y")))
              (sites-of (string-append "(define x 'sym)\n(define y '(a b))\n")))

;; (quote e) is data too, and so is a quasiquote's datum: the unquoted parts
;; are §5.3's rule for T06.
(check-equal! "scheme-resolve: (quote e) and a quasiquote are data"
              (list (list "define" 1 'keyword) (list "x" 1 (list 'define "x"))
                    (list "quote" 1 'keyword)
                    (list "define" 2 'keyword) (list "y" 2 (list 'define "y")))
              (sites-of (string-append "(define x (quote a b))\n"
                                       "(define y `(c ,d))\n")))

(check-equal! "scheme-resolve: #; drops the form after it"
              (list "def:c") (anchors-of "#; (define b 2) (define c 3)"))

(check-equal! "scheme-resolve: #; drops the names inside the form it drops"
              (list (list "define" 1 'keyword) (list "x" 1 (list 'define "x")))
              (sites-of "(define x #;(f) 1)"))

;;; The keywords

(check-equal! "scheme-resolve: the keyword heads"
              (list (list "define" 'keyword) (list "x" (list 'define "x"))
                    (list "if" 'keyword) (list "x" (list 'top "def:x"))
                    (list "when" 'keyword) (list "x" (list 'top "def:x"))
                    (list "unless" 'keyword) (list "x" (list 'top "def:x"))
                    (list "and" 'keyword) (list "x" (list 'top "def:x"))
                    (list "or" 'keyword) (list "x" (list 'top "def:x"))
                    (list "assert" 'keyword) (list "x" (list 'top "def:x"))
                    (list "set!" 'keyword) (list "x" (list 'top "def:x"))
                    (list "x" (list 'top "def:x"))
                    (list "begin" 'keyword) (list "x" (list 'top "def:x"))
                    (list "cond" 'keyword) (list "x" (list 'top "def:x"))
                    (list "case" 'keyword) (list "x" (list 'top "def:x"))
                    (list "let" 'keyword) (list "x" (list 'top "def:x"))
                    (list "lambda" 'keyword) (list "x" (list 'top "def:x"))
                    (list "quote" 'keyword))
              (name-roles
               (sites-of (string-append
                          "(define x 1)\n(if x)\n(when x)\n(unless x)\n(and x)\n"
                          "(or x)\n(assert x)\n(set! x x)\n(begin x)\n"
                          "(cond [x])\n(case x [(a)])\n(let () x)\n"
                          "(lambda () x)\n(quote x)\n"))))

;; The rule the other way: a definition of a keyword's name makes the head a
;; call, and a formal does too.
(check-equal! "scheme-resolve: a definition of a keyword's name makes a call"
              (list (list "when" 1 (list 'define "when"))
                    (list "when" 2 (list 'top "def:when")))
              (named-sites (string-append "(define (when x) x)\n(when 1)\n")
                           "when"))

(check-equal! "scheme-resolve: a formal of a keyword's name is a local"
              (list (list "car" 1 (list 'binder 1)) (list "car" 1 (list 'local 1)))
              (named-sites "(define (f car) (car 1))" "car"))

;; §5.3's shadowing rule holds for the clause words too: a definition of else
;; makes it a name, not a keyword.
(check-equal! "scheme-resolve: a definition of else beats the clause word"
              (list (list "else" 1 (list 'define "else"))
                    (list "else" 2 (list 'top "def:else")))
              (named-sites (string-append "(define else 1)\n(cond [else 2])\n")
                           "else"))

;;; Anchors

(check-equal! "scheme-resolve: a name's colon is encoded"
              (list "def:ir%3Amake-top")
              (anchors-of "(define (ir:make-top x) x)"))

(check-equal! "scheme-resolve: a verbatim name keeps its bars, encoded"
              (list "def:%7Ca%20b%7C")
              (anchors-of "(define |a b| 1)"))

(check-equal! "scheme-resolve: a non-ASCII name is its UTF-8 bytes"
              (list "def:%C3%A9")
              (anchors-of "(define é 1)"))

(check-equal! "scheme-resolve: a safe name is kept as it is"
              (list "def:set-up!?" "def:list->vector!")
              (anchors-of (string-append "(define (set-up!? x) x)\n"
                                         "(define list->vector! 1)\n")))

(check-equal! "scheme-resolve: three definitions of one name get :2 and :3"
              (list "def:f" "def:f:2" "def:f:3")
              (anchors-of (string-append "(define (f) 1)\n(define (f) 2)\n"
                                         "(define (f) 3)\n")))

;;; A broken file

(check! "scheme-resolve: a file the reader gives up on has no resolution"
        (eq? (resolve-file (read-scheme "(a")) #f))

;;; The invariants, over every tracked Scheme file

;; Are the sites strictly increasing in (line, col), with no two at one
;; position (spec §5.3)?
(define (ordered? sites)
  (let loop ([rest sites])
    (cond
      [(or (null? rest) (null? (cdr rest))) #t]
      [else
       (let ([ta (cs:occurrence-token (car rest))]
             [tb (cs:occurrence-token (car (cdr rest)))])
         (and (or (< (cs:token-line ta) (cs:token-line tb))
                  (and (= (cs:token-line ta) (cs:token-line tb))
                       (< (cs:token-col ta) (cs:token-col tb))))
              (loop (cdr rest))))])))

;; Is every definition's name token one definition_name site, and no more?
(define (definitions-named? definitions sites)
  (let ([named (filter (lambda (occ) (match (cs:occurrence-role occ)
                                      [(cs:definition_name _) #t]
                                      [else #f]))
                       sites)])
    (and (= (length named) (length definitions))
         (for-all (lambda (def)
                    (let ([tok (cs:definition-token def)])
                      (some? (memp (lambda (occ)
                                     (let ([t (cs:occurrence-token occ)])
                                       (and (= (cs:token-line t) (cs:token-line tok))
                                            (= (cs:token-col t) (cs:token-col tok)))))
                                   named))))
                  definitions))))

;; Does a file of the repo hold both invariants?
(define (invariants-hold? path)
  (let ([r (resolve-text (read-file->string path))])
    (if r
        (and (ordered? (cs:resolved-occurrences r))
             (definitions-named? (cs:resolved-definitions r)
                                 (cs:resolved-occurrences r)))
        #f)))

;; Does path name a Scheme file the explorer resolves (spec §3)?
(define (scheme-path? path)
  (let ([len (string-length path)])
    (define (ends-with? suffix)
      (let ([n (string-length suffix)])
        (and (>= len n) (string=? (substring path (- len n) len) suffix))))
    (or (ends-with? ".sls") (ends-with? ".ss") (ends-with? ".scm"))))

;; The tracked paths, git's answer: the corpus check sees the repo, not a list
;; a test kept (spec §12).
(define (tracked-paths)
  (let ([status (system (string-append
                         "git -c core.quotePath=false ls-files > "
                         "build/explorer-resolve-files.txt"))])
    (if (= 0 status)
        (filter (lambda (path) (> (string-length path) 0))
                (split-lines
                 (read-file->string "build/explorer-resolve-files.txt")))
        '())))

;; Does every tracked Scheme file hold the invariants? A file the reader gives
;; up on has no resolution, and is counted apart. The library refuses two
;; sites at one position, so a name emitted twice fails this run instead of
;; hiding behind a dedup.
(define (corpus-holds?)
  (let ([paths (filter scheme-path? (tracked-paths))])
    (let loop ([rest paths] [resolved 0] [sites 0] [broken 0] [ok? #t])
      (cond
        [(null? rest)
         (printf (string-append
                  "scheme-resolve: ~a tracked Scheme files, ~a resolved,"
                  " ~a broken, ~a sites\n")
                 (length paths) resolved broken sites)
         (and ok? (> resolved 400) (> sites 100000))]
        [else
         (let ([r (resolve-text (read-file->string (car rest)))])
           (cond
             [(not r) (loop (cdr rest) resolved sites (+ broken 1) ok?)]
             [else
              (loop (cdr rest)
                    (+ resolved 1)
                    (+ sites (length (cs:resolved-occurrences r)))
                    broken
                    (and ok? (invariants-hold? (car rest))))]))]))))

;; A file that resolved to nothing would hold both invariants for free, so
;; the counts are pinned too.
(check-equal! "scheme-resolve: lower.sls has 190 definitions and its sites"
              (list 190 #t)
              (let ([r (resolve-text (read-file->string "vhc/backend/lower.sls"))])
                (list (length (cs:resolved-definitions r))
                      (> (length (cs:resolved-occurrences r)) 1000))))

(check! "scheme-resolve: every tracked Scheme file holds the invariants"
        (corpus-holds?))

(check! "scheme-resolve: forms.sls and base.ss hold the invariants"
        (and (invariants-hold? "tests/checker/pass/forms.sls")
             (invariants-hold? "spikes/feasibility/ss/base.ss")))

;; A real verbatim name: the bars and the colon are encoded, and G2 keeps $.
(check-equal! "scheme-resolve: base.ss's verbatim name keeps $ and encodes | and :"
              (list "def:%7Cbase%3AGHC.Internal.List.$wlenAcc%7C")
              (let ([r (resolve-text
                        (read-file->string "spikes/feasibility/ss/base.ss"))])
               (list (cs:definition-anchor (car (cs:resolved-definitions r))))))

;;; The same three files, at the lines the plan named

(check-equal! "scheme-resolve: lower.sls's at use goes to the let's binder"
              (list 'local 520) (role-at "vhc/backend/lower.sls" "at" 522))
(check-equal! "scheme-resolve: lower.sls's c use goes to the guard's binder"
              (list 'local 521) (role-at "vhc/backend/lower.sls" "c" 522))
(check-equal! "scheme-resolve: lower.sls's imports use goes to the formal"
              (list 'local 518) (role-at "vhc/backend/lower.sls" "imports" 519))
(check-equal! "scheme-resolve: forms.sls's current-depth at 122 is top-level"
              (list 'top "def:current-depth")
              (role-at "tests/checker/pass/forms.sls" "current-depth" 122))
(check-equal! "scheme-resolve: forms.sls's limit at 90 is a binder"
              (list 'binder 90) (role-at "tests/checker/pass/forms.sls" "limit" 90))
(check-equal! "scheme-resolve: forms.sls's limit use is local to it"
              (list 'local 90) (role-at "tests/checker/pass/forms.sls" "limit" 91))
(check-equal! "scheme-resolve: forms.sls's (hit!) call is a top-level use"
              (list 'top "def:hit!")
              (role-at "tests/checker/pass/forms.sls" "hit!" 104))
