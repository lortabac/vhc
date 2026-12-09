;;; Tests for (code-explorer scheme-resolve): a file's top-level
;;; definitions, what every name site in it is (spec §5.3, §5.5), what its
;;; header says about its library, its exports and its imports (§5.2, §5.4),
;;; and the uses of definitions it hands the references pages (§8).
;;; Data only: a site compares as (name line role) and a definition as
;;; (anchor kind), never as HTML and never as a token record.
;;;
;;; A fixture is a string in this file (T01's precedent: a file under
;;; tests/fixtures/ would move the goldens). The rest are real files of the
;;; repo, resolved against the index over every tracked path (§10), and the
;;; corpus invariants are counted over all of them.
(import (chezscheme) (code-explorer scheme-resolve) (code-explorer scheme-read)
        (code-explorer scheme-import) (code-explorer scheme-index)
        (code-explorer chr-index) (code-explorer note-lookup)
        (code-explorer text) (code-explorer tests harness)
        (vhc std) (vhc match) (prefix (ychr ground-types cx_scheme) cs:)
        (prefix (ychr ground-types cx_chr) cr:)
        (prefix (ychr ground-types cx_page) cx:))

;; No interface: the fixture files' imports name libraries the test has
;; nothing of, so every name an import brings in is outside (§4.7). T04b's
;; tests are the ones with a real index.
(define no-env (import-env-of '()))

;;; Views

;; A role as the checks compare it: the keyword word, the name at a
;; definition, the line of a binder and of the binder a use goes to, the
;; anchor of a top-level definition, the library and file of an imported one
;; and of a library name, and the library an outside name comes from.
(define (role-view role)
  (match role
    [(cs:keyword) 'keyword]
    [(cs:definition_name def) (list 'define (cs:definition-name def))]
    [(cs:binder b) (list 'binder (cs:token-line (cs:binding-token b)))]
    [(cs:top def) (list 'top (cs:definition-anchor def))]
    [(cs:local b) (list 'local (cs:token-line (cs:binding-token b)))]
    [(cs:imported library path anchor)
     (list 'imported (cs:library_name-parts library) path anchor)]
    [(cs:generated library path anchor label guess)
     (list 'generated (cs:library_name-parts library) path anchor label
           (guess-view guess))]
    [(cs:external library) (list 'external (cs:library_name-parts library))]
    [(cs:library_ref library path) (list 'library (cs:library_name-parts library) path)]
    [(cs:citation path anchor library module guess run)
     (list 'note-link path anchor (library-view library) module
           (note-guess-view guess) (run-view run))]
    [(cs:citation_miss title run) (list 'note-miss title (run-view run))]
    [(cs:unresolved) 'unresolved]))

;; A citation's guess as the checks compare it: the one reason §7 has — the
;; lookup had to leave the citing file — or #f for a link it is sure of.
(define (note-guess-view guess)
  (if guess
      (match guess
        [(cs:note_guess_elsewhere) 'elsewhere])
      #f))

;; A run of a comment's text as the checks compare it: the line it is on and
;; the characters of that line, 0-based (§7).
(define (run-view run)
  (list (cs:note_run-line run) (cs:note_run-from run) (cs:note_run-to run)))

;; A guess reason as the checks compare it, #f for none (§6.3).
(define (guess-view reason)
  (if reason
      (match reason
        [(cr:guess_third_step count) (list 'third-step count)]
        [(cr:guess_ambiguous) 'ambiguous])
      #f))

;; A library name as the checks compare it, #f for none (§6.3).
(define (library-view library)
  (if library (cs:library_name-parts library) #f))

;; A site as the checks compare it: the name, its line, and its role.
(define (site-view occ)
  (let ([tok (cs:occurrence-token occ)])
    (list (cs:token-text tok) (cs:token-line tok)
          (role-view (cs:occurrence-role occ)))))

;; The sites of a text, or 'no-file for a text the reader gives up on.
(define (sites-of text)
  (sites-in no-env "x/fixture.ss" text))

;; The anchors of a text's definitions, in file order.
(define (anchors-of text)
  (anchors-in no-env "x/fixture.ss" text))

;; The sites of a text of a file at path, resolved against env.
(define (sites-in env path text)
  (let ([r (resolve-file env path (read-scheme text))])
    (if r (map site-view (cs:resolved-occurrences r)) 'no-file)))

;; The anchors of a text's definitions, in file order.
(define (anchors-in env path text)
  (let ([r (resolve-file env path (read-scheme text))])
    (if r (map (lambda (def) (cs:definition-anchor def))
               (cs:resolved-definitions r))
        'no-file)))

;; The definitions of a text of a file at path, as anchor and kind.
(define (definitions-in env path text)
  (let ([r (resolve-file env path (read-scheme text))])
    (if r (map definition-view (cs:resolved-definitions r)) 'no-file)))

;; A definition as the checks compare it: its anchor and its kind.
(define (definition-view def)
  (list (cs:definition-anchor def) (kind-view (cs:definition-kind def))))

;; A definition's kind as a word: a value or a procedure, a name a library
;; exports and does not define, the three a record, a condition and a syntax
;; mint their names as (spec §5.3), and a Note's title (§7).
(define (kind-view kind)
  (match kind
    [(cs:def_value) 'value]
    [(cs:def_export) 'export]
    [(cs:def_record) 'record]
    [(cs:def_condition) 'condition]
    [(cs:def_syntax) 'syntax]
    [(cs:def_note _) 'note]))

;; The definition sites of a text, in file order: the name the token spells,
;; its line, and the anchor of the definition the site is the name of. Two of
;; a record's names share one token, so a line of this list may repeat a name
;; and its line (spec §5.3, D35).
(define (define-sites-of text)
  (let ([r (resolve-text text)])
    (map (lambda (occ)
           (let ([tok (cs:occurrence-token occ)])
             (list (cs:token-text tok) (cs:token-line tok)
                   (match (cs:occurrence-role occ)
                     [(cs:definition_name def) (cs:definition-anchor def)]
                     [else 'not-a-definition]))))
         (filter (lambda (occ) (match (cs:occurrence-role occ)
                                 [(cs:definition_name _) #t]
                                 [else #f]))
                 (cs:resolved-occurrences r)))))

;; The names a text's binders bind, in file order: the token the name is
;; written at, its line, and the name. The first two are not the third at a
;; body record, whose constructor is written at the record's own name (§5.3,
;; D35).
(define (bound-names-of text)
  (map (lambda (occ)
         (list (cs:token-text (cs:occurrence-token occ))
               (cs:token-line (cs:occurrence-token occ))
               (match (cs:occurrence-role occ)
                 [(cs:binder b) (cs:binding-name b)]
                 [else 'not-a-binder])))
       (filter (lambda (occ) (match (cs:occurrence-role occ)
                               [(cs:binder _) #t]
                               [else #f]))
               (cs:resolved-occurrences (resolve-text text)))))

;; The sites of one name in a file of the repo, against no interface.
(define (named-real-sites path name)
  (filter (lambda (s) (string=? (car s) name))
          (map site-view (cs:resolved-occurrences (resolve-path path)))))

;; A site without its line, for the checks about one rule.
(define (name-roles sites)
  (map (lambda (s) (list (car s) (car (cdr (cdr s))))) sites))

;; The sites of the one name in a text.
(define (named-sites text name)
  (filter (lambda (s) (string=? (car s) name)) (sites-of text)))

;; The resolution of a file of the repo.
(define (resolve-text text)
  (resolve-file no-env "x/fixture.ss" (read-scheme text)))

;; The resolution of a file of the repo, against no interface.
(define (resolve-path path)
  (resolve-file no-env path (read-scheme (read-file->string path))))

;; The role of the first site of name on line in a file of the repo, or
;; 'none when the file has no such site.
(define (role-at path name line)
  (let ([r (resolve-path path)])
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

;;; match

;; A pattern's variables bind its own clause's body. `()` and the `cons` and
;; `pair` heads are keywords, `_` skips a field and binds nothing, `else` is
;; the clause word, and a `(C p ...)` head is a name: the file's own definition
;; of it, a constructor's own name an import brings in, or unresolved (§5.3,
;; §6.4, D44). These checks resolve no import, so their heads are the last.
(check-equal! "scheme-resolve: a pattern's variables bind its clause"
              (list (list "match" 1 'keyword)
                    (list "e" 1 'unresolved)
                    (list "core:e" 1 'unresolved)
                    (list "u" 1 (list 'binder 1))
                    (list "m" 1 (list 'binder 1))
                    (list "o" 1 (list 'binder 1))
                    (list "f" 1 'unresolved)
                    (list "u" 1 (list 'local 1)))
              (sites-of "(match e [(core:e u m o) (f u)])\n"))

;; `_` binds nothing, and `else` is the clause word: a body's `_` would be a
;; use of a name nothing binds, and there is no such name in the pattern.
(check-equal! "scheme-resolve: _ and else in a pattern are no binders"
              (list (list "match" 1 'keyword)
                    (list "e" 1 'unresolved)
                    (list "cons" 1 'keyword)
                    (list "else" 1 'keyword))
              (sites-of "(match e [(cons _ _) 1] [else 2])\n"))

;; Two clauses may reuse a name as two binders: each body's use is its own
;; clause's, and the two binders are two sites, each at its own line.
(check-equal! "scheme-resolve: two clauses may reuse a name"
              (list (list "match" 1 'keyword)
                    (list "x" 1 'unresolved)
                    (list "a" 1 (list 'binder 1))
                    (list "a" 1 (list 'local 1))
                    (list "a" 2 (list 'binder 2))
                    (list "a" 2 (list 'local 2)))
              (sites-of (string-append "(match x [a a]\n"
                                       "  [a a])\n")))

;; A pattern variable wins over a top-level definition of its name, which is
;; what T03 got wrong: its body's `reps` was the file's, and now it is the
;; pattern's.
(check-equal! "scheme-resolve: a pattern's name wins over a top-level one"
              (list (list "define" 1 'keyword)
                    (list "reps" 1 (list 'define "reps"))
                    (list "define" 2 'keyword)
                    (list "has-sum?" 2 (list 'define "has-sum?"))
                    (list "rep" 2 (list 'binder 2))
                    (list "match" 3 'keyword)
                    (list "rep" 3 (list 'local 2))
                    (list "core:tuple" 3 'unresolved)
                    (list "reps" 3 (list 'binder 3))
                    (list "exists" 3 'unresolved)
                    (list "has-sum?" 3 (list 'top "def:has-sum?"))
                    (list "reps" 3 (list 'local 3))
                    (list "else" 4 'keyword))
              (sites-of (string-append
                         "(define reps 1)\n"
                         "(define (has-sum? rep)\n"
                         "  (match rep [(core:tuple reps) (exists has-sum? reps)]\n"
                         "    [else #f]))\n")))

;; The sites of a list whose role is the one role: 'binder, 'local or 'top.
(define (sites-role sites role)
  (filter (lambda (s)
            (let ([r (car (cdr (cdr s)))])
              (and (pair? r) (eq? (car r) role))))
          sites))

;; The line a binder stands on, or the binder's line a local use reaches.
(define (role-line site)
  (let ([view (car (cdr (cdr site)))])
    (if (pair? view) (car (cdr view)) 'none)))

;; The body uses T03 linked to a top-level name: `tests/unit/lower.ss` defines
;; `reps` at its top level and binds it again in `match` patterns, so a use in a
;; clause reaches the pattern's binder while one outside them reaches the
;; definition (spec §5.3). The file moves with the backend, so the lines are
;; found and not named: each binder has a use, and every use reaches a line that
;; holds a binder of the name.
(check-equal! "scheme-resolve: a real body use reaches its pattern's binder"
              (list #t #t #t)
              (let* ([sites (named-real-sites "tests/unit/lower.ss" "reps")]
                     [binders (map role-line (sites-role sites 'binder))]
                     [locals (map role-line (sites-role sites 'local))])
                (list (and (pair? binders) (pair? (sites-role sites 'top)))
                      (for-all (lambda (line) (if (memv line locals) #t #f))
                               binders)
                      (for-all (lambda (line) (if (memv line binders) #t #f))
                               locals))))

;; `checker/exhaust.sls:300`'s pattern head is unresolved while its fields bind
;; (spec §5.3, §6.4). No import is resolved here, so this head has nothing to
;; link to; the run's own env does (D44).
(check-equal! "scheme-resolve: a real pattern head is unresolved in this env, its fields bind"
              (list (list "sx:p_con" 300 'unresolved)
                    (list "ps" 300 (list 'binder 300)))
              (filter (lambda (s) (and (= (car (cdr s)) 300)
                                      (or (string=? (car s) "sx:p_con")
                                          (string=? (car s) "ps"))))
                      (map site-view
                           (cs:resolved-occurrences
                            (resolve-path "checker/exhaust.sls")))))

;; A nested pattern's variable binds the whole clause body, and `(quote x)` in
;; a pattern is data.
(check-equal! "scheme-resolve: a nested pattern binds the whole body"
              (list (list "match" 1 'keyword)
                    (list "x" 1 'unresolved)
                    (list "pair" 1 'keyword)
                    (list "a" 1 (list 'binder 1))
                    (list "cons" 1 'keyword)
                    (list "b" 1 (list 'binder 1))
                    (list "list" 1 'unresolved)
                    (list "a" 1 (list 'local 1))
                    (list "b" 1 (list 'local 1)))
              (sites-of "(match x [(pair a (cons b _)) (list a b)])\n"))

;; #' is an other literal, so the group after it is a live sibling.
(check-equal! "scheme-resolve: #'(a b) leaves a and b live"
              (list (list "a" 1 'unresolved) (list "b" 1 'unresolved))
              (sites-of "#'(a b)"))

(check-equal! "scheme-resolve: a quoted form is data"
              (list (list "define" 1 'keyword) (list "x" 1 (list 'define "x"))
                    (list "define" 2 'keyword) (list "y" 2 (list 'define "y")))
              (sites-of (string-append "(define x 'sym)\n(define y '(a b))\n")))

;; (quote e) is data, and so is a quasiquote's datum; the unquoted parts are
;; expressions (§5.3). A `,x` one quasiquote deeper is data of that level.
(check-equal! "scheme-resolve: a quasiquote resolves only its unquoted parts"
              (list (list "define" 1 'keyword) (list "b" 1 (list 'define "b"))
                    (list "define" 2 'keyword) (list "c" 2 (list 'define "c"))
                    (list "define" 3 'keyword) (list "y" 3 (list 'define "y"))
                    (list "b" 3 (list 'top "def:b"))
                    (list "c" 3 (list 'top "def:c"))
                    (list "b" 3 (list 'top "def:b")))
              (sites-of (string-append "(define b 1)\n"
                                       "(define c 2)\n"
                                       "(define y `(a ,b ,@c (d ,b)))\n")))

(check-equal! "scheme-resolve: a quasiquote inside a quasiquote is data too"
              (list (list "define" 1 'keyword) (list "y" 1 (list 'define "y"))
                    (list "define" 2 'keyword) (list "x" 2 (list 'define "x"))
                    (list "y" 2 (list 'top "def:y")))
              (sites-of (string-append "(define y 1)\n"
                                       "(define x `(a `(b ,,y ,c)))\n")))

;;; The rest of §5.3: records, conditions, syntax, values, do, the clause
;;; words

;; A record's names are definitions (spec §5.3): the record name, the
;; constructor and the predicate it makes up — all three written at the
;; record's one token, in name order (D35) — and each field's accessor and
;; mutator, at the field.
(check-equal! "scheme-resolve: a record mints its names as definitions"
              (list (list "point" 1 "def:point")
                    (list "point" 1 "def:make-point")
                    (list "point" 1 "def:point?")
                    (list "x" 2 "def:point-x")
                    (list "y" 2 "def:point-y")
                    (list "y" 2 "def:point-y-set!"))
              (define-sites-of (string-append "(define-record-type point\n"
                                              "  (fields x (mutable y))\n"
                                              "  (sealed #t))\n")))

;; Their kind is the record's, and the file's own definitions keep the kind
;; they had.
(check-equal! "scheme-resolve: a record's names are record definitions"
              (list (list "def:point" 'record) (list "def:make-point" 'record)
                    (list "def:point?" 'record) (list "def:point-x" 'record)
                    (list "def:point-y" 'record) (list "def:point-y-set!" 'record)
                    (list "def:bump!" 'value))
              (definitions-in no-env "x/fixture.ss"
                              (string-append
                               "(define-record-type point (fields x (mutable y)))\n"
                               "(define (bump! p) (point-x p))\n")))

;; A record of a shape the checker rejects mints no name this read cannot
;; place: no accessor off a field spec's literal, none off a head that is no
;; `immutable` and no `mutable`, and none off a name spec that spells no
;; record name — a field name `bad-field-x` off a record name that does not
;; exist would link to nothing (spec §5.3, D35).
(check-equal! "scheme-resolve: a record of an invalid shape mints no phantom name"
              (list (list "def:bad-field" 'record)
                    (list "def:make-bad-field" 'record)
                    (list "def:bad-field?" 'record)
                    (list "def:b" 'record)
                    (list "def:bad-field-a-set!" 'record))
              (definitions-in no-env "x/fixture.ss"
                              (string-append
                               "(define-record-type bad-field\n"
                               "  (fields (mutable a b) (other c) 1))\n"
                               "(define-record-type (bad-name make-bad-name)\n"
                               "  (fields a))\n")))

;; The same, on the fixture that holds them for the checker.
(check-equal! "scheme-resolve: the checker's fail fixture mints no phantom name"
              '()
              (filter (lambda (anchor)
                        (or (string=? anchor "def:-a")
                            (string=? anchor "def:bad-field-1")
                            (string=? anchor "def:bad-field-c")
                            (string=? anchor "def:bad-name")))
                      (map cs:definition-anchor
                           (cs:resolved-definitions
                            (resolve-path "tests/checker/fail/syntax-record.sls")))))

;; The clause words are keywords, the field names are no name site of their
;; own, and a use of an accessor is a use of the definition it minted.
(check-equal! "scheme-resolve: a record's clause words are keywords"
              (list (list "define-record-type" 1 'keyword)
                    (list "fields" 1 'keyword)
                    (list "mutable" 1 'keyword)
                    (list "define" 2 'keyword)
                    (list "point-x" 2 (list 'top "def:point-x")))
              (filter (lambda (s)
                        (or (eq? (car (cdr (cdr s))) 'keyword)
                            (not (memv (string->symbol (car s))
                                       '(point x get p)))))
                      (sites-of (string-append
                                 "(define-record-type point"
                                 " (fields (mutable x)))\n"
                                 "(define (get p) (point-x p))\n"))))

;; The other spelling: `(name make pred)` spells the three, and a field spec
;; spells its own accessor and mutator (§5.3).
(check-equal! "scheme-resolve: a record's spelled names are its own"
              (list (list "pt" 1 "def:pt") (list "make-pt" 1 "def:make-pt")
                    (list "pt?" 1 "def:pt?")
                    (list "pt-x" 2 "def:pt-x")
                    (list "pt-y" 3 "def:pt-y") (list "set-pt-y!" 3 "def:set-pt-y!"))
              (define-sites-of (string-append
                                "(define-record-type (pt make-pt pt?)\n"
                                "  (fields (immutable x pt-x)\n"
                                "          (mutable y pt-y set-pt-y!)))\n")))

;; A condition's name, constructor, predicate and accessors are definitions,
;; and its parent is a use of another library's condition (§5.3).
(check-equal! "scheme-resolve: a condition mints four definitions"
              (list (list "cond1" 1 "def:cond1")
                    (list "make-cond1" 1 "def:make-cond1")
                    (list "cond1?" 1 "def:cond1?")
                    (list "cond1-field" 2 "def:cond1-field"))
              (define-sites-of (string-append
                                "(define-condition-type cond1 parent"
                                " make-cond1 cond1?\n"
                                "  (field cond1-field))\n")))

;; The real ones: vhc/runtime/exception.sls defines these four and the
;; panic's four (it exports the constructor, predicate and accessor of each,
;; never the condition's own name), and the exported ones are what make its
;; importers' uses reach a `def:` anchor (spec §5.3, §5.4).
(check-equal! "scheme-resolve: exception.sls's condition names are definitions"
              (list (list "def:&haskell-exception" 'condition)
                    (list "def:make-haskell-exception" 'condition)
                    (list "def:haskell-exception?" 'condition)
                    (list "def:haskell-exception-payload" 'condition)
                    (list "def:&haskell-panic" 'condition)
                    (list "def:make-haskell-panic" 'condition)
                    (list "def:haskell-panic?" 'condition)
                    (list "def:haskell-panic-message" 'condition))
              (filter (lambda (d) (eq? (car (cdr d)) 'condition))
                      (map definition-view
                           (cs:resolved-definitions
                            (resolve-path "vhc/runtime/exception.sls")))))

;; Two condition types, so two parents: the exception's and the panic's. A
;; parent is a use of another library's condition, not a definition (§5.3).
;; exception.sls moves with the runtime's stages, so no line is named: a
;; condition type's form gives one parent, standing on the form's own line.
(check-equal! "scheme-resolve: a condition's parent is a use"
              (list #t #t #t)
              (let* ([path "vhc/runtime/exception.sls"]
                     [parents (named-real-sites path "&serious")]
                     [form-lines
                      (map (lambda (s) (car (cdr s)))
                           (named-real-sites path "define-condition-type"))])
                (list (and (> (length form-lines) 1)
                           (= (length parents) (length form-lines)))
                      (for-all (lambda (p)
                                 (if (memv (car (cdr p)) form-lines) #t #f))
                               parents)
                      (for-all (lambda (p)
                                 (equal? (car (cdr (cdr p)))
                                         (list 'external '("chezscheme"))))
                               parents))))

;; A define-syntax's name is a definition and its body is no site at all: the
;; atoms `lambda`, `stx` and `syntax-case` hold nothing, and `e` is the
;; pattern's, which is data (§5.3).
(check-equal! "scheme-resolve: a syntax's name is a definition, its body no site"
              (list (list "define-syntax" 1 'keyword)
                    (list "twice" 1 (list 'define "twice"))
                    (list "define" 3 'keyword)
                    (list "f" 3 (list 'define "f"))
                    (list "e" 3 (list 'binder 3))
                    (list "twice" 3 (list 'top "def:twice"))
                    (list "e" 3 (list 'local 3)))
              (sites-of (string-append
                         "(define-syntax twice\n"
                         "  (lambda (stx) (syntax-case stx () [(_ e) #'(+ e e)])))\n"
                         "(define (f e) (twice e))\n")))

;; The real one: vhc/match.sls mints `match`, and its Note comes first in the
;; file (spec §5.3, §7).
(check-equal! "scheme-resolve: match.sls mints match, and its Note comes first"
              (list (list "def:match%20expansion" 'note)
                    (list "def:match" 'syntax))
              (map definition-view
                   (cs:resolved-definitions (resolve-path "vhc/match.sls"))))

;; Every name a define-values binds is a definition, and its value is an
;; expression like any other (§5.3).
(check-equal! "scheme-resolve: define-values binds each name"
              (list (list "a" 1 "def:a") (list "b" 1 "def:b"))
              (define-sites-of "(define-values (a b) (values 1 (f)))\n"))

(check-equal! "scheme-resolve: a define-values value is an expression"
              (list (list "a" 1 (list 'define "a"))
                    (list "b" 1 (list 'define "b"))
                    (list "values" 1 'unresolved)
                    (list "f" 1 'unresolved)
                    (list "g" 2 (list 'define "g"))
                    (list "list" 2 'unresolved)
                    (list "a" 2 (list 'top "def:a"))
                    (list "b" 2 (list 'top "def:b")))
              (filter (lambda (s)
                        (not (eq? (car (cdr (cdr s))) 'keyword)))
                      (sites-of (string-append
                                 "(define-values (a b) (values 1 (f)))\n"
                                 "(define (g) (list a b))\n"))))

;; A do's binders bind its test, its results and its body; the inits are
;; outside them, the steps inside (§5.3).
(check-equal! "scheme-resolve: do's binders bind its test and body"
              (list (list "n" 1 (list 'binder 1))
                    (list "i" 2 (list 'binder 2))
                    (list "i" 2 (list 'local 2))
                    (list "s" 2 (list 'binder 2))
                    (list "s" 2 (list 'local 2))
                    (list "i" 2 (list 'local 2))
                    (list "i" 3 (list 'local 2))
                    (list "n" 3 (list 'local 1))
                    (list "s" 3 (list 'local 2))
                    (list "i" 4 (list 'local 2)))
              (filter (lambda (s)
                        (memv (string->symbol (car s)) '(i s n)))
                      (sites-of (string-append
                                 "(define (f n)\n"
                                 "  (do ([i 0 (+ i 1)] [s 0 (+ s i)])\n"
                                 "      ((= i n) s)\n"
                                 "    (g i)))\n"))))

;; The `else` and `=>` of a cond, a case and a guard clause are keywords
;; (§5.3); the case's key list `((a))` is data and holds no site, and a
;; definition of `=>` still wins, which the next check shows.
(check-equal! "scheme-resolve: else and => are keywords"
              (list (list "define" 1 'keyword)
                    (list "cond" 2 'keyword) (list "=>" 2 'keyword)
                    (list "else" 2 'keyword)
                    (list "define" 3 'keyword)
                    (list "case" 4 'keyword) (list "=>" 4 'keyword)
                    (list "else" 4 'keyword)
                    (list "define" 5 'keyword)
                    (list "guard" 6 'keyword) (list "else" 6 'keyword))
              (filter (lambda (s)
                        (or (eq? (car (cdr (cdr s))) 'keyword)
                            (string=? (car s) "=>")))
                      (sites-of (string-append
                                 "(define (f x)\n"
                                 "  (cond [(= x 1) => (g)] [else 2]))\n"
                                 "(define (h x)\n"
                                 "  (case x [((a)) => (g)] [else 2]))\n"
                                 "(define (k x)\n"
                                 "  (guard (e [else 2]) (g x)))\n"))))

(check-equal! "scheme-resolve: a bound => is a use, not a keyword"
              (list (list "=>" 1 (list 'binder 1))
                    (list "=>" 2 (list 'local 1))
                    (list "=>" 2 (list 'local 1)))
              (filter (lambda (s) (string=? (car s) "=>"))
                      (sites-of (string-append
                                 "(define (f =>)\n"
                                 "  (cond [(g) => (h)] [else =>]))\n"))))

;; A body's record binds to the end of the body (§5.3, G7): the names it
;; mints are the binders, written at the record's and the field's own tokens.
(check-equal! "scheme-resolve: a body record's names are its binders"
              (list (list "box" 2 "box") (list "box" 2 "box?")
                    (list "box" 2 "make-box")
                    (list "v" 2 "box-v") (list "v" 2 "box-v-set!")
                    (list "b" 3 "b"))
              (bound-names-of (string-append
                               "(define (f)\n"
                               "  (define-record-type box (fields (mutable v)))\n"
                               "  (let ([b (make-box 1)]) (box-v b)))\n")))

(check-equal! "scheme-resolve: a body record's uses are its own binders"
              (list (list "make-box" 3 (list 'local 2))
                    (list "box-v" 3 (list 'local 2)))
              (filter (lambda (s) (or (string=? (car s) "make-box")
                                      (string=? (car s) "box-v")))
                      (sites-of (string-append
                                 "(define (f)\n"
                                 "  (define-record-type box (fields (mutable v)))\n"
                                 "  (let ([b (make-box 1)]) (box-v b)))\n"))))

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
        (eq? (resolve-file no-env "x/fixture.ss" (read-scheme "(a")) #f))

;;; The header: the library name, the exports and the imports

;; An interface a test builds by hand: the file a library name says, its
;; parts, the names it exports, each with its own anchor, and the Notes its file
;; defines, in file order (§7) — the last '() for a file with none.
(define (interface-at path parts exports notes)
  (cs:make-interface path
                     (some (cs:make-library_name parts))
                     (map (lambda (name) (cs:make-export name path
                                                         (string-append "def:" name)))
                          exports)
                     exports
                     notes))

;; A library with one export of a name it defines, and one of a name it
;; does not.
(check-equal! "scheme-resolve: a library's header sites"
              (list (list "library" 1 'keyword)
                    (list "lib" 1 (list 'library '("lib") (some "x/lib.sls")))
                    (list "export" 2 'keyword)
                    (list "f" 2 (list 'top "def:f"))
                    (list "g" 2 (list 'define "g"))
                    (list "import" 3 'keyword)
                    (list "chezscheme" 3 (list 'library '("chezscheme") #f))
                    (list "define" 4 'keyword)
                    (list "f" 4 (list 'define "f")))
              (sites-in (import-env-of
                         (list (interface-at "x/lib.sls" '("lib") '("f") '())))
                        "x/lib.sls"
                        (string-append "(library (lib)\n"
                                       "  (export f g)\n"
                                       "  (import (chezscheme))\n"
                                       "  (define (f) 1))\n")))

;; The export of a name the file does not define is a definition of its own,
;; anchored at the export list (exp:), and the one it does define is the
;; define's.
(check-equal! "scheme-resolve: an export the file does not define is an export"
              (list (list "exp:g" 'export) (list "def:f" 'value))
              (definitions-in no-env "x/lib.sls"
                              (string-append "(library (lib)\n"
                                             "  (export g f)\n"
                                             "  (import (chezscheme))\n"
                                             "  (define (f) 1))\n")))

;; Two exports of one undefined name are two definitions, and the second
;; needs its own anchor (§4.4).
(check-equal! "scheme-resolve: a repeated export gets :2"
              (list (list "exp:g" 'export) (list "exp:g:2" 'export))
              (definitions-in no-env "x/lib.sls"
                              (string-append "(library (lib)\n"
                                             "  (export g g)\n"
                                             "  (import (chezscheme)))\n")))

;;; A file whose first form is not its library (D41)

;; The definitions and the sites of a text, or 'raised for a text the resolver
;; raises on. These checks are about texts that must not raise, so a raise is
;; a value they compare and fail on — not a crash that takes the rest of the
;; file with it, which is how the corpus pass met this one (D41).
(define (definitions-or-raise env path text)
  (guard (c [else 'raised]) (definitions-in env path text)))

(define (sites-or-raise env path text)
  (guard (c [else 'raised]) (sites-in env path text)))

;; The sites of one name, or 'raised.
(define (named-sites-or-raise env path text name)
  (guard (c [else 'raised])
    (filter (lambda (site) (string=? (car site) name))
            (sites-in env path text))))

;; A form before the library, or a script's `#!` line, used to put pass 1 and
;; pass 2 out of step: pass 1 minted the definitions of a file's top level,
;; dropping a leading library's header and nothing else, while pass 2 walked
;; any `library` form and went on into its body — so a definition site was
;; asked for that pass 1 never made, and the run died on `cdr` of an empty
;; list. A tracked spike whose first line is `#!chezscheme` and whose second
;; form is its library found it. Pass 1 now mints every top-level library's
;; body, which is what pass 2 walks.

;; The crashing text, with the script header read as the comment it is
;; (D33, D41).
(check-equal! "scheme-resolve: a library after a #! line still defines its names"
              (list (list "def:x" 'value))
              (definitions-or-raise no-env "x/lib.sls"
                              (string-append "#!chezscheme\n"
                                             "(library (a b) (export)\n"
                                             "  (import (chezscheme))\n"
                                             "  (define x 1))\n")))

;; And the crashing text with a form before the library: both names are
;; definitions.
(check-equal! "scheme-resolve: a form before the library keeps both definitions"
              (list (list "def:y" 'value) (list "def:x" 'value))
              (definitions-or-raise no-env "x/lib.sls"
                              (string-append "(define y 1)\n"
                                             "(library (a b) (export)\n"
                                             "  (import (chezscheme))\n"
                                             "  (define x 1))\n")))

;; The library's body is walked too, and every site of the file is where it
;; should be: both heads are keywords, both names definitions, and the
;; library's own name and import are library_ref and a keyword.
(check-equal! "scheme-resolve: a form before the library is still walked"
              (list (list "define" 1 'keyword)
                    (list "y" 1 (list 'define "y"))
                    (list "library" 2 'keyword)
                    (list "a" 2 (list 'library (list "a" "b") #f))
                    (list "b" 2 (list 'library (list "a" "b") #f))
                    (list "export" 2 'keyword)
                    (list "import" 3 'keyword)
                    (list "chezscheme" 3 (list 'library (list "chezscheme") #f))
                    (list "define" 4 'keyword)
                    (list "x" 4 (list 'define "x")))
              (sites-or-raise no-env "x/lib.sls"
                        (string-append "(define y 1)\n"
                                       "(library (a b) (export)\n"
                                       "  (import (chezscheme))\n"
                                       "  (define x 1))\n")))

;; An export list that is not the file's own — a library after another form —
;; mints no def_export and takes no crash: a name the file defines is a use of
;; it, and one it does not define holds no site at all. The file's own library
;; is its leading one, and it has none here, so there is no exp: anchor.
(check-equal! "scheme-resolve: a later library's export list mints nothing"
              (list (list "def:y" 'value) (list "def:x" 'value))
              (definitions-or-raise no-env "x/lib.sls"
                              (string-append "(define y 1)\n"
                                             "(library (a b) (export y w)\n"
                                             "  (import (chezscheme))\n"
                                             "  (define x 1))\n")))

(check-equal! "scheme-resolve: a later library's export of a defined name is a use"
              (list (list "y" 1 (list 'define "y"))
                    (list "y" 2 (list 'top "def:y")))
              (named-sites-or-raise no-env "x/lib.sls"
                                   (string-append "(define y 1)\n"
                                                  "(library (a b) (export y w)\n"
                                                  "  (import (chezscheme))\n"
                                                  "  (define x 1))\n")
                                   "y"))

(check-equal! "scheme-resolve: a later library's export of w holds no site"
              '()
              (named-sites-or-raise no-env "x/lib.sls"
                                   (string-append "(define y 1)\n"
                                                  "(library (a b) (export y w)\n"
                                                  "  (import (chezscheme))\n"
                                                  "  (define x 1))\n")
                                   "w"))

;; The controls the review bisected: a library first is read as it was, and a
;; `#!` line on its own is a file with nothing in it.
(check-equal! "scheme-resolve: a library first is read as it was"
              (list (list "def:x" 'value))
              (definitions-or-raise no-env "x/lib.sls"
                              (string-append "(library (a b) (export)\n"
                                             "  (import (chezscheme))\n"
                                             "  (define x 1))\n")))

(check-equal! "scheme-resolve: a #! line alone is a file with nothing in it"
              (list '() '())
              (list (definitions-or-raise no-env "x/lib.sls" "#!chezscheme\n")
                    (sites-or-raise no-env "x/lib.sls" "#!chezscheme\n")))

;; A program has no header: its `(import ...)` forms are top-level forms,
;; and each one's library names are library_ref from where it stands (§5.2).
(check-equal! "scheme-resolve: a program's two imports are both walked"
              (list (list "import" 1 'keyword)
                    (list "vhc" 1 (list 'library '("vhc" "std") #f))
                    (list "std" 1 (list 'library '("vhc" "std") #f))
                    (list "import" 2 'keyword)
                    (list "vhc" 2 (list 'library '("vhc" "match") #f))
                    (list "match" 2 (list 'library '("vhc" "match") #f))
                    (list "define" 4 'keyword)
                    (list "f" 4 (list 'define "f")))
              (sites-in no-env "x/prog.ss"
                        (string-append "(import (vhc std))\n"
                                       "(import (vhc match))\n"
                                       "\n"
                                       "(define (f) 1)\n")))

;; The set words of §5.4 are keywords, a library name inside one is still
;; library_ref, and the names a set spells are no site: an `only` name, a
;; `rename`'s old and new name, a prefix and a `for` level are not names
;; the file itself uses.
;; The set words are keywords, `for`'s levels and a prefix are no name at
;; all, and the names an `only`, `except` or `rename` set spells are the
;; library's (§5.4).
(check-equal! "scheme-resolve: the set words, and the names they spell"
              (list (list "import" 1 'keyword)
                    (list "only" 1 'keyword)
                    (list "rnrs" 1 (list 'library '("rnrs") #f))
                    (list "car" 1 (list 'external '("rnrs")))
                    (list "import" 2 'keyword)
                    (list "except" 2 'keyword)
                    (list "rnrs" 2 (list 'library '("rnrs" "lists") #f))
                    (list "lists" 2 (list 'library '("rnrs" "lists") #f))
                    (list "assq" 2 (list 'external '("rnrs" "lists")))
                    (list "import" 3 'keyword)
                    (list "prefix" 3 'keyword)
                    (list "rnrs" 3 (list 'library '("rnrs") #f))
                    (list "import" 4 'keyword)
                    (list "rename" 4 'keyword)
                    (list "rnrs" 4 (list 'library '("rnrs") #f))
                    (list "car" 4 (list 'external '("rnrs")))
                    (list "c" 4 (list 'external '("rnrs")))
                    (list "import" 5 'keyword)
                    (list "for" 5 'keyword)
                    (list "rnrs" 5 (list 'library '("rnrs") #f)))
              (sites-in no-env "x/prog.ss"
                        (string-append "(import (only (rnrs) car))\n"
                                       "(import (except (rnrs lists) assq))\n"
                                       "(import (prefix (rnrs) r:))\n"
                                       "(import (rename (rnrs) (car c)))\n"
                                       "(import (for (rnrs) run))\n")))

;; A name that no binding and no top-level definition gives, from a library
;; the repo has no file for: outside, with that library (§4.7).
(check-equal! "scheme-resolve: a name from a library with no file is outside"
              (list (list "import" 1 'keyword)
                    (list "rnrs" 1 (list 'library '("rnrs") #f))
                    (list "car" 2 (list 'external '("rnrs")))
                    (list "display" 2 (list 'external '("rnrs"))))
              (sites-in no-env "x/prog.ss"
                        (string-append "(import (rnrs))\n"
                                       "(car display)\n")))

;; The trap: `(vhc match)` exports the syntax `match`, and an import is no
;; binding, so `match` stays a keyword and the pattern's atoms stay
;; site-less (§5.3). An import that counted as a binding would make `match`
;; a call and the pattern's `a` a use, in every file of the corpus.
(check-equal! "scheme-resolve: an imported match is still a keyword"
              (list (list "match" 3 'keyword)
                    (list "x" 3 (list 'local 2))
                    (list "a" 3 'unresolved)
                    (list "a" 3 'unresolved))
              (let ([env (import-env-of (list (interface-at "vhc/match.sls"
                                                                 '("vhc" "match")
                                                                 '("match") '())))])
                (filter (lambda (site) (= (car (cdr site)) 3))
                        (sites-in env "x/prog.ss"
                                  (string-append "(import (vhc match))\n"
                                                 "(define (f x)\n"
                                                 "  (match x [(a) a]))\n")))))

;; `bound?` looks at the file's own bindings only, which is what keeps the
;; match above a keyword: a `define` of the name does make it a name.
(check-equal! "scheme-resolve: a definition of match makes it a call"
              (list (list "match" 3 (list 'top "def:match")))
              (let ([env (import-env-of (list (interface-at "vhc/match.sls"
                                                                 '("vhc" "match")
                                                                 '("match") '())))])
                (filter (lambda (site) (= (car (cdr site)) 3))
                        (sites-in env "x/prog.ss"
                                  (string-append "(import (vhc match))\n"
                                                 "(define (match x) x)\n"
                                                 "(match 1)\n")))))

;; A header may hold two `(export ...)` groups, and the file's export list
;; is both of them: pass 1 and pass 2 must read the same list, or a def_export
;; would have no entry and the run would stop.
(check-equal! "scheme-resolve: a header with two export groups"
              (list (list "exp:g" 'export) (list "exp:h" 'export) (list "def:f" 'value))
              (definitions-in no-env "x/lib.sls"
                              (string-append "(library (lib)\n"
                                             "  (export f g)\n"
                                             "  (import (chezscheme))\n"
                                             "  (export h)\n"
                                             "  (define (f) 1))\n")))

;; A version list and a `library` wrapper are how R6RS spells a library
;; name: the identifiers of the name are library_ref, and neither `library`
;; nor the version is one of them (§5.4).
(check-equal! "scheme-resolve: a version list and a library wrapper name a library"
              (list (list "import" 1 'keyword)
                    (list "rnrs" 1 (list 'library '("rnrs" "base") #f))
                    (list "base" 1 (list 'library '("rnrs" "base") #f))
                    (list "import" 2 'keyword)
                    (list "rnrs" 2 (list 'library '("rnrs" "lists") #f))
                    (list "lists" 2 (list 'library '("rnrs" "lists") #f)))
              (sites-in no-env "x/prog.ss"
                        (string-append "(import (rnrs base (6)))\n"
                                       "(import (library (rnrs lists)))\n")))

;; A name a set took away is nobody's, even from a library the file takes
;; whole (§4.7): `except` and a `rename`'s old name are excluded.
(check-equal! "scheme-resolve: a name a set took away is unresolved"
              (list (list "car" 1 (list 'external '("rnrs")))
                    (list "car" 2 'unresolved)
                    (list "car" 3 (list 'external '("rnrs")))
                    (list "cdr" 3 (list 'external '("rnrs")))
                    (list "car" 4 'unresolved)
                    (list "cdr" 4 (list 'external '("rnrs"))))
              (let ([sites (sites-in no-env "x/prog.ss"
                                     (string-append "(import (except (rnrs) car))\n"
                                                    "(car)\n"
                                                    "(import (rename (rnrs) (car cdr)))\n"
                                                    "(car cdr)\n"))])
                (filter (lambda (site) (member (car site) '("car" "cdr"))) sites)))

;;; The names a set spells

;; A name in an `only`, `except` or `rename` set is a use of the imported
;; library's definition of it, so it takes the role the name gets where the
;; file uses it, and one the library does not export is unresolved (§5.4).
(check-equal! "scheme-resolve: an only set's names are the library's"
              (list (list "pair" 1 (list 'imported (list "vhc" "std") "vhc/std.sls"
                                         "def:pair"))
                    (list "missing" 1 'unresolved))
              (let ([sites (sites-in (import-env-of
                                      (list (interface-at "vhc/std.sls" '("vhc" "std")
                                                          '("pair") '())))
                                     "x/prog.ss"
                                     "(import (only (vhc std) pair missing))\n")])
                (filter (lambda (site) (member (car site) '("pair" "missing"))) sites)))

(check-equal! "scheme-resolve: an except set's names are the library's"
              (list (list "car" 1 (list 'external (list "rnrs"))))
              (let ([sites (sites-of "(import (except (rnrs) car))\n")])
                (filter (lambda (site) (string=? (car site) "car")) sites)))

;; A rename pair spells the library's old name twice: once as the name the set
;; drops and once as the name the file goes on to use.
(check-equal! "scheme-resolve: a rename pair's two names are the library's"
              (list (list "pair" 1 (list 'imported (list "vhc" "std") "vhc/std.sls"
                                         "def:pair"))
                    (list "cons" 1 (list 'imported (list "vhc" "std") "vhc/std.sls"
                                         "def:pair")))
              (let ([sites (sites-in (import-env-of
                                      (list (interface-at "vhc/std.sls" '("vhc" "std")
                                                          '("pair") '())))
                                     "x/prog.ss"
                                     "(import (rename (vhc std) (pair cons)))\n")])
                (filter (lambda (site) (member (car site) '("pair" "cons"))) sites)))

;;; The imported role

;; The sites of the one name in a text of a file at path, resolved against env.
(define (named-sites-in env path text name)
  (filter (lambda (site) (string=? (car site) name)) (sites-in env path text)))

;; A name the file binds neither locally nor at the top level is a use of the
;; library its imports take it from (spec §5.4, §5.5): the library the import
;; names, the file the anchor is in and the anchor itself. A hand-made env is
;; enough here; the real tree is below.
(check-equal! "scheme-resolve: a use of an imported name is the library's definition"
              (list (list "pair" 2 (list 'imported (list "vhc" "std") "vhc/std.sls"
                                         "def:pair")))
              (named-sites-in (import-env-of (list (interface-at "vhc/std.sls"
                                                                 '("vhc" "std")
                                                                 '("pair") '())))
                              "x/prog.ss"
                              "(import (vhc std))\n(pair)\n"
                              "pair"))

;; The names an `(import ...)` brings in count from where the form is (§5.2):
;; the same name is unresolved above the form and the library's below it.
(check-equal! "scheme-resolve: an import counts from where it is"
              (list (list "pair" 1 'unresolved)
                    (list "pair" 3 (list 'imported (list "vhc" "std") "vhc/std.sls"
                                         "def:pair")))
              (named-sites-in (import-env-of (list (interface-at "vhc/std.sls"
                                                                 '("vhc" "std")
                                                                 '("pair") '())))
                              "x/prog.ss"
                              (string-append "(pair)\n(import (vhc std))\n(pair)\n")
                              "pair"))

;; A program may import twice, and the second form's names are in scope after
;; it: the first import's names stay, and the second's are added (§5.2).
(check-equal! "scheme-resolve: a second import applies after the first"
              (list (list "pair" 3 (list 'imported (list "vhc" "std") "vhc/std.sls"
                                         "def:pair"))
                    (list "keyword?" 4 (list 'imported (list "checker" "keywords")
                                             "checker/keywords.sls"
                                             "def:keyword?")))
              (let ([env (import-env-of
                          (list (interface-at "vhc/std.sls" '("vhc" "std") '("pair") '())
                                (interface-at "checker/keywords.sls"
                                              '("checker" "keywords")
                                              '("keyword?") '())))])
                (append (named-sites-in env "x/prog.ss"
                                        (string-append "(import (vhc std))\n"
                                                       "(import (checker keywords))\n"
                                                       "(pair)\n(keyword?)\n")
                                        "pair")
                        (named-sites-in env "x/prog.ss"
                                        (string-append "(import (vhc std))\n"
                                                       "(import (checker keywords))\n"
                                                       "(pair)\n(keyword?)\n")
                                        "keyword?"))))

;; `bound?` counts the file's own bindings and no import (§5.3): `(vhc match)`
;; exports the syntax `match`, so counting imports would make every `match` a
;; call and its pattern atoms uses.
(check-equal! "scheme-resolve: an imported syntax's name is still a keyword"
              (list (list "match" 2 'keyword) (list "x" 2 'unresolved))
              (let ([env (import-env-of (list (interface-at "vhc/match.sls"
                                                             '("vhc" "match")
                                                             '("match") '())))])
                (filter (lambda (site) (and (= (car (cdr site)) 2)
                                            (member (car site) '("match" "x"))))
                        (sites-in env "x/prog.ss"
                                  (string-append "(import (vhc match))\n"
                                                 "(match x [(a) a])\n")))))

;;; A schema library's names (spec §5.5, §6.4)

;; The env of a run over two `.chr` modules: the chr index over them, its
;; libraries added to a Scheme index's table, and the env the pages resolve
;; against — the order the generator does it in (code-explorer main).
(define schemas-env
  (let* ([chr-index (build-chr-index "." '("tests/unit/chr/shapes.chr"
                                           "checker/sx.chr"))]
         [index (build-index "." '("vhc/std.sls"))])
    (index-add-schema-modules! index (chr-schema-modules chr-index))
    (index-env index)))

;; What a name of `(ychr ground-types shapes)` is in tests/unit/match.ss: the
;; module's one file is test data, so §6.3's third step picked it and the link
;; is a guess (§5.5).
(define (shapes-role anchor title)
  (list 'generated '("ychr" "ground-types" "shapes")
        "tests/unit/chr/shapes.chr" anchor title (list 'third-step 1)))

;; What a name of `(ychr ground-types sx)` is: the module's file is outside
;; test data, so the run is sure of it and no guess is attached.
(define (sx-role anchor title)
  (list 'generated '("ychr" "ground-types" "sx") "checker/sx.chr" anchor title #f))

;; The role of the one site of a text that goes by name.
(define (role-of-name env path text name)
  (let ([sites (named-sites-in env path text name)])
    (if (pair? sites) (car (cdr (cdr (car sites)))) 'no-site)))

;; A use of a name §6.4 generates is a generated site: the file the module's
;; import landed on, the anchor its declaration minted, and G5's words — which
;; is why a page formats nothing (§5.5).
(check-equal! "scheme-resolve: a use of a schema name is a generated site"
              (list (list "sh:make-point" 2
                          (shapes-role "def:point:2"
                                       "constructor point(x :: int, y :: int) of type point")))
              (named-sites-in schemas-env "tests/unit/match.ss"
                              "(import (prefix (ychr ground-types shapes) sh:))\n(sh:make-point 1 2)\n"
                              "sh:make-point"))

;; A name an `only` set spells takes the role the name gets where the file uses
;; it, and a name the set leaves out is nobody's (§5.4, §5.5).
(check-equal! "scheme-resolve: an only set's schema name is generated, the rest unresolved"
              (list (list "make-point" 1 (shapes-role "def:point:2"
                                                      "constructor point(x :: int, y :: int) of type point"))
                    (list "make-point" 2 (shapes-role "def:point:2"
                                                      "constructor point(x :: int, y :: int) of type point"))
                    (list "red" 3 'unresolved))
              (let ([sites (sites-in schemas-env "tests/unit/match.ss"
                                     (string-append
                                      "(import (only (ychr ground-types shapes) make-point))\n"
                                      "(make-point 1 2)\n(red)\n"))])
                (filter (lambda (site) (member (car site) '("make-point" "red"))) sites)))

;; A rename renames a name the library offers: `make-loc` and, since D44, `loc`
;; itself are names of sx.chr's `loc` constructor, so `l` and `loc` are that
;; name's and a use of either links to the constructor. (Q8 read `loc` as no
;; name of the library, which held while §6.4's table was the whole of it.)
(check-equal! "scheme-resolve: a rename renames a generated name, and loc is the constructor's"
              (list (list "make-loc" 1 (sx-role "def:loc:2"
                                                "constructor loc(file :: string, line :: int, col :: int) of type loc"))
                    (list "l" 1 (sx-role "def:loc:2"
                                         "constructor loc(file :: string, line :: int, col :: int) of type loc"))
                    (list "l" 2 (sx-role "def:loc:2"
                                         "constructor loc(file :: string, line :: int, col :: int) of type loc"))
                    (list "loc" 3 (sx-role "def:loc:2"
                                           "constructor loc(file :: string, line :: int, col :: int) of type loc")))
              (let ([sites (sites-in schemas-env "tests/unit/match.ss"
                                     (string-append
                                      "(import (rename (ychr ground-types sx) (make-loc l)))\n"
                                      "(l 1 2)\n(loc 3)\n"))])
                (filter (lambda (site) (member (car site) '("make-loc" "l" "loc")))
                        sites)))

;; Two forms of one library that spell the *same* name: the first of them
;; claims it (§5.4), so `make-point` is the constructor when the `only` set
;; stands first and the type's `point-type?` when the rename does. Both orders
;; are checked, so a last-wins table fails one of the two: nothing here reads
;; the name alone, since each form's entry is a different declaration.
(define (two-form-role first-form second-form)
  (let ([sites (sites-in schemas-env "tests/unit/match.ss"
                         (string-append
                          "(import " first-form "\n        " second-form ")\n"
                          "(make-point 1 2)\n"))])
    (filter (lambda (site) (and (string=? (car site) "make-point")
                                (= (car (cdr site)) 3)))
            sites)))

(check-equal! "scheme-resolve: the first form of a library claims the name it spells"
              (list (list "make-point" 3
                          (shapes-role "def:point:2"
                                       "constructor point(x :: int, y :: int) of type point")))
              (two-form-role "(only (ychr ground-types shapes) make-point)"
                             "(rename (ychr ground-types shapes) (point-type? make-point))"))

(check-equal! "scheme-resolve: and the other order claims it for the other form"
              (list (list "make-point" 3 (shapes-role "def:point" "type point")))
              (two-form-role "(rename (ychr ground-types shapes) (point-type? make-point))"
                             "(only (ychr ground-types shapes) make-point)"))

;; The library name of a schema import is a library_ref with the module's file,
;; so a page links `(ychr ground-types shapes)` to shapes.chr.html (§5.5, Q6);
;; a module the run has no `.chr` for has no file and stays plain text (§4.7).
(check-equal! "scheme-resolve: a schema library's name links to its module's page"
              (list (list 'library '("ychr" "ground-types" "shapes")
                          "tests/unit/chr/shapes.chr")
                    (list 'library '("ychr" "ground-types" "nosuch") #f))
              (list (role-of-name schemas-env "tests/unit/match.ss"
                                  "(import (prefix (ychr ground-types shapes) sh:))\n"
                                  "shapes")
                    (role-of-name schemas-env "tests/unit/match.ss"
                                  "(import (prefix (ychr ground-types nosuch) sh:))\n"
                                  "nosuch")))

;;; A pattern head (spec §5.3, §6.4, D44)

;; The sites of a name on a text's last line: a text here opens with its import
;; forms, which spell the names the heads below spell too.
(define (head-sites-of text name)
  (let ([line (length (split-lines text))])
    (filter (lambda (site) (= (car (cdr site)) line))
            (named-sites-in schemas-env "tests/unit/match.ss" text name))))

;; A head the file defines is that definition and nothing else, even when an
;; import claims the spelling too: the file's own top-level name is asked
;; first (D44). `loc` is sx.chr's constructor, and here it is a define as well.
(check-equal! "scheme-resolve: a pattern head the file defines is its definition"
              (list (list "loc" 3 (list 'top "def:loc")))
              (head-sites-of
               (string-append "(import (ychr ground-types sx))\n"
                              "(define loc 1)\n"
                              "(match b [(loc x) x])\n")
               "loc"))

;; A head an import declares is the constructor's own name, which its library
;; offers beside §6.4's (D44): `circle` through an `only` set, `sh:circle`
;; through a prefix, and both land on the constructor's own declaration.
(check-equal! "scheme-resolve: a pattern head an import declares is generated"
              (list (list (list "circle" 2
                                (shapes-role "def:circle"
                                             "constructor circle(center :: point, r :: int) of type shape")))
                    (list (list "sh:circle" 2
                                (shapes-role "def:circle"
                                             "constructor circle(center :: point, r :: int) of type shape"))))
              (list (head-sites-of
                     (string-append
                      "(import (only (ychr ground-types shapes) circle))\n"
                      "(match s [(circle c r) r])\n")
                     "circle")
                    (head-sites-of
                     (string-append
                      "(import (prefix (ychr ground-types shapes) sh:))\n"
                      "(match s [(sh:circle c r) r])\n")
                     "sh:circle")))

;; The same rule on the repo's own head: `checker/exhaust.sls:300` spells
;; `sx:p_con`, and the run's env — a schema module outside test data, so no
;; guess — links it to the constructor, its fields still binding.
(check-equal! "scheme-resolve: a real pattern head links, its fields still bind"
              (list (list "sx:p_con" 300
                          (sx-role "def:p_con"
                                   (string-append
                                    "constructor p_con(name :: symbol, module :: symbol,"
                                    " con :: symbol, args :: list(at(pat))) of type pat")))
                    (list "ps" 300 (list 'binder 300)))
              (filter (lambda (s) (and (= (car (cdr s)) 300)
                                      (or (string=? (car s) "sx:p_con")
                                          (string=? (car s) "ps"))))
                      (sites-in schemas-env "checker/exhaust.sls"
                                (read-file->string "checker/exhaust.sls"))))

;; A head nothing claims stays unresolved, and a builtin stays a gap too: a
;; head is a constructor's name, so `list` is `(chezscheme)`'s own and is not
;; asked for (D44, Q5). The builtin table is the run's, since this env is.
(check-equal! "scheme-resolve: a pattern head no import claims is unresolved"
              (list (list (list "sh:triangle" 2 'unresolved))
                    (list (list "list" 1 'unresolved)))
              (list (head-sites-of
                     (string-append
                      "(import (prefix (ychr ground-types shapes) sh:))\n"
                      "(match s [(sh:triangle a) a])\n")
                     "sh:triangle")
                    (head-sites-of "(match xs [(list a b) a])\n" "list")))

;;; The Notes (spec §7)

;; The run each of a text's Notes is drawn on, in file order: the anchor its
;; title mints, and the characters of its comment's first line the title is
;; drawn on, 0-based within the comment's text.
(define (note-runs-of text)
  (let loop ([rest (cs:resolved-definitions (resolve-text text))] [found '()])
    (cond
      [(null? rest) (reverse found)]
      [else
       (let ([def (car rest)])
         (loop (cdr rest)
               (match (cs:definition-kind def)
                 [(cs:def_note run)
                  (cons (list (cs:definition-anchor def)
                              (cs:note_run-from run) (cs:note_run-to run))
                        found)]
                 [else found])))])))

;; A block comment that starts with `Note [` is a definition, of kind note.
(check-equal! "scheme-resolve: a block comment starting Note [ is a definition"
              (list (list "def:A%20title" 'note))
              (definitions-in no-env "x/notes.sls" "#| Note [A title] |#\n"))

;; Its name is the title, and its one name site is at the comment's own
;; position: the comment is the token whose text the site stands for.
(check-equal! "scheme-resolve: a Note's title is one site at its comment"
              (list (list "#| Note [A title] |#" 1 "def:A%20title"))
              (define-sites-of "#| Note [A title] |#\n"))

;; The title joins across the comment's lines, one space between them.
(check-equal! "scheme-resolve: a Note's title joins across its comment's lines"
              (list (list "def:AST%20diags" 'note))
              (definitions-in no-env "x/notes.sls"
                              "#| Note [AST\n   diags] |#\n"))

;; The run is the part of `Note [Title]` on the comment's first line: to the
;; `]` when the first line holds it, and to that line's end when it does not.
(check-equal! "scheme-resolve: a Note's run is the part on its first line"
              (list (list "def:Title" 3 15)
                    (list "def:A%20second%20title%20over%20two%20lines" 3 23))
              (note-runs-of
               (string-append "#| Note [Title] |#\n"
                              "#| Note [A second title\n   over two lines] |#\n")))

;; A title runs over two lines and no further: a `]` in the comment's third
;; line closes no title, and the comment opens no Note (§7).
(check-equal! "scheme-resolve: a ] in the third line opens no Note"
              (list (list "def:f" 'value))
              (definitions-in no-env "x/notes.sls"
                              "#| Note [A\n   B\n   C] |#\n(define f 1)\n"))

;; Only the start of a block comment defines one: a second `Note [` in it is a
;; citation (§7, T06).
(check-equal! "scheme-resolve: a second Note [ in one comment is no definition"
              (list (list "def:First" 'note))
              (definitions-in no-env "x/notes.sls"
                              "#| Note [First] and Note [Second] |#\n"))

;; A `;;` comment is no block comment and defines nothing.
(check-equal! "scheme-resolve: a Note in a line comment is no definition"
              (list (list "def:f" 'value))
              (definitions-in no-env "x/notes.sls"
                              ";; Note [In a line comment]\n(define f 1)\n"))

;; A string holds text, not a comment: a `Note [` inside one is nothing.
(check-equal! "scheme-resolve: a Note [ inside a string is no definition"
              (list (list "def:s" 'value))
              (definitions-in no-env "x/notes.sls" "(define s \"Note [X]\")\n"))

;; The word is `Note [` and no prefix of it: `Notes [A]` opens no Note.
(check-equal! "scheme-resolve: Notes [A] is no definition"
              (list (list "def:f" 'value))
              (definitions-in no-env "x/notes.sls"
                              "#| Notes [A] and [B] are no Notes |#\n(define f 1)\n"))

;; Two Notes of one title are two definitions, and the second's anchor takes
;; the :2 a second definition of a name takes (G2).
(check-equal! "scheme-resolve: a repeated Note title gets a :2"
              (list (list "def:T" 'note) (list "def:T:2" 'note))
              (definitions-in no-env "x/notes.sls"
                              "#| Note [T] |#\n#| Note [T] |#\n"))

;; A title's characters reach the anchor as (code-explorer anchor)'s: a space
;; and a quote are %20 and %22.
(check-equal! "scheme-resolve: a Note's title is percent-encoded in its anchor"
              (list (list "def:a%20%22quote%22" 'note))
              (definitions-in no-env "x/notes.sls" "#| Note [a \"quote\"] |#\n"))

;; A Note and a define of one name share the page's count, in file order: the
;; Note is the first declaration, so the define takes the :2 (§4.4, §7).
(check-equal! "scheme-resolve: a Note and a define share the page's count"
              (list (list "def:Foo" 'note) (list "def:Foo:2" 'value))
              (definitions-in no-env "x/notes.sls"
                              "#| Note [Foo] |#\n(define Foo 2)\n"))

;; A Note is no definition for a use to land on: the define's own site and the
;; use of Foo, which goes to the define at the anchor the count gave it.
(check-equal! "scheme-resolve: a use never resolves to a Note"
              (list (list "Foo" 2 (list 'define "Foo"))
                    (list "Foo" 3 (list 'top "def:Foo:2")))
              (filter (lambda (site) (string=? (car site) "Foo"))
                      (sites-of "#| Note [Foo] |#\n(define Foo 2)\n(Foo)\n")))

;; A Note is a declaration among the definitions, in file order, in both lists
;; the resolution gives: the definitions and the name sites.
(check-equal! "scheme-resolve: a Note stands in file order among the defines"
              (list (list (list "def:A" 'value) (list "def:N" 'note)
                          (list "def:B" 'value))
                    (list (list "A" 1 "def:A")
                          (list "#| Note [N] |#" 2 "def:N")
                          (list "B" 3 "def:B")))
              (let ([text "(define A 1)\n#| Note [N] |#\n(define B 2)\n"])
                (list (definitions-in no-env "x/notes.sls" text)
                      (define-sites-of text))))

;; A file the reader gives up on has no Note either: no resolution is no
;; definitions, and the comment's start is never reached.
(check-equal! "scheme-resolve: a broken file's Note is nothing"
              'no-file
              (definitions-in no-env "x/notes.sls" "#| Note [X] |#\n(define"))

;;; The invariants, over every tracked Scheme file

;; Are the sites in (line, col) order, with no two at one position but two
;; name sites of different names (spec §5.3, D35)? A record mints three names
;; at the one token it writes them at, a body's record three binders, so a
;; tie there is expected; two sites of one name at one position are one name
;; drawn twice, and the resolver stops the run on those.
(define (ordered? sites)
  (let loop ([rest sites])
    (cond
      [(or (null? rest) (null? (cdr rest))) #t]
      [else
       (let ([ta (cs:occurrence-token (car rest))]
             [tb (cs:occurrence-token (car (cdr rest)))])
         (and (or (< (cs:token-line ta) (cs:token-line tb))
                  (and (= (cs:token-line ta) (cs:token-line tb))
                       (or (< (cs:token-col ta) (cs:token-col tb))
                           (and (run-site? (car rest))
                                (run-site? (car (cdr rest))))
                           (and (name-site? (car rest))
                                (name-site? (car (cdr rest)))
                                (not (string=? (site-name (car rest))
                                               (site-name (car (cdr rest)))))))))
              (loop (cdr rest))))])))

;; Does this site stand for a run of its token's text (§4.3, §7)? A Note's title
;; and a citation's word do, and the engine draws several runs at one position
;; in order, which is the one pair `in-order` allows there.
(define (run-site? site)
  (some? (role-run (cs:occurrence-role site))))

;; The name a site gives the token it stands on.
(define (site-name site)
  (match (cs:occurrence-role site)
    [(cs:definition_name def) (cs:definition-name def)]
    [(cs:binder b) (cs:binding-name b)]
    [else (cs:token-text (cs:occurrence-token site))]))

;; Is this site the name at a definition, or the name at a binder?
(define (name-site? site)
  (match (cs:occurrence-role site)
    [(cs:definition_name _) #t]
    [(cs:binder _) #t]
    [else #f]))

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

;; Does a file's resolution hold both invariants? It takes the resolution the
;; corpus pass has already made: a second one would cost the pass twice the
;; work, and a file that raises would raise out of the check instead of being
;; named by it (D41).
(define (invariants-hold? r)
  (and (ordered? (cs:resolved-occurrences r))
       (definitions-named? (cs:resolved-definitions r)
                           (cs:resolved-occurrences r))))

;; Does the file at path hold both invariants? Resolving it here, for the one
;; check that names its files.
(define (file-invariants-hold? path)
  (let ([r (resolve-real path)])
    (if r (invariants-hold? r) #f)))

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

;; The index over every tracked path, which is what the generator builds
;; (spec §10), and the env of its finished interfaces: the checks below are
;; then the generator's answer, not a hand-made one. One build for the file.
;; Its one gap is the schema pass: the generator also calls
;; `index-add-schema-modules!` (code-explorer main), and this env does not, so
;; no head here can be `generated` and `sx:p_con` below stays a gap (D44).
(define real-index (build-index "." (tracked-paths)))
(define real-env (index-env real-index))

;; The resolution of a file of the repo, against the real env.
(define (resolve-real path)
  (resolve-file real-env path (read-scheme (read-file->string path))))

;; Is a role an imported definition, an outside name, or neither?
(define (imported-role? role)
  (match role
    [(cs:imported _ _ _) #t]
    [else #f]))

(define (external-role? role)
  (match role
    [(cs:external _) #t]
    [else #f]))

(define (unresolved-role? role)
  (match role
    [(cs:unresolved) #t]
    [else #f]))

;; Is a definition one the export list minted for a name the file does not
;; define? T06 turns the record, condition and syntax names into real
;; definitions, and this count collapses then.
(define (def-export? def)
  (match (cs:definition-kind def)
    [(cs:def_export) #t]
    [else #f]))

;; One file of the corpus, resolved — or 'raised for a file the resolver
;; itself raises on. A raise is a bug in the resolver, not a broken file the
;; reader gave up on (§5.3), and the run that meets one has to name the file:
;; a pass that stops at the first raise names nothing, which is how a tracked
;; spike crashed this test instead of failing it (D14, D41).
(define (resolve-real-or-raise path)
  (guard (c [else 'raised])
    (resolve-real path)))

;; What every tracked Scheme file resolves to, with the real env, in one pass
;; (spec §5.3, §12): the counts, whether both invariants hold, the def_exports,
;; and the files the resolver raised on. A file the reader gives up on has no
;; resolution, and is counted apart. The library refuses two sites at one
;; position, so a name emitted twice fails this run instead of hiding behind a
;; dedup.
(define corpus
  (let ([paths (filter scheme-path? (tracked-paths))])
    (let loop ([rest paths] [resolved 0] [sites 0] [broken 0] [imported 0]
               [external 0] [unresolved 0] [exports 0] [export-files 0] [ok? #t]
               [raised '()])
      (cond
        [(null? rest)
         (printf (string-append
                  "scheme-resolve: ~a tracked Scheme files, ~a resolved,"
                  " ~a broken, ~a raised, ~a sites, ~a imported, ~a external,"
                  " ~a unresolved\n")
                 (length paths) resolved broken (length raised) sites imported
                 external unresolved)
         (list ok? resolved sites imported external exports export-files raised)]
        [else
         (let ([r (resolve-real-or-raise (car rest))])
           (cond
             [(eq? r 'raised) (loop (cdr rest) resolved sites broken imported
                                    external unresolved exports export-files ok?
                                    (cons (car rest) raised))]
             [(not r) (loop (cdr rest) resolved sites (+ broken 1) imported
                            external unresolved exports export-files ok? raised)]
             [else
              (let* ([sites* (cs:resolved-occurrences r)]
                     [roles (map cs:occurrence-role sites*)]
                     [defs (filter def-export? (cs:resolved-definitions r))]
                     [imported-roles (filter imported-role? roles)]
                     [external-roles (filter external-role? roles)]
                     [unresolved-roles (filter unresolved-role? roles)])
                (loop (cdr rest)
                      (+ resolved 1)
                      (+ sites (length sites*))
                      broken
                      (+ imported (length imported-roles))
                      (+ external (length external-roles))
                      (+ unresolved (length unresolved-roles))
                      (+ exports (length defs))
                      (if (null? defs) export-files (+ export-files 1))
                      (and ok? (invariants-hold? r))
                      raised))]))]))))

;; A file that resolved to nothing would hold both invariants for free, so the
;; counts are checked too, as floors: a stage of VHC that adds a definition or a
;; use to lower.sls moves them.
(check-equal! "scheme-resolve: lower.sls has hundreds of definitions and its sites"
              (list #t #t)
              (let ([r (resolve-path "vhc/backend/lower.sls")])
                (list (> (length (cs:resolved-definitions r)) 180)
                      (> (length (cs:resolved-occurrences r)) 4000))))

;; Both invariants hold over every file with the real env, and the names the
;; imports decide are there: a use that is neither local nor top is the
;; library's definition or an outside name, not an unresolved one (§5.4).
(check-equal! "scheme-resolve: the corpus holds, with its imports resolved"
              (list #t #t #t)
              (list (list-ref corpus 0)
                    (> (list-ref corpus 3) 10000)
                    (> (list-ref corpus 4) 38000)))

;; No tracked Scheme file makes the resolver raise: the corpus pass names each
;; one instead of stopping at the first, so a crash is a failure with a path in
;; it (D41). A file whose first form is not its library, or whose first line is
;; a script's `#!`, used to raise here and took the whole pass with it.
(check-equal! "scheme-resolve: no tracked Scheme file raises"
              '() (list-ref corpus 7))

;; The def_exports the export lists mint, over the corpus (spec §5.4): T06
;; takes the record, condition and syntax names over as definitions, so what
;; is left is a re-export, and the count fell from 707 in 34 files to four
;; files' worth. Nearly all of it is vhc/runtime.sls's export list, whose
;; length is VHC's own and grows with it: the floor is the pin, and the four
;; files are. A staged tree counts the same way: this test reads git
;; ls-files, and an untracked file is no file (T05's own fixture moved it
;; once). What a def_export is, is pinned below, where the fact is small and
;; cannot move.
(check-equal! "scheme-resolve: the corpus's def_exports are re-exports now"
              (list #t 4)
              (list (> (list-ref corpus 5) 500) (list-ref corpus 6)))

;; An export list's name the file does not define is one def_export, anchored
;; in the export list and not at a definition that isn't there; the name it
;; does define is that define (spec §5.4, D34).
(check-equal! "scheme-resolve: a fixture's one def_export"
              (list (list "exp:missing" 'export) (list "def:twice" 'value))
              (map definition-view
                   (cs:resolved-definitions
                    (resolve-path
                     "code-explorer/tests/fixtures/tree/nested/base.sls"))))

(check! "scheme-resolve: forms.sls and base.ss hold the invariants"
        (and (file-invariants-hold? "tests/checker/pass/forms.sls")
             (file-invariants-hold? "spikes/feasibility/ss/base.ss")))

;; A real verbatim name: the bars and the colon are encoded, and G2 keeps $.
(check-equal! "scheme-resolve: base.ss's verbatim name keeps $ and encodes | and :"
              (list "def:%7Cbase%3AGHC.Internal.List.$wlenAcc%7C")
              (let ([r (resolve-text
                        (read-file->string "spikes/feasibility/ss/base.ss"))])
               (list (cs:definition-anchor (car (cs:resolved-definitions r))))))

;;; The same three files, by rule and by line

;; Does token a stand before token b in the file: an earlier line, or the same
;; line and an earlier column? A `let` binds and uses a name on one line.
(define (token-before? a b)
  (or (< (cs:token-line a) (cs:token-line b))
      (and (= (cs:token-line a) (cs:token-line b))
           (< (cs:token-col a) (cs:token-col b)))))

;; Every local use of a real file, as the checks want it: whether the file has
;; enough of them, and whether each of them reaches a binder written before it
;; (§5.3). A file that resolved to nothing would hold the rule for free.
(define (locals-bind-before path floor)
  (let ([r (resolve-path path)])
    (let loop ([rest (cs:resolved-occurrences r)] [seen 0] [ok? #t])
      (cond
        [(null? rest) (list (>= seen floor) ok?)]
        [else
         (let ([occ (car rest)])
           (match (cs:occurrence-role occ)
             [(cs:local b)
              (loop (cdr rest) (+ seen 1)
                    (and ok? (token-before? (cs:binding-token b)
                                            (cs:occurrence-token occ))))]
             [else (loop (cdr rest) seen ok?)]))]))))

;; lower.sls's local uses, all of them, beside the few the fixtures above hold.
;; VHC's file moves with every stage of the backend, so where they stand is the
;; file's answer and not a plan's: X1's T03 named three of them by line. The
;; floor keeps the case at scale.
(check-equal! "scheme-resolve: lower.sls's local uses reach a binder before them"
              (list #t #t)
              (locals-bind-before "vhc/backend/lower.sls" 500))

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

;;; Imports over the real tree

;; The role of the first site of name on line in a file of the repo, against
;; the real env: what the generator's page pass would write.
(define (real-role path name line)
  (let ([r (resolve-real path)])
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

;; `tests/unit/data/ast/imports.sls` is the acceptance list in 14 lines: every
;; set and every origin, each with one use (spec §5.4). A prefixed library a
;; `rename` set also touches is still that library's name.
(check-equal! "scheme-resolve: a prefixed import's use is the library's definition"
              (list 'imported (list "vhc" "std") "vhc/std.sls" "def:pair")
              (real-role "tests/unit/data/ast/imports.sls" "s:pair" 12))

;; A `rename` set's new name is the library's, and the library has no file: it
;; is an outside name (§4.7).
(check-equal! "scheme-resolve: a renamed name of a library with no file is outside"
              (list 'external (list "chezscheme"))
              (real-role "tests/unit/data/ast/imports.sls" "tail" 12))

(check-equal! "scheme-resolve: an only set's use is an outside name"
              (list 'external (list "rnrs"))
              (real-role "tests/unit/data/ast/imports.sls" "car" 12))

;; `(ychr ground-types shapes)` is the generated library of a YCHR module, and
;; no file of the repo stands for it (§6.4).
(check-equal! "scheme-resolve: a generated library's name is outside"
              (list 'external (list "ychr" "ground-types" "shapes"))
              (real-role "tests/unit/data/ast/imports.sls" "sh:dot" 12))

(check-equal! "scheme-resolve: an only set's use picks its library's definition"
              (list 'imported (list "checker" "keywords") "checker/keywords.sls"
                    "def:runtime-keywords")
              (real-role "tests/unit/data/ast/imports.sls" "runtime-keywords" 14))

(check-equal! "scheme-resolve: an except set leaves the base library's names"
              (list 'external (list "rnrs"))
              (real-role "tests/unit/data/ast/imports.sls" "display" 14))

;; The set names of the same file are uses too (§5.4): `(only (rnrs) define
;; car display)` names three of a library with no file.
(check-equal! "scheme-resolve: imports.sls's only set names are (rnrs)'s"
              (list (list 'external (list "rnrs"))
                    (list 'external (list "rnrs"))
                    (list 'external (list "rnrs")))
              (list (real-role "tests/unit/data/ast/imports.sls" "define" 4)
                    (real-role "tests/unit/data/ast/imports.sls" "car" 4)
                    (real-role "tests/unit/data/ast/imports.sls" "display" 4)))

;; An `except` set's name is the library's as well, and a rename pair nested
;; in an `only` names the library the `only` wraps: both of its names are
;; `(chezscheme)`'s.
(check-equal! "scheme-resolve: imports.sls's set names are the library's"
              (list (list 'external (list "rnrs" "lists"))
                    (list 'external (list "chezscheme"))
                    (list 'external (list "chezscheme")))
              (list (real-role "tests/unit/data/ast/imports.sls" "assq" 5)
                    (real-role "tests/unit/data/ast/imports.sls" "cdr" 7)
                    (real-role "tests/unit/data/ast/imports.sls" "tail" 7)))

;; A library with a file: the set's name reaches the definition, as the file's
;; own use of it does (the last line).
(check-equal! "scheme-resolve: imports.sls's only set name is a definition"
              (list 'imported (list "checker" "keywords") "checker/keywords.sls"
                    "def:runtime-keywords")
              (real-role "tests/unit/data/ast/imports.sls" "runtime-keywords" 9))

;; Is the anchor one a definition has, or one an export list minted for a name
;; the file does not define? Both stand on the element the anchor names.
(define (definition-anchor? anchor)
  (and (>= (string-length anchor) 4)
       (or (string=? (substring anchor 0 4) "def:")
           (string=? (substring anchor 0 4) "exp:"))))

;; Every name lower.sls takes from another library reaches a file of the repo
;; and an anchor in it (§5.4). Which names they are is the backend's business,
;; so all of them are asked, with a floor for the case at scale.
(define (imported-cases path floor)
  (let* ([roles (map cs:occurrence-role
                     (cs:resolved-occurrences (resolve-real path)))]
         [imported (filter imported-role? roles)])
    (list (>= (length imported) floor)
          (for-all (lambda (role)
                     (match role
                       [(cs:imported library file anchor)
                        (and (index-interface real-index file)
                             (definition-anchor? anchor))]))
                   imported))))

(check-equal! "scheme-resolve: lower.sls's imported uses reach a file and an anchor"
              (list #t #t)
              (imported-cases "vhc/backend/lower.sls" 100))

;; A program's second `(import ...)` forms: explore.ss imports `(chezscheme)`
;; at line 15 and `(code-explorer main)` at 19, so `main` at 21 is the
;; library's (§5.2).
(check-equal! "scheme-resolve: explore.ss's main is (code-explorer main)'s"
              (list 'imported (list "code-explorer" "main") "code-explorer/main.sls"
                    "def:main")
              (real-role "code-explorer/bin/explore.ss" "main" 21))

;; A use of a re-export reaches the file the anchor is in, not the library the
;; import names: `(vhc runtime exception)` exports `haskell-exception?` without
;; defining it, so one step stops there and the anchor exists (§5.4).
(check-equal! "scheme-resolve: a re-export's use stops where its anchor is"
              (list 'imported (list "vhc" "runtime" "exception")
                    "vhc/runtime/exception.sls" "def:haskell-exception?")
              (real-role "tests/checker/pass/runtime-exception.sls" "haskell-exception?"
                         13))

;;; The index, over the real tree

;; The interface the index keeps of a real file: its header's library name, and
;; its exports, each anchored at a definition of the file that has one (§5.2,
;; §5.4). Which names lower.sls exports is the backend's business; that its
;; header names the library and that every export reaches an anchor is not.
(check-equal! "scheme-resolve: the index's interface of lower.sls"
              (list (list "vhc" "backend" "lower") #t #t)
              (let ([iface (index-interface real-index "vhc/backend/lower.sls")])
                (list (cs:library_name-parts (cs:interface-library iface))
                      (> (length (cs:interface-exports iface)) 1)
                      (for-all (lambda (e)
                                 (and (if (index-interface
                                           real-index (cs:export-path e))
                                          #t #f)
                                      (definition-anchor? (cs:export-anchor e))))
                               (cs:interface-exports iface)))))

;; The exports of the interface of path, in header order.
(define (real-exports path)
  (cs:interface-exports (index-interface real-index path)))

;; Is the anchor one the export list minted (its own file's) rather than a
;; definition's?
(define (export-anchor? anchor)
  (and (>= (string-length anchor) 4) (string=? (substring anchor 0 4) "exp:")))

;; vhc/runtime.sls is the one-step rule at scale: its export list is hundreds
;; of names and not one of them defined in the file, so every one points
;; elsewhere (T04a's chase, §5.4). How many hundreds is VHC's business, so the
;; floor is the pin and the zero is the rule: no export of the file is
;; anchored in its own export list.
(check-equal! "scheme-resolve: runtime.sls's exports are all followed"
              (list #t 0)
              (let ([exports (real-exports "vhc/runtime.sls")])
                (list (> (length exports) 500)
                      (length (filter (lambda (e)
                                        (and (string=? (cs:export-path e)
                                                       "vhc/runtime.sls")
                                             (export-anchor? (cs:export-anchor e))))
                                      exports)))))

;; One of them, by name: the library that exports it without defining it.
(check-equal! "scheme-resolve: runtime.sls's haskell-exception? goes one step"
              (list "vhc/runtime/exception.sls" "def:haskell-exception?")
              (let loop ([rest (real-exports "vhc/runtime.sls")])
                (cond
                  [(null? rest) 'none]
                  [(string=? (cs:export-name (car rest)) "haskell-exception?")
                   (list (cs:export-path (car rest)) (cs:export-anchor (car rest)))]
                  [else (loop (cdr rest))])))

;; The exports of the interface of path that point at another file: how many
;; there are, how many reached a definition's anchor, and how many an export
;; list's own (spec §5.4).
(define (chase-split path)
  (let* ([iface (index-interface real-index path)]
         [away (if iface
                   (filter (lambda (e) (not (string=? (cs:export-path e) path)))
                           (cs:interface-exports iface))
                   '())]
         [exps (filter (lambda (e) (export-anchor? (cs:export-anchor e))) away)])
    (list (length away) (- (length away) (length exps)) (length exps))))

;; The whole chase over the corpus: the exports that left their own file, split
;; by the anchor they reached, and whether their number is that export list's
;; length. The rule is the two facts that cannot move — every one of them
;; reached a definition's anchor, and none a second export list (§5.4) — and
;; the floor is what keeps it "at scale"; the total itself is VHC's to move.
(check-equal! "scheme-resolve: the chase takes the corpus's exports one step"
              (list #t 0 #t)
              (let loop ([rest (filter scheme-path? (tracked-paths))]
                         [moved 0] [defs 0] [exps 0])
                (cond
                  [(null? rest)
                   (list (and (> moved 500) (= moved defs))
                         exps
                         (= moved (length (real-exports "vhc/runtime.sls"))))]
                  [else
                   (let ([split (chase-split (car rest))])
                     (loop (cdr rest)
                           (+ moved (list-ref split 0))
                           (+ defs (list-ref split 1))
                           (+ exps (list-ref split 2))))])))

;;; What the references pages are built from (spec §8, §10 step 2)

;; One use as the checks compare it: the file its definition is in, the anchor
;; that definition is written at, the line the use is on, that line's text and
;; whether the link is a guess.
(define (use-view u)
  (list (cx:use-definition_path u) (cx:use-anchor u) (cx:use-line u)
        (cx:use-text u) (cx:use-guess u)))

;; What one file's page pass gives the references pages: its own path, and its
;; uses in site order.
(define (uses-view fu)
  (list (cx:file_uses-path fu) (map use-view (cx:file_uses-uses fu))))

;; The record one text at path gives, resolved against env, or 'no-file for a
;; text the reader gives up on.
(define (uses-in env path text)
  (let ([r (resolve-file env path (read-scheme text))])
    (if r (uses-view (file-uses path (split-lines text) r)) 'no-file)))

;; A text with four names a use could be: one of a definition of the file, one
;; of an imported name, one a schema generates (§5.5), and one of a local
;; binder — which is the one §8 leaves out.
(define uses-text
  (string-append "(import (vhc std))\n"
                 "(import (prefix (ychr ground-types shapes) sh:))\n"
                 "(define f 1)\n"
                 "(f)\n"
                 "(some? 1)\n"
                 "(sh:make-point 1 2)\n"
                 "(let ([y 1]) y)\n"))

;; The four names above, for the check that they are sites at all.
(define uses-names (list "f" "some?" "sh:make-point" "y"))

;; The word a site's role goes by, without its line or its fields: `define` at
;; the name's own token, `top`, `imported`, `generated`, `binder`, `local`.
(define (role-word site)
  (let ([view (car (cdr (cdr site)))])
    (if (pair? view) (car view) view)))

(check-equal! "scheme-resolve: what a use is, as the references pages' data"
              (list "x/fixture.ss"
                    (list (list "x/fixture.ss" "def:f" 4 "(f)" #f)
                          (list "vhc/std.sls" "def:some?" 5 "(some? 1)" #f)
                          (list "tests/unit/chr/shapes.chr" "def:point:2" 6
                                "(sh:make-point 1 2)" #t)))
              (uses-in schemas-env "x/fixture.ss" uses-text))

;; The fourth name is a site all the same, so the check above cannot pass on a
;; text that lost it.
(check-equal! "scheme-resolve: the fixture's local is a site, and no use"
              (list (list "f" 'define) (list "f" 'top) (list "some?" 'imported)
                    (list "sh:make-point" 'generated) (list "y" 'binder)
                    (list "y" 'local))
              (map (lambda (site) (list (car site) (role-word site)))
                   (filter (lambda (site)
                             (some? (memp (lambda (name) (string=? name (car site)))
                                          uses-names)))
                           (sites-in schemas-env "x/fixture.ss" uses-text))))

;; An env whose one interface exports a name it does not define: an `exp:`
;; anchor is what a use of that name lands on (§4.4).
(define exp-uses-env
  (import-env-of
   (list (cs:make-interface "x/lib.sls"
                            (some (cs:make-library_name (list "lib")))
                            (list (cs:make-export "g" "x/lib.sls" "exp:g"))
                            '()
                            '()))))

;; The record does not depend on the kind of anchor it names.
(check-equal! "scheme-resolve: an exp: anchor's use is kept"
              (list "x/fixture.ss"
                    (list (list "x/lib.sls" "exp:g" 2 "(g)" #f)))
              (uses-in exp-uses-env "x/fixture.ss" "(import (lib))\n(g)\n"))

;; Two uses on one line are two records carrying that line's text twice.
(check-equal! "scheme-resolve: two uses on one line carry that line's text twice"
              (list "x/fixture.ss"
                    (list (list "x/fixture.ss" "def:f" 2 "(f (f))" #f)
                          (list "x/fixture.ss" "def:f" 2 "(f (f))" #f)))
              (uses-in no-env "x/fixture.ss" "(define (f) 1)\n(f (f))\n"))

;; One entry as the checks compare it: the anchor its definition is written at,
;; its name, the kind it is and the line its name is on.
(define (entry-view entry)
  (list (cx:refs_entry-anchor entry) (cx:refs_entry-name entry)
        (cx:refs_entry-kind entry) (cx:refs_entry-line entry)))

;; The entries a text at path gives, resolved against env: its own path, and one
;; entry per definition, in file order.
(define (entries-in env path text)
  (let ([r (resolve-file env path (read-scheme text))])
    (if r
        (let ([fe (file-entries path r)])
          (list (cx:file_entries-path fe)
                (map entry-view (cx:file_entries-entries fe))))
        'no-file)))

;; A text with one definition of each of the four kinds a page names, and a header
;; that exports `missing`, which the file does not define: `missing` is the one name
;; with no entry (§8, D32). A record shows the other half of the rule — every
;; definition its page writes an anchor for is an entry, so the names a
;; define-record-type mints have entries of their own at its line (D35) — and a
;; condition shows the last kind, which nothing else in this file reaches.
(define entries-text
  (string-append "(library (x fixture)\n"
                 "  (export f g point missing)\n"
                 "  (import (chezscheme))\n"
                 "\n"
                 "  ;; n\n"
                 "  (define (f n) n)\n"
                 "  (define-syntax g (syntax-rules () [(g) 1]))\n"
                 "  (define-record-type point (fields x (mutable y)))\n"
                 "  (define-condition-type cond1 &condition\n"
                 "    make-cond1 cond1?\n"
                 "    (field cond1-field)))\n"))

(check-equal!
 "scheme-resolve: a file's definitions have entries, an export-list name none"
 (list "x/fixture.ss"
       (list (list "def:f" "f" cx:rk_definition 6)
             (list "def:g" "g" cx:rk_syntax 7)
             (list "def:point" "point" cx:rk_record 8)
             (list "def:make-point" "make-point" cx:rk_record 8)
             (list "def:point?" "point?" cx:rk_record 8)
             (list "def:point-x" "point-x" cx:rk_record 8)
             (list "def:point-y" "point-y" cx:rk_record 8)
             (list "def:point-y-set!" "point-y-set!" cx:rk_record 8)
             (list "def:cond1" "cond1" cx:rk_condition 9)
             (list "def:make-cond1" "make-cond1" cx:rk_condition 10)
             (list "def:cond1?" "cond1?" cx:rk_condition 10)
             (list "def:cond1-field" "cond1-field" cx:rk_condition 11)))
 (entries-in no-env "x/fixture.ss" entries-text))

;; A file whose one name is the export list's has no entry at all, and one
;; definition that nothing names is still an entry: the page lists the file,
;; not the uses (§8).
(check-equal! "scheme-resolve: a file with no definition has no entry"
              (list "x/fixture.ss" '())
              (entries-in no-env "x/fixture.ss"
                          "(library (x fixture)\n  (export missing))\n"))

;; A Note is an entry of the references page, of kind note, at the line its
;; comment starts on (§7, §8).
(check-equal! "scheme-resolve: a Note is an entry of kind note"
              (list "x/notes.sls"
                    (list (list "def:A%20title" "A title" cx:rk_note 1)))
              (entries-in no-env "x/notes.sls" "#| Note [A title] |#\n"))

;;; The citations (spec §7)
;; See Note [A citation is a use of a Note] in (ychr ground-types cx_scheme).

;; One Note of a Scheme file, as the index keeps it (§7): the title it defines,
;; the file it is in, the anchor the title is written at, and no module — a
;; Scheme file declares a library, and a `.chr` file's module is what a tooltip
;; names (§4.6, G5).
(define (note-at title path)
  (cs:make-note_ref title path (string-append "def:" title) none))

;; The env the citation checks look their titles up in (§7): `x/lib.sls` declares
;; `(lib)` and holds one Note of `Shared`; `x/twice.sls` declares `(twice)` and
;; holds two of `Twice` and one of `Only`; `x/other.sls` holds a third `Twice`,
;; so a title two files share is shared here too; and `deep/notes.sls` is a file
;; whose name lies in no directory of the citing file, which is §6.3's third
;; step's case.
(define citations-env
  (import-env-of
   (list (interface-at "x/lib.sls" '("lib") '()
                       (list (note-at "Shared" "x/lib.sls")))
         (interface-at "x/twice.sls" '("twice") '()
                       (list (note-at "Twice" "x/twice.sls")
                             (note-at "Twice" "x/twice.sls")
                             (note-at "Only" "x/twice.sls")))
         (interface-at "x/other.sls" '("other") '()
                       (list (note-at "Twice" "x/other.sls")))
         (interface-at "deep/notes.sls" '("deep" "notes") '()
                       (list (note-at "Far" "deep/notes.sls"))))))

;; A comment's `Note [Title]` is one site at the comment, and with nothing to look
;; the title up in it is a miss: the report's third list, and no link (§4.7, §7).
(check-equal! "scheme-resolve: a citation with no env is a miss"
              (list (list ";; Note [Nowhere]" 1
                          (list 'note-miss "Nowhere" (list 0 3 17))))
              (sites-of ";; Note [Nowhere]\n"))

;; A title over two `;;` lines is one title, and its run is the first line's part
;; of the word: a link holds one text (§7).
(check-equal! "scheme-resolve: a citation's title joins across a ;; pair"
              (list (list ";;  Note [A long" 1
                          (list 'note-miss "A long title" (list 0 4 16))))
              (sites-of ";;  Note [A long\n;; title]\n"))

;; A Note's own word is no citation of itself: the comment's scan starts past the
;; title it defines (§7).
(check-equal! "scheme-resolve: a Note's own word is no citation"
              (list (list "#| Note [Own] |#" 1 (list 'define "Own")))
              (sites-of "#| Note [Own] |#\n"))

;; A citation of the file's own Note links to the anchor the Note is written at,
;; and its role names no library: the file is this one (§7).
(check-equal! "scheme-resolve: a citation of the file's own Note is a link"
              (list (list "#| Note [Own] |#" 1 (list 'define "Own"))
                    (list ";; Note [Own]" 2
                          (list 'note-link "x/fixture.ss" "def:Own" #f #f #f
                                (list 0 3 13))))
              (sites-of "#| Note [Own] |#\n;; Note [Own]\n"))

;; An `in (lib)` names the file to look the title up in, and the role carries the
;; library that file declares: the tooltip's words (§4.6, §7).
(check-equal! "scheme-resolve: a citation of a Note in (lib) is a link"
              (list (list ";; Note [Shared] in (lib)" 1
                          (list 'note-link "x/lib.sls" "def:Shared" '("lib") #f #f
                                (list 0 3 16))))
              (sites-in citations-env "x/fixture.ss" ";; Note [Shared] in (lib)\n"))

;; A file name after `in` names the file the same way, and the `in` and the name
;; are outside the run: the link's text is `Note [Shared]` (§8 item 4).
(check-equal! "scheme-resolve: a citation of a Note in a file name is a link"
              (list (list ";; Note [Shared] in lib.sls" 1
                          (list 'note-link "x/lib.sls" "def:Shared" '("lib") #f #f
                                (list 0 3 16))))
              (sites-in citations-env "x/fixture.ss"
                        ";; Note [Shared] in lib.sls\n"))

;; A title the named library's file has not got is no link: the citation is plain
;; in its comment and one row of the report (§7, §8 item 5).
(check-equal! "scheme-resolve: a title the named library has not got is a miss"
              (list (list ";; Note [Nope] in (lib)" 1
                          (list 'note-miss "Nope" (list 0 3 14))))
              (sites-in citations-env "x/fixture.ss" ";; Note [Nope] in (lib)\n"))

;; A target library the repo has no file for answers with nothing either (§4.7).
(check-equal! "scheme-resolve: a target the repo has no file for is a miss"
              (list (list ";; Note [Shared] in (nowhere)" 1
                          (list 'note-miss "Shared" (list 0 3 16))))
              (sites-in citations-env "x/fixture.ss"
                        ";; Note [Shared] in (nowhere)\n"))

;; With no `in`, the whole repo's table answers: one Note of that title is a
;; guess — a link whose role says so — and the role names the library the Note's
;; file declares (§7, D32).
(check-equal! "scheme-resolve: a title elsewhere with no in is a guess"
              (list (list ";; Note [Only]" 1
                          (list 'note-link "x/twice.sls" "def:Only" '("twice")
                                #f 'elsewhere (list 0 3 14))))
              (sites-in citations-env "x/fixture.ss" ";; Note [Only]\n"))

;; Two files of one title and no `in`: the resolver cannot say which the writer
;; meant, so the citation is no link and a row (§8 item 8).
(check-equal! "scheme-resolve: two files of one title make the guess a miss"
              (list (list ";; Note [Twice]" 1
                          (list 'note-miss "Twice" (list 0 3 15))))
              (sites-in citations-env "x/fixture.ss" ";; Note [Twice]\n"))

;; Two of one title inside the file an `in` names are no answer either: the file
;; holds two entries and the citation cannot say which (§7).
(check-equal! "scheme-resolve: two Notes in one file are no target"
              (list (list ";; Note [Twice] in (twice)" 1
                          (list 'note-miss "Twice" (list 0 3 15))))
              (sites-in citations-env "x/fixture.ss"
                        ";; Note [Twice] in (twice)\n"))

;; A citation's row is its own line's, with that line's text (§8).
(check-equal! "scheme-resolve: a citation's row carries its own line and text"
              (list "x/fixture.ss"
                    (list (list "x/fixture.ss" "def:Own" 2
                                ";; Note [Own] and more" #f)))
              (uses-in no-env "x/fixture.ss"
                       "#| Note [Own] |#\n;; Note [Own] and more\n"))

;; A citation is a use of its Note: the Note's entry lists the row (§7).
(check-equal! "scheme-resolve: a citation is a use of its Note"
              (list "x/fixture.ss"
                    (list (list "x/twice.sls" "def:Only" 1 ";; Note [Only]" #t)))
              (uses-in citations-env "x/fixture.ss" ";; Note [Only]\n"))

;; A run's own line is the use's line too (§7).
(check-equal! "scheme-resolve: a citation on a comment's third line"
              (list "x/fixture.ss"
                    (list (list "x/fixture.ss" "def:Own" 3 "  (Note [Own])." #f)))
              (uses-in no-env "x/fixture.ss"
                       "#| Note [Own]\n\n  (Note [Own]).\n|#\n"))

;; A word a writer quotes in backticks is prose about the rule, not a citation:
;; no site and no row, whichever side of it the backtick is (§7).
(check-equal! "scheme-resolve: a Note [ quoted in backticks is no citation"
              '()
              (sites-of (string-append ";; A `Note [X]` is prose.\n"
                                       ";; And `Note [` alone is prose too.\n")))

;; A file name wears the sentence's punctuation without being part of it: `in
;; lib.sls,` names x/lib.sls all the same (§7).
(check-equal! "scheme-resolve: a file name's punctuation is no part of it"
              (list (list ";; Note [Shared] in lib.sls, and more" 1
                          (list 'note-link "x/lib.sls" "def:Shared" '("lib") #f #f
                                (list 0 3 16))))
              (sites-in citations-env "x/fixture.ss"
                        ";; Note [Shared] in lib.sls, and more\n"))

;; A file no directory on the way holds is §6.3's third step's — the one file of
;; the repo with that name — and the link says it is a guess (D32, §7).
(check-equal! "scheme-resolve: a file found only elsewhere is a guess"
              (list (list ";; Note [Far] in notes.sls" 1
                          (list 'note-link "deep/notes.sls" "def:Far"
                                '("deep" "notes") #f 'elsewhere (list 0 3 13))))
              (sites-in citations-env "x/fixture.ss"
                        ";; Note [Far] in notes.sls\n"))

;;; The other language's Notes (spec §7, T07's crossings)

;; The env a `.chr` target is looked up in: `x/other.chr` holds one Note of
;; `Far`, and the file declares a module and no library, so a link to it names no
;; library and that module instead (§4.6, G5, §7).
(define chr-notes-env
  (let ([env (import-env-of '())])
    (add-file-notes! env "x/other.chr"
                     (list (cs:make-note_ref "Far" "x/other.chr" "def:Far"
                                             (some "other"))))
    env))

;; A `.chr` file's Note, named by its file: §6.3's three steps find the file, and
;; the run's table says which Notes it holds, so a Scheme page links another
;; language's Note as it links one of its own (§7).
(check-equal! "scheme-resolve: a citation of a .chr file's Note is a link"
              (list (list ";; Note [Far] in other.chr" 1
                          (list 'note-link "x/other.chr" "def:Far" #f "other" #f
                                (list 0 3 13))))
              (sites-in chr-notes-env "x/fixture.ss"
                        ";; Note [Far] in other.chr\n"))

;; The one Note of a title in the repo is a guess, `.chr` file or not: the
;; writer named no file, and the resolver cannot say that this one is meant (§7,
;; D32).
(check-equal! "scheme-resolve: the repo's one Note is a guess, a .chr one too"
              (list (list ";; Note [Far]" 1
                          (list 'note-link "x/other.chr" "def:Far" #f "other"
                                'elsewhere (list 0 3 13))))
              (sites-in chr-notes-env "x/fixture.ss" ";; Note [Far]\n"))

;; A `.chr` name may be qualified, and a file no step of §6.3 finds beside the
;; citing one is the third step's: the table is keyed by a file's own name, so
;; `in sub/other.chr` asks it by `other.chr` and finds the one file of that name
;; where it is (§6.3, §7).
(check-equal! "scheme-resolve: a qualified .chr name is looked up by its name"
              (list (list ";; Note [Far] in sub/other.chr" 1
                          (list 'note-link "x/other.chr" "def:Far" #f "other"
                                'elsewhere (list 0 3 13))))
              (sites-in chr-notes-env "x/fixture.ss"
                        ";; Note [Far] in sub/other.chr\n"))

;; A schema library is a library whose file is a `.chr`: `(ychr ground-types
;; M)` is the fifth name of §5.5's one shape, and the run's table says which
;; files declare M, so its Note links as a `.sls` library's does (§5.5, §7).
(define (env-of-schema-module module path notes)
  (let ([env chr-notes-env]
        [entry (cr:make-schema_module module path '()
                                      (make-hashtable string-hash string=?))])
    (hashtable-set! (cs:import_env-schemas env) module (list entry))
    (add-file-notes! env path notes)
    env))

;; The module's file is the one outside a test data directory, and then it is no
;; guess: the import names a module, whose file is a fact of the build (§5.5).
(check-equal! "scheme-resolve: a Note of a schema module's file is a link"
              (list (list ";; Note [Far] in (ychr ground-types M)" 1
                          (list 'note-link "vhc/chr/m.chr" "def:Far" #f "M" #f
                                (list 0 3 13))))
              (sites-in (env-of-schema-module "M" "vhc/chr/m.chr"
                                              (list (cs:make-note_ref
                                                     "Far" "vhc/chr/m.chr"
                                                     "def:Far" (some "M"))))
                        "x/fixture.ss"
                        ";; Note [Far] in (ychr ground-types M)\n"))

;; A module whose only file is under a test directory is a guess for the citing
;; file, as every such `.chr` file is (§6.3's third step, §4.4).
(check-equal! "scheme-resolve: a schema module's test file is a guess"
              (list (list ";; Note [Far] in (ychr ground-types M)" 1
                          (list 'note-link "tests/unit/chr/m.chr" "def:Far" #f "M"
                                'elsewhere (list 0 3 13))))
              (sites-in (env-of-schema-module
                         "M" "tests/unit/chr/m.chr"
                         (list (cs:make-note_ref "Far" "tests/unit/chr/m.chr"
                                                 "def:Far" (some "M"))))
                        "x/fixture.ss"
                        ";; Note [Far] in (ychr ground-types M)\n"))

;; An `in` is exclusive: a title this file defines too is the target's file's,
;; since the `in` says where the Note is (§7).
(check-equal! "scheme-resolve: an in is exclusive of this file's Note"
              (list (list "#| Note [Shared] |#" 1 (list 'define "Shared"))
                    (list ";; Note [Shared] in (lib)" 2
                          (list 'note-link "x/lib.sls" "def:Shared" '("lib") #f #f
                                (list 0 3 16))))
              (sites-in citations-env "x/fixture.ss"
                        (string-append "#| Note [Shared] |#\n"
                                       ";; Note [Shared] in (lib)\n")))

;; A `Note [` with no `]` in its title's two lines is nothing: no site and no row
;; (§8 item 7).
(check-equal! "scheme-resolve: a Note [ with no title is nothing"
              '()
              (sites-of ";; Note [\n"))

;; Nor is a title whose `]` is on the third line: two lines is as far as a title
;; reaches, for a citation as for a Note (§7).
(check-equal! "scheme-resolve: a title closed on the third line is nothing"
              '()
              (sites-of "#| See\nNote [A\nB\nC] |#\n"))

;; A `Note [` inside a string is text: no comment, so no citation (§5.1).
(check-equal! "scheme-resolve: a Note [ in a string is no citation"
              (list (list "define" 1 'keyword) (list "s" 1 (list 'define "s")))
              (sites-of "(define s \"Note [X]\")\n"))

;; The `in` target's group may span the window's two lines, as the title may
;; (§7): the second line's `)` closes it.
(check-equal! "scheme-resolve: an in (lib) may span the line break"
              (list (list ";; Note [Shared] in (lib" 1
                          (list 'note-link "x/lib.sls" "def:Shared" '("lib") #f #f
                                (list 0 3 16))))
              (sites-in citations-env "x/fixture.ss"
                        ";; Note [Shared] in (lib\n;; )\n"))

;; `Notes [A] and [B]` cites two Notes: two sites at the one comment, the first's
;; run the word's and the second's the `[` of the second title (§8 item 9).
(check-equal! "scheme-resolve: Notes [A] and [B] cites both"
              (list (list "#| Note [Own] |#" 1 (list 'define "Own"))
                    (list ";; Notes [Own] and [Also]" 2
                          (list 'note-link "x/fixture.ss" "def:Own" #f #f #f
                                (list 0 3 14)))
                    (list ";; Notes [Own] and [Also]" 2
                          (list 'note-miss "Also" (list 0 19 25))))
              (sites-of (string-append "#| Note [Own] |#\n"
                                       ";; Notes [Own] and [Also]\n")))
