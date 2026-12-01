;;; The Scheme resolver, T03's part: a file's top-level definitions and,
;;; for every name site in it, what that site is (spec §5.3). It works from
;;; the text alone (the resolver is shallow, §5) and never runs the
;;; Scheme-checker (D3).
;;;
;;; Two passes. The first collects the top-level definitions in file order
;;; with their anchors (§4.4). The second walks the forms with the bindings
;;; in scope and records one site per name; the two passes meet on name
;;; tokens, and nothing here compares a token of one read with a token of
;;; another: the renderer reads the file again (§5.1, D12).
;;;
;;; A file the reader could not read has no resolution, not an empty one:
;;; `none` is the difference between a broken file and a file with no
;;; definitions.
(library (code-explorer scheme-resolve)
  (export resolve-file toplevel-forms)
  (import (chezscheme) (vhc std) (vhc match)
          (prefix (ychr ground-types cx_scheme) cs:))

  #| Note [What the top level is]

  A library is read from its body: the `library` form, the library name,
  the `export` and the `import` groups that follow it, and then the forms.
  A program (an `.ss` file, or a `bin/` launcher) has no header, so its
  forms are the body; an `import` form that comes later in the body is
  T04's business and holds no expression here.

  A `begin` at the top level is no splice: the dialect rejects a
  definition inside one (docs/checker.md, "The closed subset"), so
  `(begin (define a 1))` mints no definition and `a` is unresolved.

  A `#;` is a token to the reader (§5.1), so Scheme's meaning of it is
  ours: the datum after it is no form of the file. One pre-pass drops it
  in every item list, so it means the same at the top level, in a body
  and in an argument list.
  |#

  #| Note [Keywords come from the checker's subset]

  §5.3 says a form head is a keyword "only when no local or top-level
  definition of the file has that name", which presupposes a known set of
  forms, and never lists it. The set below is a copy of docs/checker.md's
  "What it checks": the closed subset, the forms the checker rejects and
  unchecked files use, and the import-spec words of §5.4.

  A copy ages: a form added to the dialect is a call until someone adds
  it here, so its head becomes a use and its parts resolve wrongly. That
  is the cost of not being the checker, and T06 and T07 report it.
  |#

  ;;; Forms

  ;; The items of a group, or none for a form that isn't one.
  (define (group-items form)
    (match form
      [(cs:group _ items _) items]
      [else '()]))

  ;; Is form a group whose head is the atom str?
  (define (head-named? form str)
    (let ([items (group-items form)])
      (and (pair? items) (atom-named? (car items) str))))

  ;; Is form the atom str?
  (define (atom-named? form str)
    (match form
      [(cs:atom tok) (string=? (cs:token-text tok) str)]
      [else #f]))

  ;; Is the token a name? A number, a string, a char, a mark such as #' and
  ;; the dot are not: nothing binds them and nothing refers to them.
  (define (identifier-token? tok)
    (match (cs:token-kind tok)
      [(cs:identifier) #t]
      [else #f]))

  ;; Is form the `#;` token?
  (define (datum-comment? form)
    (atom-named? form "#;"))

  ;; Is form a `define`? The three shapes and the head that isn't a name
  ;; are all defines; what they bind is define-name-token's answer.
  (define (define-form? form)
    (head-named? form "define"))

  ;; The token of a form that is an atom, or none.
  (define (atom-token form)
    (match form
      [(cs:atom tok) (some tok)]
      [else none]))

  ;;; The top level

  ;; The forms of a file's body (spec §5.3): the `#;`s dropped, and a
  ;; leading library's header dropped with them, so that the first form is a
  ;; definition or an expression, never the header. T04 reads the header;
  ;; T03 only needs to know where the body starts. A library is usually the
  ;; whole file, but not always: a program may open with one and go on, and
  ;; its later forms are read like any top level (spikes/chez-pin/micro.ss).
  (define (toplevel-forms forms)
    (let ([forms (without-datum-comments forms)])
      (if (and (pair? forms) (head-named? (car forms) "library"))
          (append (skip-library-header (group-items (car forms))) (cdr forms))
          forms)))

  ;; The body of a `(library name (export ...) (import ...) body ...)`
  ;; group: the `library` atom and the name go, then the header groups.
  (define (skip-library-header items)
    (let* ([after-library (if (pair? items) (cdr items) '())]
           [after-name (if (pair? after-library) (cdr after-library) '())])
      (let loop ([rest after-name])
        (cond
          [(null? rest) '()]
          [(or (head-named? (car rest) "export")
               (head-named? (car rest) "import"))
           (loop (cdr rest))]
          [else rest]))))

  ;; The forms of a text with every `#;` and the form after it gone: one
  ;; pre-pass over the tree, so a `#;` means the same everywhere.
  (define (without-datum-comments forms)
    (let loop ([rest forms] [kept '()])
      (cond
        [(null? rest) (reverse kept)]
        [(datum-comment? (car rest))
         (loop (if (null? (cdr rest)) '() (cdr (cdr rest))) kept)]
        [else (loop (cdr rest) (cons (drop-datum-comments (car rest)) kept))])))

  ;; One form with the `#;`s inside it gone.
  (define (drop-datum-comments form)
    (match form
      [(cs:atom _) form]
      [(cs:group open items close)
       (cs:make-group open (without-datum-comments items) close)]
      [(cs:quoted mark inner) (cs:make-quoted mark (drop-datum-comments inner))]))

  ;;; Anchors

  ;; Is ch kept as it is in an anchor (G2)? The safe set is A-Z a-z 0-9 and
  ;; ! $ % & * + - . / < = > ? @ ^ _ ~, but % is encoded anyway: G2 keeps
  ;; it, and then a name that holds `%3A` would give the anchor of a name
  ;; that holds `:`. Encoding it too makes the mapping injective, and D32
  ;; records the change.
  (define (anchor-char? ch)
    (or (and (char>=? ch #\a) (char<=? ch #\z))
        (and (char>=? ch #\A) (char<=? ch #\Z))
        (and (char>=? ch #\0) (char<=? ch #\9))
        (some? (memv ch (list #\! #\$ #\& #\* #\+ #\- #\. #\/ #\< #\= #\>
                              #\? #\@ #\^ #\_ #\~)))))

  ;; The anchor of a definition's name (spec §4.4, G2): `def:` and the name
  ;; with every unsafe character as %HH, upper case, one %HH per UTF-8 byte.
  (define (def-anchor name)
    (string-append "def:" (encode-name name)))

  ;; The name as an anchor holds it: every unsafe character encoded.
  (define (encode-name name)
    (let-values ([(port done) (open-string-output-port)])
      (let ([len (string-length name)])
        (let loop ([i 0])
          (unless (= i len)
            (let ([ch (string-ref name i)])
              (if (anchor-char? ch)
                  (put-string port (string ch))
                  (encode-char port ch)))
            (loop (+ i 1)))))
      (done)))

  ;; One character, as %HH per byte of its UTF-8 encoding, to port.
  (define (encode-char port ch)
    (let ([bytes (string->utf8 (string ch))])
      (let ([len (bytevector-length bytes)])
        (let loop ([i 0])
          (unless (= i len)
            (put-string port "%")
            (put-string port (hex-byte (bytevector-u8-ref bytes i)))
            (loop (+ i 1)))))))

  ;; One byte as two upper-case hex digits.
  (define (hex-byte byte)
    (string (hex-digit (quotient byte 16)) (hex-digit (remainder byte 16))))

  ;; The digit of a value below 16.
  (define (hex-digit n)
    (if (< n 10)
        (integer->char (+ (char->integer #\0) n))
        (integer->char (+ (char->integer #\A) (- n 10)))))

  ;;; Pass 1: the definitions

  ;; The token of the name a define binds, or none (spec §5.3). The three
  ;; shapes are one: `(define x v)`, `(define (f a) body ...)` and
  ;; `(define f (lambda (a) ...))`. A head that isn't a name, as in
  ;; `(define ((f a) b) ...)`, binds nothing: there is no tracked one.
  (define (define-name-token form)
    (let ([items (group-items form)])
      (if (and (define-form? form) (pair? (cdr items)))
          (name-in (car (cdr items)))
          none)))

  ;; The name token of a define's second item: the name itself, or the head
  ;; of a signature list.
  (define (name-in form)
    (match form
      [(cs:atom tok) (if (identifier-token? tok) (some tok) none)]
      [(cs:group _ items _)
       (if (pair? items)
           (match (car items)
             [(cs:atom tok) (if (identifier-token? tok) (some tok) none)]
             [else none])
           none)]
      [(cs:quoted _ _) none]))

  ;; What pass 1 fills as it walks the body: the definitions so far, newest
  ;; first, how many of each name it has seen, and the first of each name.
  (define-record-type top-level
    (fields (mutable reversed) counts firsts)
    (sealed #t))

  ;; The top-level definitions of a body in file order (spec §5.3), and the
  ;; two tables pass 2 needs. One fold, one scan of the body: a file with 190
  ;; definitions costs 190 steps, and not one scan per definition.
  (define (collect-top-level body)
    (let ([top (make-top-level '()
                               (make-hashtable string-hash string=?)
                               (make-hashtable string-hash string=?))])
      (let loop ([rest body])
        (unless (null? rest)
          (let ([tok (define-name-token (car rest))])
            (when tok (add-definition! top tok)))
          (loop (cdr rest))))
      top))

  ;; One definition more: its anchor from the count of its name so far (G2),
  ;; and the tables kept up to date. A name's first definition is the one a
  ;; use goes to, and it stays the first (flag (f)).
  (define (add-definition! top tok)
    (let* ([name (cs:token-text tok)]
           [n (+ 1 (count-so-far top name))]
           [def (token->definition tok n)])
      (hashtable-set! (top-level-counts top) name n)
      (unless (hashtable-contains? (top-level-firsts top) name)
        (hashtable-set! (top-level-firsts top) name def))
      (top-level-reversed-set! top (cons def (top-level-reversed top)))))

  ;; How many definitions of name pass 1 has seen so far.
  (define (count-so-far top name)
    (let ([n (hashtable-lookup (top-level-counts top) name)])
      (if n n 0)))

  ;; The definition record of a name token, the n-th definition of that name
  ;; in the file: G2's anchor, with the :N suffix from the second on.
  (define (token->definition tok n)
    (let ([anchor (def-anchor (cs:token-text tok))])
      (cs:make-definition cs:def_value
                          (if (= n 1)
                              anchor
                              (string-append anchor ":" (number->string n)))
                          tok)))

  ;;; The environment

  ;; The innermost binding of a name, or none (§5.3: a local beats a
  ;; top-level definition).
  (define (lookup-binding env name)
    (let loop ([rest env])
      (cond
        [(null? rest) none]
        [(string=? (fst (car rest)) name) (some (snd (car rest)))]
        [else (loop (cdr rest))])))

  ;; The file's first top-level definition of a name, or none (flag (f): a
  ;; use of a name two definitions share goes to the first). A table and not
  ;; a scan: lower.sls has 7120 name sites and 190 definitions.
  (define (lookup-top w name)
    (hashtable-lookup (walk-firsts w) name))

  ;; The definition record of the define pass 2 is at, the cursor moved past
  ;; it. Pass 2 meets the defines in pass 1's order, and both passes decide
  ;; what a define is the same way, so there is always one to take: no record
  ;; is found by position, and none by identity.
  (define (next-definition! w)
    (let ([rest (walk-rest w)])
      (walk-rest-set! w (cdr rest))
      (car rest)))

  ;;; The walk

  ;; One file's resolution in progress: the first definition per name, how far
  ;; pass 2 has got into pass 1's definitions, and the sites found so far,
  ;; newest first.
  (define-record-type walk
    (fields firsts (mutable rest) (mutable occurrences))
    (sealed #t))

  ;; One site more. A walk returns the record, so the walks chain.
  (define (add-occurrence! w role tok)
    (walk-occurrences-set! w (cons (cs:make-occurrence role tok)
                                   (walk-occurrences w)))
    w)

  ;; The binder sites of some name tokens, in the order given, and the
  ;; environment with them in front (the last one innermost).
  (define (add-binders! w toks)
    (let loop ([rest toks] [w w])
      (cond
        [(null? rest) w]
        [else (loop (cdr rest) (bind-token! w (car rest)))])))

  ;; One binder site.
  (define (bind-token! w tok)
    (add-occurrence! w (cs:make-binder (cs:make-binding tok)) tok))

  ;; The environment with the given name tokens in front, the last one
  ;; innermost.
  (define (env-with env toks)
    (let loop ([rest toks] [env env])
      (cond
        [(null? rest) env]
        [else (loop (cdr rest)
                    (cons (pair (cs:token-text (car rest))
                                (cs:make-binding (car rest)))
                          env))])))

  ;; The name tokens a formals form binds (spec §5.3): a group's names,
  ;; which may be dotted or empty, or one name for the whole rest list. A
  ;; `.` and a group inside are no names.
  (define (formals-names form)
    (match form
      [(cs:atom tok) (if (identifier-token? tok) (list tok) '())]
      [(cs:group _ items _) (identifier-atoms items)]
      [(cs:quoted _ _) '()]))

  ;; The identifier atoms of an item list, in order.
  (define (identifier-atoms items)
    (let loop ([rest items] [names '()])
      (cond
        [(null? rest) (reverse names)]
        [else
         (match (car rest)
           [(cs:atom tok) (if (identifier-token? tok)
                              (loop (cdr rest) (cons tok names))
                              (loop (cdr rest) names))]
           [else (loop (cdr rest) names)])])))

  ;; The binding pairs of a let-like form: the groups of its binding list.
  (define (binding-pairs form)
    (match form
      [(cs:group _ items _) items]
      [else '()]))

  ;; The names the pairs of a let-like binding list bind, in order.
  (define (binding-names pairs)
    (let loop ([rest pairs] [names '()])
      (cond
        [(null? rest) (reverse names)]
        [else (loop (cdr rest)
                    (append (reverse (init-names (car rest))) names))])))

  ;; The names one binding pair binds: its first item, which is one name or
  ;; a formals list (`let-values`).
  (define (init-names pair-form)
    (match pair-form
      [(cs:group _ items _) (if (pair? items) (formals-names (car items)) '())]
      [else '()]))

  ;; The values of a binding list, each resolved in env.
  (define (walk-inits! w env pairs)
    (let loop ([rest pairs] [w w])
      (cond
        [(null? rest) w]
        [else (loop (cdr rest) (walk-init! w env (car rest)))])))

  ;; One binding pair's value, resolved in env.
  (define (walk-init! w env pair-form)
    (match pair-form
      [(cs:group _ items _)
       (if (pair? (cdr items))
           (walk-expr! w env (car (cdr items)))
           w)]
      [else w]))

  ;;; Pass 2: the body

  ;; The body of a file: its top-level forms, each resolved with every
  ;; top-level definition in scope.
  (define (walk-toplevel! w body)
    (let loop ([rest body] [w w])
      (cond
        [(null? rest) w]
        [(head-named? (car rest) "import") (loop (cdr rest) w)]
        [else (loop (cdr rest) (walk-top! w (car rest)))])))

  ;; One top-level form (spec §5.3): a define mints a definition and scopes
  ;; its value; anything else is an expression.
  (define (walk-top! w form)
    (if (define-form? form)
        (let ([tok (define-name-token form)])
          (if tok
              (walk-define-name! w tok form)
              (walk-expr! w '() form)))
        (walk-expr! w '() form)))

  ;; The site of a top-level definition's name, and then its value. The
  ;; record comes from pass 1's list, which pass 2 walks in step.
  (define (walk-define-name! w tok form)
    (let ([def (next-definition! w)])
      (walk-define-value! (add-occurrence! w (cs:make-definition_name def) tok)
                          '()
                          form)))

  ;; The head of a define, a keyword like any other form's (spec §5.3), and
  ;; then its value: the function shape binds its formals and its body is a
  ;; body; the variable shape resolves one expression.
  (define (walk-define-value! w env form)
    (let* ([items (group-items form)]
           [head (if (pair? items) (atom-token (car items)) none)]
           [w (if head (add-occurrence! w cs:keyword head) w)])
      (if (and (pair? items) (pair? (cdr items)) (pair? (cdr (cdr items))))
          (walk-define-after! w env (car (cdr items)) (cdr (cdr items)))
          w)))

  ;; A define's name form and the forms after it.
  (define (walk-define-after! w env name after)
    (match name
      [(cs:atom _) (walk-forms! w env after)]
      [(cs:group _ items _)
       (if (pair? items)
           (walk-lambda-body! w env (identifier-atoms (cdr items)) after)
           (walk-forms! w env after))]
      [(cs:quoted _ _) (walk-forms! w env after)]))

  ;; A body (spec §5.3, G7): an internal define binds to the end of it,
  ;; wherever it stands. So a run of defines binds all its names before any
  ;; of its values is resolved (letrec* order), and the names stay in scope
  ;; for the rest of the body; an expression sees the runs before it.
  (define (walk-body! w env forms)
    (let loop ([rest forms] [env env] [w w])
      (cond
        [(null? rest) w]
        [(define-form? (car rest))
         (let-values ([(defines after) (split-defines rest)])
           (let* ([names (define-names defines)]
                  [w (add-binders! w names)]
                  [inner (env-with env names)]
                  [w (walk-define-values! w inner defines)])
             (loop after inner w)))]
        [else (loop (cdr rest) env (walk-expr! w env (car rest)))])))

  ;; The run of internal defines that starts a body's remaining forms, and
  ;; the forms after the run.
  (define (split-defines forms)
    (let loop ([rest forms] [defines '()])
      (cond
        [(null? rest) (values (reverse defines) '())]
        [(define-form? (car rest)) (loop (cdr rest) (cons (car rest) defines))]
        [else (values (reverse defines) rest)])))

  ;; The name tokens the defines bind, in order.
  (define (define-names defines)
    (let loop ([rest defines] [names '()])
      (cond
        [(null? rest) (reverse names)]
        [else
         (let ([tok (define-name-token (car rest))])
           (loop (cdr rest) (if tok (cons tok names) names)))])))

  ;; The values of a body's internal defines, all in the extended env.
  (define (walk-define-values! w env defines)
    (let loop ([rest defines] [w w])
      (cond
        [(null? rest) w]
        [else (loop (cdr rest) (walk-define-value! w env (car rest)))])))

  ;;; Forms with binders

  ;; (lambda formals body ...) (spec §5.3).
  (define (walk-lambda! w env args)
    (if (null? args)
        w
        (walk-lambda-body! w env (formals-names (car args)) (cdr args))))

  ;; A lambda body, from a lambda, a define's function shape or a
  ;; case-lambda clause: bind the names of the formals, then walk the body.
  (define (walk-lambda-body! w env names body)
    (let ([w (add-binders! w names)])
      (walk-body! w (env-with env names) body)))

  ;; (case-lambda (formals body ...) ...): each clause binds its own
  ;; formals, so a name two clauses share is two binders.
  (define (walk-case-lambda! w env clauses)
    (let loop ([rest clauses] [w w])
      (cond
        [(null? rest) w]
        [else
         (match (car rest)
           [(cs:group _ items _)
            (if (pair? items)
                (loop (cdr rest)
                      (walk-lambda-body! w env (formals-names (car items))
                                         (cdr items)))
                (loop (cdr rest) w))]
           [else (loop (cdr rest) w)])])))

  ;; (let ([x v] ...) body ...), plain or named, and let-values: the
  ;; values are resolved outside the names, and the body inside them
  ;; (spec §5.3). So an init that uses a name the form also binds is a use
  ;; of the outer binding.
  (define (walk-let! w env args)
    (cond
      [(null? args) w]
      [(let-name? (car args)) (walk-named-let! w env (car args) (cdr args))]
      [else
       (walk-bindings-body! w env (binding-pairs (car args)) (cdr args))]))

  ;; Is form a named let's name: the atom that comes where a binding list
  ;; comes?
  (define (let-name? form)
    (match form
      [(cs:atom tok) (identifier-token? tok)]
      [else #f]))

  ;; (let loop ([i 0]) body ...): the name binds the body only, so the
  ;; values are resolved before it is bound (spec §5.3).
  (define (walk-named-let! w env name args)
    (if (null? args)
        w
        (let* ([pairs (binding-pairs (car args))]
               [names (binding-names pairs)]
               [w (add-binders! w names)]
               [w (walk-inits! w env pairs)]
               [loop-name (formals-names name)]
               [w (add-binders! w loop-name)])
          (walk-body! w (env-with (env-with env names) loop-name) (cdr args)))))

  ;; A let-like form's bindings and body: the binders, then the values
  ;; outside them, then the body inside them.
  (define (walk-bindings-body! w env pairs body)
    (let* ([names (binding-names pairs)]
           [w (add-binders! w names)]
           [w (walk-inits! w env pairs)])
      (walk-body! w (env-with env names) body)))

  ;; let*: each value in the environment of the pairs before it (spec
  ;; §5.3). let*-values is the same, one binding pair per formals list.
  (define (walk-let*! w env args)
    (if (null? args)
        w
        (let loop ([rest (binding-pairs (car args))] [env env] [w w])
          (cond
            [(null? rest) (walk-body! w env (cdr args))]
            [else
             (let* ([names (init-names (car rest))]
                    [w (walk-init! w env (car rest))]
                    [w (add-binders! w names)])
               (loop (cdr rest) (env-with env names) w))]))))

  ;; letrec and letrec*: every name is in scope for every value and for the
  ;; body (spec §5.3).
  (define (walk-letrec! w env args)
    (if (null? args)
        w
        (let* ([pairs (binding-pairs (car args))]
               [names (binding-names pairs)]
               [w (add-binders! w names)]
               [inner (env-with env names)]
               [w (walk-inits! w inner pairs)])
          (walk-body! w inner (cdr args)))))

  ;; (guard (var clause ...) body ...): var is a binder in the clauses
  ;; only, and the body is resolved outside it (spec §5.3).
  (define (walk-guard! w env args)
    (if (null? args)
        w
        (match (car args)
          [(cs:group _ items _)
           (if (pair? items)
               (let* ([names (formals-names (car items))]
                      [w (add-binders! w names)]
                      [inner (env-with env names)])
                 (walk-body! (walk-clauses! w inner (cdr items)) env (cdr args)))
               (walk-body! w env (cdr args)))]
          [else (walk-body! w env (cdr args))])))

  ;; (parameterize ([p v] ...) body ...): a parameter is an expression
  ;; here, not a binder (spec §5.3).
  (define (walk-parameterize! w env args)
    (if (null? args)
        w
        (walk-body! (walk-forms! w env (binding-pairs (car args)))
                    env
                    (cdr args))))

  ;; (cond clause ...) (spec §5.3).
  (define (walk-cond! w env clauses)
    (walk-clauses! w env clauses))

  ;; Every clause of a cond or a guard, in order.
  (define (walk-clauses! w env clauses)
    (let loop ([rest clauses] [w w])
      (cond
        [(null? rest) w]
        [else (loop (cdr rest) (walk-clause! w env (car rest)))])))

  ;; One clause of a cond or a guard: an else or => head is a keyword, and
  ;; the items are expressions.
  (define (walk-clause! w env clause)
    (match clause
      [(cs:group _ items _)
       (if (pair? items)
           (walk-forms! (walk-clause-head! w env (car items)) env (cdr items))
           w)]
      [(cs:atom _) (walk-clause-head! w env clause)]
      [(cs:quoted _ _) (walk-expr! w env clause)]))

  ;; The head of a clause: else and => are keywords, and anything else is
  ;; an expression.
  (define (walk-clause-head! w env form)
    (match form
      [(cs:atom tok)
       (if (clause-keyword? w env tok)
           (add-occurrence! w cs:keyword tok)
           (walk-name! w env tok))]
      [else (walk-expr! w env form)]))

  ;; Is tok one of the clause words of §5.3? §5.3's rule holds here too: a
  ;; definition of that name makes it a name, not a keyword.
  (define (clause-keyword? w env tok)
    (let ([text (cs:token-text tok)])
      (and (or (string=? text "else") (string=? text "=>"))
           (not (bound? w env text)))))

  ;; Does the file bind name here: locally, or at the top level? §5.3: a form
  ;; head is a keyword only when nothing binds that name.
  (define (bound? w env name)
    (or (some? (lookup-binding env name))
        (some? (lookup-top w name))))

  ;; (case key clause ...) (spec §5.3): the key is an expression and a
  ;; clause's keys are data.
  (define (walk-case! w env args)
    (if (null? args)
        w
        (let loop ([rest (cdr args)] [w (walk-expr! w env (car args))])
          (cond
            [(null? rest) w]
            [else (loop (cdr rest) (walk-case-clause! w env (car rest)))]))))

  ;; One case clause: else is a keyword, the keys are data, and the body is
  ;; expressions.
  (define (walk-case-clause! w env clause)
    (match clause
      [(cs:group _ items _)
       (if (pair? items)
           (walk-forms! (walk-case-keys! w env (car items)) env (cdr items))
           w)]
      [else w]))

  ;; A case clause's keys: data, except for the else keyword, which is a
  ;; keyword only when nothing binds that name (§5.3).
  (define (walk-case-keys! w env form)
    (match form
      [(cs:atom tok)
       (if (and (string=? (cs:token-text tok) "else") (not (bound? w env "else")))
           (add-occurrence! w cs:keyword tok)
           w)]
      [else w]))

  ;;; Expressions

  ;; One expression (spec §5.3): a name is a use, a quoted form is data,
  ;; and a group is a form of the subset or a call.
  (define (walk-expr! w env form)
    (match form
      [(cs:atom tok) (walk-name! w env tok)]
      [(cs:quoted _ _) w]
      [(cs:group _ items _) (if (pair? items) (walk-group! w env items) w)]))

  ;; A name site: a use of the innermost binding of the name, a use of the
  ;; file's first definition of it, or a name nothing binds (§4.7).
  (define (walk-name! w env tok)
    (if (identifier-token? tok)
        (add-occurrence! w (name-role w env tok) tok)
        w))

  ;; What a use of the name token is.
  (define (name-role w env tok)
    (let* ([name (cs:token-text tok)]
           [b (lookup-binding env name)])
      (if b
          (cs:make-local b)
          (let ([def (lookup-top w name)])
            (if def (cs:make-top def) cs:unresolved)))))

  ;; A group as an expression: its head decides.
  (define (walk-group! w env items)
    (match (car items)
      [(cs:atom tok)
       (if (identifier-token? tok)
           (walk-head! w env tok items)
           (walk-forms! w env items))]
      [else (walk-forms! w env items)]))

  ;; The head of a group whose first item is a name (spec §5.3): a local or
  ;; top-level definition of the name makes the form a call, and otherwise
  ;; a name of the keyword set makes it a keyword. Any other form is a
  ;; call, and its head and items are expressions.
  (define (walk-head! w env tok items)
    (let ([name (cs:token-text tok)])
      (if (bound? w env name)
          (walk-forms! w env items)
          (if (keyword-name? name)
              (walk-form! (add-occurrence! w cs:keyword tok) env name items)
              (walk-forms! w env items)))))

  ;; The items of a form whose head is a keyword, one form at a time. The
  ;; forms whose binders are T06's (a record, a syntax, a condition, a set of
  ;; values, a do loop, a meta-cond) keep their head and lose their parts, as
  ;; match's patterns do: silence is better than a wrong link, and T06 fills
  ;; them in. `quote` and `quasiquote` lose their parts too, their contents
  ;; being data; §5.3's rule for an unquote is T06's.
  (define (walk-form! w env name items)
    (let ([args (cdr items)])
      (cond
        [(string=? name "lambda") (walk-lambda! w env args)]
        [(string=? name "case-lambda") (walk-case-lambda! w env args)]
        [(string=? name "let") (walk-let! w env args)]
        [(string=? name "let-values") (walk-let! w env args)]
        [(string=? name "let*") (walk-let*! w env args)]
        [(string=? name "let*-values") (walk-let*! w env args)]
        [(string=? name "letrec") (walk-letrec! w env args)]
        [(string=? name "letrec*") (walk-letrec! w env args)]
        [(string=? name "guard") (walk-guard! w env args)]
        [(string=? name "parameterize") (walk-parameterize! w env args)]
        [(string=? name "cond") (walk-cond! w env args)]
        [(string=? name "case") (walk-case! w env args)]
        [(string=? name "match") (walk-match! w env args)]
        [(string=? name "quote") w]
        [(string=? name "quasiquote") w]
        [(string=? name "define-record-type") w]
        [(string=? name "define-syntax") w]
        [(string=? name "define-condition-type") w]
        [(string=? name "define-values") w]
        [(string=? name "do") w]
        [(string=? name "meta-cond") w]
        [(string=? name "library") w]
        [(string=? name "import") w]
        [else (walk-forms! w env args)])))

  ;; (match e clause ...) (spec §5.3): the scrutinee is an expression, and a
  ;; clause's pattern is T06's, where its variables become binders. T03
  ;; records no site in a pattern rather than guessing one — a pattern @var
  ;; read as a use would link to a top-level definition of the same name —
  ;; and the clause's body is an expression.
  (define (walk-match! w env args)
    (if (null? args)
        w
        (let loop ([rest (cdr args)] [w (walk-expr! w env (car args))])
          (cond
            [(null? rest) w]
            [else (loop (cdr rest) (walk-match-clause! w env (car rest)))]))))

  ;; One match clause: its pattern is skipped, and its body is expressions.
  (define (walk-match-clause! w env clause)
    (match clause
      [(cs:group _ items _)
       (if (pair? items) (walk-forms! w env (cdr items)) w)]
      [else w]))

  ;; Every form of a list, in order.
  (define (walk-forms! w env forms)
    (let loop ([rest forms] [w w])
      (cond
        [(null? rest) w]
        [else (loop (cdr rest) (walk-expr! w env (car rest)))])))

  ;;; The keywords

  ;; The keyword set (spec §5.3, flag (a)): the closed subset of
  ;; docs/checker.md, the forms it rejects and unchecked files use, and the
  ;; import-spec words of §5.4. See Note [Keywords come from the checker's
  ;; subset].
  (define keyword-names
    (list "define" "lambda" "case-lambda" "let" "let*" "letrec"
          "let-values" "let*-values" "begin" "if" "cond" "case" "when"
          "unless" "and" "or" "set!" "quote" "quasiquote" "assert" "guard"
          "parameterize" "define-record-type" "match"
          "do" "define-syntax" "letrec*" "define-values"
          "define-condition-type" "meta-cond" "library" "import"
          "only" "except" "prefix" "rename" "for"))

  ;; Is name one of them?
  (define (keyword-name? name)
    (some? (memp (lambda (k) (string=? k name)) keyword-names)))

  ;;; The result

  ;; A file's definitions and name sites, or none for a file the reader
  ;; gave up on (spec §5.3): a broken page is no file with no definitions.
  (define (resolve-file result)
    (match result
      [(cs:read_ok _ forms)
       (let* ([body (toplevel-forms forms)]
              [top (collect-top-level body)]
              [definitions (reverse (top-level-reversed top))]
              [w (walk-toplevel!
                  (make-walk (top-level-firsts top) definitions '())
                  body)])
         (some (cs:make-resolved definitions
                                 (in-order (walk-occurrences w)))))]
      [(cs:read_failed _) none]))

  ;; The sites in (line, col) order, one per position: the order the
  ;; renderer's own token walk needs (§5.3, §4.3). Two sites at one position
  ;; are a bug, not something to drop: a name emitted twice would leave one
  ;; site in the list and no trace of the other. It stops the run, as a
  ;; dangling link does (§10), and the suite's corpus check is the count that
  ;; says it never happens.
  (define (in-order occurrences)
    (let ([sorted (list-sort occurrence-before? occurrences)])
      (unless (no-two-at-one-position? sorted)
        (error 'in-order "two name sites at one position"))
      sorted))

  ;; Is site a before site b in the file?
  (define (occurrence-before? a b)
    (let ([ta (cs:occurrence-token a)]
          [tb (cs:occurrence-token b)])
      (if (= (cs:token-line ta) (cs:token-line tb))
          (< (cs:token-col ta) (cs:token-col tb))
          (< (cs:token-line ta) (cs:token-line tb)))))

  ;; Have the sites of a sorted list no two at one position?
  (define (no-two-at-one-position? occurrences)
    (let loop ([rest occurrences])
      (cond
        [(or (null? rest) (null? (cdr rest))) #t]
        [(same-position? (car rest) (car (cdr rest))) #f]
        [else (loop (cdr rest))])))

  ;; Are two sites at one position?
  (define (same-position? a b)
    (let ([ta (cs:occurrence-token a)]
          [tb (cs:occurrence-token b)])
      (and (= (cs:token-line ta) (cs:token-line tb))
           (= (cs:token-col ta) (cs:token-col tb))))))
