;;; The Scheme resolver, T03's, T04a's and T04b's part: a file's top-level
;;; definitions and, for every name site in it, what that site is (spec
;;; §5.3); and what its header says about its library, its exports and its
;;; imports (§5.4). A name the file binds neither locally nor at the top
;;; level is a use of the library its imports take it from, or of a library
;;; with no file in the repo (§4.7). It works from the text alone (the
;;; resolver is shallow, §5) and never runs the Scheme-checker (D3).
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
  (export resolve-file toplevel-forms file-interface file-imports role-run
          ;; What the references pages are built from (§8)
          file-uses file-entries)
  (import (chezscheme) (vhc std) (vhc match)
          (code-explorer anchor) (code-explorer text)
          (code-explorer scheme-import)
          (prefix (ychr ground-types cx_page) cx:)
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
  it here, so its head is drawn as a use and its parts resolve as
  expressions. That is the cost of not being the checker, and the pages
  are where it shows.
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

  ;; The identifier token of a form that is an atom, or none.
  (define (head-token form)
    (match form
      [(cs:atom tok) (if (identifier-token? tok) (some tok) none)]
      [else none]))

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
    (body-of (without-datum-comments forms)))

  ;; The body of a file's cleaned forms: every top-level library's header
  ;; dropped and the forms after it put in its place, in order, so a plain
  ;; file's first form is a definition or an expression. Every library, not
  ;; the leading one alone: pass 2 walks a `library` form wherever it stands
  ;; and goes on into its body (D34's hybrid file, and a form before the
  ;; library, D41), and pass 1 has to mint exactly the forms pass 2 walks or
  ;; the two disagree and a definition site is asked for that pass 1 never
  ;; made — the run died on `cdr` over an empty list for it.
  (define (body-of forms)
    (let loop ([rest forms] [body '()])
      (cond
        [(null? rest) (reverse body)]
        [(head-named? (car rest) "library")
         (loop (cdr rest)
               (onto (skip-library-header (group-items (car rest))) body))]
        [else (loop (cdr rest) (cons (car rest) body))])))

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

  ;;; The header

  ;; What a file's header says about it (spec §5.2): the library name of a
  ;; leading `library` form, and the tokens of the names its export list
  ;; holds, in header order. A program has neither.
  (define-record-type header
    (fields name exports)
    (sealed #t))

  ;; The header of a file: a library's name and export list, or nothing at
  ;; all for a program. The forms are the file's, `#;`s already dropped.
  (define (file-header forms)
    (if (and (pair? forms) (head-named? (car forms) "library"))
        (let ([items (group-items (car forms))])
          (make-header (header-library items)
                       (export-tokens (header-group-items items "export"))))
        (make-header none '())))

  ;; The library name of a `library` form's items, or none for a form that
  ;; names no library.
  (define (header-library items)
    (if (pair? (cdr items)) (form->library-name (car (cdr items))) none))

  ;; The items of every header group with this head (spec §5.2), in header
  ;; order. A header may hold two `(export ...)` groups, and its export list
  ;; is all of them: reading one and walking two would leave pass 2 with a
  ;; def_export no entry of pass 1 made.
  (define (header-group-items items head)
    (let loop ([rest items] [found '()])
      (cond
        [(null? rest) (reverse found)]
        [(head-named? (car rest) head)
         (loop (cdr rest) (onto (cdr (group-items (car rest))) found))]
        [else (loop (cdr rest) found)])))

  ;; more's forms consed onto acc, which holds a reversed list: one cons per
  ;; form, no append, and the caller reverses once (§13).
  (define (onto more acc)
    (let loop ([rest more] [acc acc])
      (cond
        [(null? rest) acc]
        [else (loop (cdr rest) (cons (car rest) acc))])))

  ;; The tokens of the names an export group lists, in header order. A
  ;; `(rename ...)` group in the list mints nothing: a fail fixture has one
  ;; (tests/checker/fail/syntax-header.sls), and its old and new names are
  ;; §5.4's business, not an export of the file.
  (define (export-tokens forms)
    (let loop ([rest forms] [tokens '()])
      (cond
        [(null? rest) (reverse tokens)]
        [else
         (match (car rest)
           [(cs:atom tok)
            (loop (cdr rest)
                  (if (identifier-token? tok) (cons tok tokens) tokens))]
           [else (loop (cdr rest) tokens)])])))

  ;; One name an export list holds (spec §5.4): its token, its name, the
  ;; anchor a link to it goes to, and whether the file defines it.
  (define-record-type export-entry
    (fields token name anchor defined?)
    (sealed #t))

  ;; The entries of an export list, in header order. A name the file
  ;; defines is that definition's anchor; a name it does not define gets
  ;; the export list's own, `exp:` and the encoded name (§4.4), with the
  ;; `:2` of a repeat. The anchor's spelling is (code-explorer anchor)'s,
  ;; one scheme for both languages (D32); the count is this walk's. The
  ;; index follows such a name one step to the library that does define it
  ;; (§5.4); the file itself can't.
  (define (export-entries tokens definitions)
    (let loop ([rest tokens] [counts '()] [entries '()])
      (cond
        [(null? rest) (reverse entries)]
        [else
         (let* ([tok (car rest)]
                [name (cs:token-text tok)]
                [n (+ 1 (count-of counts name))]
                [defined? (some? (memp (lambda (d) (string=? d name)) definitions))]
                ;; A name the file defines takes the first `def:` anchor: the
                ;; one its definition mints, which is also the first anchor of
                ;; that base in the file, so a re-export and a definition
                ;; cannot disagree about where a page goes.
                [anchor (if defined? (def-anchor name 1) (exp-anchor name n))])
           (loop (cdr rest)
                 (cons (pair name n) counts)
                 (cons (make-export-entry tok name anchor defined?) entries)))])))

  ;; How many times an export list has held a name so far.
  (define (count-of counts name)
    (let loop ([rest counts])
      (cond
        [(null? rest) 0]
        [else
         (let ([counted (car rest)])
           (if (string=? (fst counted) name) (snd counted) (loop (cdr rest))))])))

  ;; The exports a file's header lists (spec §5.4): one per entry, with the
  ;; file it is anchored in — the file itself, since a re-export holds its
  ;; own anchor until the index follows it.
  (define (interface-exports path entries)
    (map (lambda (entry) (cs:make-export (export-entry-name entry)
                                         path
                                         (export-entry-anchor entry)))
         entries))

  ;; The definitions an export list mints (spec §5.4): one def_export for
  ;; each name the file does not define, in header order. A name it does
  ;; define is a definition of its own already.
  (define (export-definitions entries)
    (let loop ([rest entries] [definitions '()])
      (cond
        [(null? rest) (reverse definitions)]
        [(export-entry-defined? (car rest)) (loop (cdr rest) definitions)]
        [else
         (loop (cdr rest)
               (cons (cs:make-definition cs:def_export
                                         (export-entry-anchor (car rest))
                                         (export-entry-token (car rest))
                                         (export-entry-name (car rest)))
                     definitions))])))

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

  ;; Is form one of the forms that mint top-level definitions (spec §5.3): a
  ;; define, and the four others — define-values, define-syntax,
  ;; define-record-type and define-condition-type. The names go elsewhere and
  ;; only pass 1 mints them; the form kinds are what the two passes share.
  (define (definition-form? form)
    (or (define-form? form)
        (head-named? form "define-values")
        (head-named? form "define-syntax")
        (head-named? form "define-record-type")
        (head-named? form "define-condition-type")))

  ;; The items of a form after its head: the parts of a definition form.
  (define (form-items-after-head form)
    (let ([items (group-items form)])
      (if (pair? items) (cdr items) '())))

  ;; One name a form mints: the name as a string, its kind, and the token it
  ;; is written at. A name the form makes up is written nowhere but at the
  ;; token of the form that makes it: a record's constructor and predicate at
  ;; the record's own name, and a field's default accessor and mutator at the
  ;; field (§5.3, D35).
  (define-record-type minted
    (fields name kind token)
    (sealed #t))

  ;; The names a form mints, in the order it spells them (spec §5.3): a
  ;; define's one, a define-values' each, a syntax's one, a record's record
  ;; name, constructor, predicate and every accessor and mutator, and a
  ;; condition's condition name, constructor, predicate and accessors. The
  ;; two passes both read this list, so they cannot disagree on the order.
  (define (form-minted form)
    (cond
      [(define-form? form)
       (let ([tok (define-name-token form)])
         (if tok (list (make-minted (cs:token-text tok) cs:def_value tok)) '()))]
      [(head-named? form "define-values") (values-minted form)]
      [(head-named? form "define-syntax") (syntax-minted form)]
      [(head-named? form "define-record-type") (record-minted form)]
      [(head-named? form "define-condition-type") (condition-minted form)]
      [else '()]))

  ;; (define-values (a b) value): each name is a definition of its own.
  (define (values-minted form)
    (let ([items (form-items-after-head form)])
      (if (pair? items)
          (map (lambda (tok) (make-minted (cs:token-text tok) cs:def_value tok))
               (names-of (car items)))
          '())))

  ;; (define-syntax name body ...): the name is a definition, and the body is
  ;; not resolved (spec §5.3). A check of the form's own shape is the
  ;; checker's business.
  (define (syntax-minted form)
    (let ([items (form-items-after-head form)])
      (if (pair? items)
          (let ([tok (name-in (car items))])
            (if tok (list (make-minted (cs:token-text tok) cs:def_syntax tok)) '()))
          '())))

  ;; (define-record-type spec clause ...) (spec §5.3): the names the record
  ;; makes. Both name specs: a name alone takes `make-NAME` and `NAME?`, and
  ;; a list spells all three. A field spec takes its accessor, `NAME-FIELD`
  ;; unless it spells one, and a mutable field its mutator too. A name spec
  ;; that makes no name makes no field name either: the prefix of `bad-name-x`
  ;; would be a record name this read cannot find, and no name at all is the
  ;; checker's answer to that spec (§5.3, D35).
  (define (record-minted form)
    (let ([items (form-items-after-head form)])
      (match items
        [(cons spec clauses)
         (let ([names (record-name-minted spec)])
           (if (null? names)
               '()
               (append names (record-fields-minted names clauses))))]
        [() '()])))

  ;; The record name, constructor and predicate spec makes. A spec that is
  ;; neither a name nor a list of names makes none.
  (define (record-name-minted spec)
    (let ([tokens (names-of spec)])
      (cond
        [(= (length tokens) 1)
         (let ([name (cs:token-text (car tokens))] [tok (car tokens)])
           (list (make-minted name cs:def_record tok)
                 (make-minted (affix "make-" name "") cs:def_record tok)
                 (make-minted (affix "" name "?") cs:def_record tok)))]
        [(= (length tokens) 3)
         (map (lambda (tok) (make-minted (cs:token-text tok) cs:def_record tok)) tokens)]
        [else '()])))

  ;; The accessors and mutators of a record's fields clauses, the record's
  ;; name being the prefix of a default name.
  (define (record-fields-minted names clauses)
    (let ([record (minted-name (car names))])
      (apply append
             (map (lambda (clause) (field-specs-minted record clause)) clauses))))

  ;; The names one clause of a record mints: the `fields` clause's specs, and
  ;; nothing from `sealed`, `nongenerative` or `parent`.
  (define (field-specs-minted record clause)
    (if (head-named? clause "fields")
        (apply append
               (map (lambda (spec) (field-minted record spec))
                    (cdr (group-items clause))))
        '()))

  ;; One field spec's accessor, and its mutator when the spec is mutable
  ;; (spec §5.3): `NAME`, `(immutable NAME [ACCESSOR])` and
  ;; `(mutable NAME [ACCESSOR MUTATOR])`. A name the spec leaves out is the
  ;; field's own, `NAME-FIELD`, and the mutator's is `NAME-FIELD-set!`. A spec
  ;; that is no identifier and no `immutable` and no `mutable` makes no name:
  ;; a record of a shape the checker rejects mints nothing here either, since
  ;; a name no checker makes would be a link to nothing (§5.3, D35).
  (define (field-minted record spec)
    (match spec
      [(cs:atom tok)
       (if (identifier-token? tok)
           (list (field-accessor-minted record tok))
           '())]
      [(cs:group _ items _)
       (let ([head (if (pair? items) (atom-name (car items)) none)]
             [names (names-after-head spec)])
         (cond
           [(or (null? names) (not (field-spec-head? head))) '()]
           [(= (length names) 1)
            (let ([tok (car names)])
              (cons (field-accessor-minted record tok)
                    (if (mutable-head? head)
                        (list (field-mutator-minted record tok))
                        '())))]
           [(= (length names) 2)
            (let ([tok (car names)])
              (cons (make-minted (cs:token-text (car (cdr names))) cs:def_record
                            (car (cdr names)))
                    (if (mutable-head? head)
                        (list (field-mutator-minted record tok))
                        '())))]
           [else
            (list (make-minted (cs:token-text (car (cdr names))) cs:def_record
                               (car (cdr names)))
                  (make-minted (cs:token-text (car (cdr (cdr names)))) cs:def_record
                               (car (cdr (cdr names)))))]))]
      [(cs:quoted _ _) '()]))

  ;; The accessor a field spec that spells none makes: `NAME-FIELD`, at the
  ;; field.
  (define (field-accessor-minted record tok)
    (make-minted (affix (string-append record "-") (cs:token-text tok) "")
                 cs:def_record tok))

  ;; The mutator a mutable field spec that spells none makes: `NAME-FIELD-set!`.
  (define (field-mutator-minted record tok)
    (make-minted (affix (string-append record "-") (cs:token-text tok) "-set!")
                 cs:def_record tok))

  ;; Is the spec's head `mutable`?
  (define (mutable-head? head)
    (if head (string=? head "mutable") #f))

  ;; Is the spec's head one a field spec may have, `immutable` or `mutable`?
  (define (field-spec-head? head)
    (if head
        (or (string=? head "immutable") (string=? head "mutable"))
        #f))

  ;; The identifier atoms of a group's items after its first, in order: the
  ;; names a field spec or a condition's field spec spells.
  (define (names-after-head form)
    (let ([items (group-items form)])
      (identifier-atoms (if (pair? items) (cdr items) '()))))

  ;; (define-condition-type name parent constructor predicate (field accessor)
  ;; ...): the condition name at the name, and the other three where they are
  ;; written. The parent is a condition of the importing library, a use like
  ;; any other, and not a name this form mints.
  (define (condition-minted form)
    (let ([items (form-items-after-head form)])
      (append
       ;; The condition name, the constructor and the predicate: items 0, 2
       ;; and 3, the parent between them being no name of this file.
       (item-minted items 0 cs:def_condition)
       (item-minted items 2 cs:def_condition)
       (item-minted items 3 cs:def_condition)
       ;; Each `(field accessor)` after them: its accessor.
       (apply append
              (map (lambda (spec) (condition-field-minted spec))
                   (after-n items 4))))))

  ;; One `(field accessor)` of a condition: its accessor is a definition.
  (define (condition-field-minted spec)
    (let ([names (names-after-head spec)])
      (if (null? names)
          '()
          (let ([tok (car names)])
            (list (make-minted (cs:token-text tok) cs:def_condition tok))))))

  ;; The definition the n-th item mints, or none for an item that is no name
  ;; and for one a short form does not reach.
  (define (item-minted items n kind)
    (let ([tok (name-at items n)])
      (if tok
          (list (make-minted (cs:token-text tok) kind tok))
          '())))

  ;; The identifier token of the n-th item, or none: an item that is no atom
  ;; has no name, as an item that is not there.
  (define (name-at items n)
    (if (null? items)
        none
        (if (= n 0)
            (head-token (car items))
            (name-at (cdr items) (- n 1)))))

  ;; Every item from the n-th on.
  (define (after-n items n)
    (cond
      [(null? items) '()]
      [(= n 0) items]
      [else (after-n (cdr items) (- n 1))]))

  ;; The name tokens of a form: one atom's, or the identifier atoms of a
  ;; group's, in order.
  (define (names-of form)
    (match form
      [(cs:atom tok) (if (identifier-token? tok) (list tok) '())]
      [(cs:group _ items _) (identifier-atoms items)]
      [(cs:quoted _ _) '()]))

  ;; before, name and after, joined: a record's or a field's default names
  ;; (spec §5.3). The checker affixes the same three, and this must agree with
  ;; it or a page's anchor names a name the checker never made.
  (define (affix before name after)
    (string-append before name after))

  ;; What pass 1 fills as it walks the file's minted names: the declarations so
  ;; far, newest first, the definitions among them, how many of each name it has
  ;; seen, and the first of each name. Two lists and not one, because a Note is
  ;; a declaration and no definition (Note [A Note is a declaration and no
  ;; definition] in (ychr ground-types cx_scheme)).
  (define-record-type top-level
    (fields (mutable declarations) (mutable definitions) counts firsts)
    (sealed #t))

  ;; The top-level declarations of a file in file order (spec §5.3, §7), and the
  ;; two tables pass 2 needs. One fold, one scan of the minted names: a file
  ;; with 190 definitions costs 190 steps, and not one scan per definition.
  (define (collect-top-level minted)
    (let ([top (make-top-level '() '()
                               (make-hashtable string-hash string=?)
                               (make-hashtable string-hash string=?))])
      (for-each (lambda (m) (add-definition! top m)) minted)
      top))

  ;; One declaration more: its anchor from the count of its name so far (G2),
  ;; and the tables kept up to date. A name's first definition is the one a use
  ;; goes to, and it stays the first (flag (f)).
  (define (add-definition! top m)
    (let* ([name (minted-name m)]
           [n (+ 1 (count-so-far top name))]
           [def (minted->definition m n)])
      (hashtable-set! (top-level-counts top) name n)
      (unless (note-kind? (minted-kind m))
        (unless (hashtable-contains? (top-level-firsts top) name)
          (hashtable-set! (top-level-firsts top) name def))
        (top-level-definitions-set! top (cons def (top-level-definitions top))))
      (top-level-declarations-set! top (cons def (top-level-declarations top)))))

  ;; How many definitions of name pass 1 has seen so far.
  (define (count-so-far top name)
    (let ([n (hashtable-lookup (top-level-counts top) name)])
      (if n n 0)))

  ;; The definition record of a minted name, the n-th definition of that name
  ;; in the file: G2's anchor, with the :N suffix from the second on
  ;; ((code-explorer anchor)'s scheme, one for both languages). The anchor
  ;; comes from the name, not from the token: a constructor's name is
  ;; longer than the record name it is written at.
  (define (minted->definition m n)
    (cs:make-definition (minted-kind m)
                        (def-anchor (minted-name m) n)
                        (minted-token m)
                        (minted-name m)))

  ;;; The Notes (spec §7)
  ;; See Note [A Note is a declaration and no definition] in (ychr ground-types
  ;; cx_scheme).

  ;; A Note as the scan of the tokens finds it: the title it names, and the run
  ;; of its comment's first line the title is drawn on.
  (define-record-type note
    (fields title from to)
    (sealed #t))

  ;; What a Note opens with, after its comment's `#|` and any spaces.
  (define note-prefix "Note [")

  ;; Is ch a space or a tab?
  (define (blank-char? ch)
    (or (char=? ch #\space) (char=? ch #\tab)))

  ;; str without its leading spaces and tabs.
  (define (trim-open str)
    (let ([len (string-length str)])
      (let loop ([start 0])
        (if (and (< start len) (blank-char? (string-ref str start)))
            (loop (+ start 1))
            (substring str start len)))))

  ;; str without its leading and trailing spaces and tabs: a title's lines are
  ;; trimmed of both, and so is the first line a run ends on.
  (define (trim-space str)
    (let ([started (trim-open str)])
      (let loop ([end (string-length started)])
        (if (and (> end 0) (blank-char? (string-ref started (- end 1))))
            (loop (- end 1))
            (substring started 0 end)))))

  ;; The index in a block comment's first line of the `N` of the `Note [` it
  ;; opens with, or none (§7). A comment opens a Note only at its start: the
  ;; `#|`, then spaces, then the two words. `Notes [A]`, `#| See Note [A]` and a
  ;; `Note [` later in the same comment are no definition.
  (define (note-start first-line)
    (if (starts-with? first-line "#|")
        (let ([rest (trim-open (substring first-line 2 (string-length first-line)))])
          (if (starts-with? rest note-prefix)
              (some (- (string-length first-line)
                       (string-length rest)))
              none))
        none))

  ;; The text a title may run over: a line, and the line after it (§7, §8 item
  ;; 7). Two lines and no further, so a `]` in a third closes no title — a
  ;; Note's in its comment, a citation's in its comment's window.
  (define (two-line-text first next)
    (if next (string-append first "\n" next) first))

  ;; The text a Note's title may run over: the comment's first line, and its
  ;; second when there is one.
  (define (note-title-text lines)
    (two-line-text (car lines)
                   (if (pair? (cdr lines)) (some (car (cdr lines))) none)))

  ;; The end of the run a title is drawn on (§4.3), in the coordinates of the
  ;; line the run starts on: just past the `]` when the `]` is on that line, and
  ;; that line's end — its trailing spaces dropped — when the title runs on to
  ;; the next. closing is the `]`'s index in the window, whose first line is
  ;; first-line.
  (define (title-run-end closing first-line)
    (if (< closing (string-length first-line))
        (+ closing 1)
        (string-length (trim-space first-line))))

  ;; The title the characters between a Note's `Note [` and its `]` spell: each
  ;; of its lines trimmed, one space between them (§7), so `AST` and `diags`
  ;; name the one title `AST diags`.
  (define (joined-title text)
    (let loop ([rest (split-lines text)] [found '()])
      (cond
        [(null? rest) (joined-words (reverse found))]
        [else
         (let ([line (trim-space (car rest))])
           (loop (cdr rest)
                 (if (string=? line "") found (cons line found))))])))

  ;; The words as one string, one space between them.
  (define (joined-words words)
    (if (null? words)
        ""
        (let loop ([rest (cdr words)] [joined (car words)])
          (if (null? rest)
              joined
              (loop (cdr rest) (string-append joined " " (car rest)))))))

  ;; The Note a token is, or none (§7): a block comment whose first line opens
  ;; with `Note [`.
  (define (note-of tok)
    (match (cs:token-kind tok)
      [(cs:block_comment) (note-of-comment (cs:token-text tok))]
      [else none]))

  ;; The Note the text of a block comment starts, or none (§7): its title, and
  ;; the run of the first line the title is drawn on.
  (define (note-of-comment text)
    (let* ([lines (split-lines text)]
           [first-line (car lines)]
           [start (note-start first-line)]
           [title-text (note-title-text lines)]
           [closing (char-index #\] title-text)]
           [title-start (if start (+ start (string-length note-prefix)) 0)])
      (cond
        ;; no `Note [` at the comment's start
        [(not start) none]
        ;; no `]` in the comment's first two lines
        [(not closing) none]
        ;; the `]` before the title: `Note []`
        [(<= closing title-start) none]
        [else
         (let ([title (joined-title (substring title-text title-start closing))])
           ;; a title of nothing but the spaces around it
           (if (string=? title "")
               none
               (some (make-note title start
                                (title-run-end closing first-line)))))])))

  ;; The Notes of a file's tokens, as the names they define, in file order
  ;; (§7). A Note is no form, so this reads the token list and not the body: a
  ;; Note after the `library` form is found as well.
  (define (note-minted tokens)
    (let loop ([rest tokens] [found '()])
      (cond
        [(null? rest) (reverse found)]
        [else
         (let ([note (note-of (car rest))])
           (loop (cdr rest)
                 (if note
                     (cons (make-minted (note-title note)
                                        (cs:make-def_note
                                         (cs:make-note_run 0 (note-from note)
                                                           (note-to note)))
                                        (car rest))
                           found)
                     found)))])))

  ;; The one name site of every Note of the file, at its block comment's own
  ;; position, in file order (§7): a Note is no form, so pass 2 never walks it,
  ;; and its title is the only name its comment spells.
  (define (note-occurrences declarations)
    (let loop ([rest declarations] [found '()])
      (cond
        [(null? rest) (reverse found)]
        [else
         (let ([def (car rest)])
           (loop (cdr rest)
                 (if (note-kind? (cs:definition-kind def))
                     (cons (cs:make-occurrence (cs:make-definition_name def)
                                               (cs:definition-token def))
                           found)
                     found)))])))

  ;; The names a body's forms mint, in file order (spec §5.3).
  (define (body-minted body)
    (let loop ([rest body] [found '()])
      (cond
        [(null? rest) (reverse found)]
        [else (loop (cdr rest) (onto (form-minted (car rest)) found))])))

  ;; The names a body mints and the Notes the file's tokens hold as one list in
  ;; file order (§7): a Note is no form, so the two lists — each already in that
  ;; order — are merged, and a Note and a form's name never share a position.
  (define (merge-by-position minted notes)
    (cond
      [(null? minted) notes]
      [(null? notes) minted]
      [(token-before? (minted-token (car notes)) (minted-token (car minted)))
       (cons (car notes) (merge-by-position minted (cdr notes)))]
      [else (cons (car minted) (merge-by-position (cdr minted) notes))]))

  ;; Is token a's position before token b's, in (line, col) order?
  (define (token-before? a b)
    (or (< (cs:token-line a) (cs:token-line b))
        (and (= (cs:token-line a) (cs:token-line b))
             (< (cs:token-col a) (cs:token-col b)))))

  ;; Is the kind one a Note's?
  (define (note-kind? kind)
    (match kind
      [(cs:def_note _) #t]
      [else #f]))

  ;;; The citations (spec §7)
  ;; See Note [A citation is a use of a Note] in (ychr ground-types cx_scheme).

  ;; A citation as the scan of a comment finds it (§7): the title it names, the
  ;; run of the comment it is drawn on, and the target the text after the `]`
  ;; spells — none when it spells no `in`.
  (define-record-type citation
    (fields title run target)
    (sealed #t))

  ;; Where a citation says its Note is (§7): the library an `in (lib)` names,
  ;; the file an `in name.sls` names, or neither — a word of no either shape,
  ;; which is a miss and no guess (§8 item 5).
  (define-record-type note_target
    (fields library file)
    (sealed #t))

  ;; The Note a citation links to (§7): the file it is in, its anchor, the
  ;; library that file declares (none for a program), and why the link is a
  ;; guess — none for a lookup that stayed in the file the citation names.
  (define-record-type cited_note
    (fields path anchor library guess)
    (sealed #t))

  ;; The two words a comment cites a Note with (§7, §8 item 9): `Note [` for one
  ;; title, and `Notes [` for a list of them.
  (define note-word "Note [")
  (define notes-word "Notes [")

  ;; The name sites of a file's citations, in file order (§7): a link to the
  ;; Note each one names, or a miss the report's third list holds. env is what
  ;; the lookup is made in, path is the file the comments are in, and notes are
  ;; its own Notes, which a citation that names no target asks first.
  (define (citation-occurrences env path notes tokens)
    (let loop ([rest tokens] [found '()])
      (cond
        [(null? rest) (reverse found)]
        [else
         (loop (cdr rest)
               (append (reverse (token-citations env path notes (car rest)
                                                (cdr rest)))
                       found))])))

  ;; The name sites of the citations one token holds (§7): none for a token that
  ;; is no comment, since a `Note [` in a string is no citation, and a Note's own
  ;; word is no citation of itself, so its comment is scanned past its title.
  ;; following is the rest of the token list, which a `;;` comment needs: its
  ;; title may run on to the next line's comment.
  (define (token-citations env path notes tok following)
    (let ([text (cs:token-text tok)])
      (match (cs:token-kind tok)
        [(cs:line_comment)
         (cited-occurrences env path notes tok
                            (comment-citations text 0
                                               (line-continuation tok following)))]
        [(cs:block_comment)
         (let ([note (note-of tok)])
           (cited-occurrences env path notes tok
                              (comment-citations text (if note (note-to note) 0)
                                                 none)))]
        [else '()])))

  ;; The text a `;;` comment's title may run on to (§7): the next line's
  ;; comment, its semicolons dropped. A long title is written over two `;;`
  ;; lines, which are two tokens, and the join trims each line, so the two read
  ;; as one title. none when the next token is no comment or not on the line
  ;; after this one.
  (define (line-continuation tok following)
    (if (null? following)
        none
        (let ([next (car following)])
          (if (and (line-comment? next)
                   (= (cs:token-line next) (+ (cs:token-line tok) 1)))
              (some (drop-comment-marks (cs:token-text next)))
              none))))

  ;; Is this token a `;;` comment?
  (define (line-comment? tok)
    (match (cs:token-kind tok)
      [(cs:line_comment) #t]
      [else #f]))

  ;; text without the semicolons a line comment opens with and the space after
  ;; them: `;; the rest` is `the rest`.
  (define (drop-comment-marks text)
    (let ([len (string-length text)])
      (let loop ([i 0])
        (cond
          [(>= i len) ""]
          [(char=? (string-ref text i) #\;) (loop (+ i 1))]
          [(and (blank-char? (string-ref text i)) (< (+ i 1) len))
           (substring text (+ i 1) len)]
          [else (substring text i len)]))))

  ;; The name sites of the citations a comment holds, each at the token it is
  ;; written in and standing for its run (§7).
  (define (cited-occurrences env path notes tok citations)
    (map (lambda (citation)
           (let ([found (cite-note env path notes citation)])
             (cs:make-occurrence
              (if found
                  (cs:make-citation (cited_note-path found)
                                    (cited_note-anchor found)
                                    (cited_note-library found)
                                    (cited_note-guess found)
                                    (citation-run citation))
                  (cs:make-citation_miss (citation-title citation)
                                         (citation-run citation)))
              tok)))
         citations))

  ;; The citations a comment's text holds, in file order (§7), its first line
  ;; scanned from column start. continuation is the text a first-line title may
  ;; run on to when the comment is a `;;` one, and none for a block comment,
  ;; whose own next line is its continuation.
  (define (comment-citations text start continuation)
    (let loop ([number 0] [rest (split-lines text)] [from start] [found '()])
      (cond
        [(null? rest) (reverse found)]
        [else
         (let ([next (if (pair? (cdr rest)) (some (car (cdr rest))) continuation)])
           (let-values ([(here resume) (line-citations number (car rest) next from)])
             (loop (+ number 1) (cdr rest) resume
                   (append (reverse here) found))))])))

  ;; The citations one line of a comment holds, in order, scanned from column
  ;; from, and the column its next line is scanned from: a title that closes on
  ;; the next line leaves that line's rest to be scanned after its `]`, so the
  ;; one title is no second citation (§8 item 7).
  (define (line-citations number line next from)
    (let loop ([at from] [found '()])
      (let ([word (note-word-at line at)])
        (if word
            (let* ([index (note_word-index word)]
                   [window (citation-window line next index)]
                   [first-len (- (string-length line) index)]
                   [titles (window-titles window (note_word-plural? word))])
              (if (null? titles)
                  (loop (+ index 1) found)
                  (let-values ([(here end)
                                (window-citations number window first-len index
                                                  titles)])
                    (let ([known (append (reverse here) found)])
                      (if (<= end first-len)
                          (loop (+ index end) known)
                          (values (reverse known) (- end first-len 1)))))))
            (values (reverse found) 0)))))

  ;; A Note word of a comment (§7, §8 item 9): the column it starts at, and
  ;; whether it is the plural one.
  (define-record-type note_word
    (fields index plural?)
    (sealed #t))

  ;; The Note word line holds at or after from that begins a citation, or none
  ;; (§7): the two words differ at one character, so the earlier of them is the
  ;; word, and a word a writer quotes is prose about this rule and not one
  ;; (quoted-note-word?). The scan steps past it and looks again.
  (define (note-word-at line from)
    (let loop ([at from])
      (let ([plural (search-from notes-word line at)]
            [singular (search-from note-word line at)])
        (cond
          [(and plural (or (not singular) (< plural singular)))
           (if (quoted-note-word? line plural #t)
               (loop (+ plural 1))
               (some (make-note_word plural #t)))]
          [(and singular (quoted-note-word? line singular #f)) (loop (+ singular 1))]
          [singular (some (make-note_word singular #f))]
          [else none]))))

  ;; Is the Note word at index quoted, and so no citation (§7)? A writer quoting
  ;; the rule puts a backtick before the `N` or just after the `[`, and then the
  ;; `]` the scan would take for a title's closes nothing.
  (define (quoted-note-word? line index plural?)
    (let ([after (+ index (string-length (if plural? notes-word note-word)))])
      (or (and (> index 0) (char=? (string-ref line (- index 1)) #\`))
          (and (< after (string-length line))
               (char=? (string-ref line after) #\`)))))

  ;; The first index in str at or after from where needle starts, or none.
  (define (search-from needle str from)
    (let ([last (- (string-length str) (string-length needle))])
      (let loop ([i from])
        (cond
          [(> i last) none]
          [(string=? (substring str i (+ i (string-length needle))) needle) (some i)]
          [else (loop (+ i 1))]))))

  ;; The text a citation's title and its target may run over (§8 item 7): the
  ;; rest of the line its word is on, and that line's next one when there is
  ;; one. Index 0 is the word's own start.
  (define (citation-window line next index)
    (two-line-text (substring line index (string-length line)) next))

  ;; The citations a Note word's window holds (§7), and the index of the
  ;; character just past the `]` that closes the word's last title: its titles
  ;; with the run each is drawn on, and the target the text after that `]`
  ;; spells.
  (define (window-citations number window first-len index titles)
    (let ([end (+ (title_span-close (last-title titles)) 1)])
      (values
       (map (lambda (title)
              (make-citation
               (joined-title (substring window (title_span-from title)
                                        (title_span-close title)))
               (title-run number window first-len index title)
               (target-after window end)))
            titles)
       end)))

  ;; The last of a list of titles, which is the one whose `]` closes the word's
  ;; list (§8 item 9): the list is never empty where this is asked.
  (define (last-title titles)
    (car (reverse titles)))

  ;; One title of a Note word's window (§7): the index its text starts at, the
  ;; index its `]` is at, and the index the run it is drawn on starts at, all in
  ;; the window's own coordinates. Text and run start apart: the word's `Note [`
  ;; is outside the first title's text and inside its run, and so is the `[` of
  ;; a title an `and` joins to it, which the link leaves out (§8 item 9).
  (define-record-type title_span
    (fields from close run)
    (sealed #t))

  ;; The titles a Note word's window holds (§7, §8 item 9): the word's own
  ;; title, and for `Notes [` each further `[title]` an `and` joins to it. Stops
  ;; at the first title that does not close in the window, or that is empty
  ;; (§8 item 7).
  (define (window-titles window plural?)
    (let loop ([pos (string-length (if plural? notes-word note-word))] [found '()])
      (let ([close (search-from "]" window pos)])
        (if close
            (if (string=? (joined-title (substring window pos close)) "")
                (reverse found)
                (let* ([next (if plural? (and-list-start window (+ close 1)) none)]
                       ;; The first title's run holds the word; a later one's
                       ;; starts at the `[` the `and` opened (§8 item 9).
                       [run (if (null? found) 0 (- pos 1))]
                       [span (make-title_span pos close run)])
                  (if next
                      (loop (+ next 1) (cons span found))
                      (reverse (cons span found)))))
            (reverse found)))))

  ;; The index of the `[` that opens the next title of a `Notes [` list, or none
  ;; when the `]` before it is followed by no `and [` (§7, §8 item 9).
  (define (and-list-start window from)
    (let ([word (skip-gaps window from)])
      (if (and (<= (+ word 3) (string-length window))
               (string=? (substring window word (+ word 3)) "and"))
          (let ([open (skip-gaps window (+ word 3))])
            (if (and (< open (string-length window))
                     (char=? (string-ref window open) #\[))
                (some open)
                none))
          none)))

  ;; The run a citation's title is drawn on (§4.3, §7): from the `N` of its
  ;; word — or the `[` of a later title of a list — to just past the `]`, and to
  ;; the word's own line's end when the title runs on to the next, since a link
  ;; and an anchor hold one text (title-run-end).
  (define (title-run number window first-len index span)
    (cs:make-note_run number (+ index (title_span-run span))
                      (+ index (title-run-end (title_span-close span)
                                              (substring window 0 first-len)))))

  ;; What a citation names after its titles (§7), from index end of the window:
  ;; the target the text spells, or none when it spells no `in`.
  (define (target-after window end)
    (let ([rest (skip-gaps window end)])
      (if (and (<= (+ rest 2) (string-length window))
               (string=? (substring window rest (+ rest 2)) "in")
               (< (+ rest 2) (string-length window))
               (gap-char? (string-ref window (+ rest 2))))
          (some (target-of window (skip-gaps window (+ rest 2))))
          none)))

  ;; The target a citation's text spells at index from (§7, §8 item 5): the
  ;; library of an `in (lib)`, the file name of an `in name.sls`, and neither
  ;; for any other word, which is a miss and no guess. A file name carries the
  ;; sentence's punctuation off with it — `in iface.chr:` names `iface.chr` —
  ;; so the word is trimmed before it is read.
  (define (target-of window from)
    (cond
      [(and (< from (string-length window))
            (char=? (string-ref window from) #\())
       (let ([close (group-end window from)])
         (if close
             (make-note_target (group-library window from close) none)
             (make-note_target none none)))]
      [else
       (let ([word (trim-punctuation (word-at window from))])
         (if (source-name? word)
             (make-note_target none (some word))
             (make-note_target none none)))]))

  ;; The index of the `)` that closes the group opening at from, or none when it
  ;; does not close in the window (§7's one `in (` never closed).
  (define (group-end str from)
    (let ([len (string-length str)])
      (let loop ([i (+ from 1)] [depth 1])
        (cond
          [(>= i len) none]
          [(char=? (string-ref str i) #\() (loop (+ i 1) (+ depth 1))]
          [(char=? (string-ref str i) #\))
           (if (= depth 1) (some i) (loop (+ i 1) (- depth 1)))]
          [else (loop (+ i 1) depth)]))))

  ;; The library name a citation's group spells (§5.4), or none for a group with
  ;; no word in it — `in ()` is no library (§8 item 5).
  (define (group-library str from close)
    (let ([parts (split-gaps (substring str (+ from 1) close))])
      (if (null? parts) none (some (cs:make-library_name parts)))))

  ;; The words of str, the gaps between them dropped.
  (define (split-gaps str)
    (let ([len (string-length str)])
      (let loop ([i 0] [from 0] [found '()])
        (cond
          [(= i len)
           (reverse (if (< from i) (cons (substring str from i) found) found))]
          [(gap-char? (string-ref str i))
           (loop (+ i 1) (+ i 1)
                 (if (< from i) (cons (substring str from i) found) found))]
          [else (loop (+ i 1) from found)]))))

  ;; The word str's target starts with at from: what no gap holds, and no `)`
  ;; either, since a citation may stand inside a sentence's brackets (§7).
  (define (word-at str from)
    (let ([len (string-length str)])
      (let loop ([i from])
        (cond
          [(or (>= i len) (gap-char? (string-ref str i))
               (char=? (string-ref str i) #\)))
           (substring str from i)]
          [else (loop (+ i 1))]))))

  ;; word without the punctuation a sentence puts after a name — `,`, `.`, `:`
  ;; and `;` — which is what `in iface.chr:` and `in thunk.sls.` end with (§7).
  (define (trim-punctuation word)
    (let loop ([end (string-length word)])
      (if (and (> end 0)
               (let ([ch (string-ref word (- end 1))])
                 (or (char=? ch #\,) (char=? ch #\.) (char=? ch #\:)
                     (char=? ch #\;))))
          (loop (- end 1))
          (substring word 0 end))))

  ;; Is word the name of a file a citation may point at (§7)? The three
  ;; extensions the run reads — and a `.chr` file is a miss until T07 gives its
  ;; pages the lookup.
  (define (source-name? word)
    (or (ends-with? word ".sls") (ends-with? word ".ss") (ends-with? word ".chr")))

  ;; The index in str of its first character at or after from that is no gap.
  (define (skip-gaps str from)
    (let ([len (string-length str)])
      (let loop ([i from])
        (if (and (< i len) (gap-char? (string-ref str i))) (loop (+ i 1)) i))))

  ;; Is ch one of the characters a citation's words stand apart by (§7): the
  ;; blanks, and the line end between the two lines of a window.
  (define (gap-char? ch)
    (or (blank-char? ch) (char=? ch #\newline)))

  ;; The Note a citation links to, or none (§7), and an `in` is exclusive: with
  ;; a target the lookup is that file's and no other, and with none it is this
  ;; file's Note of the title and then the one Note of that title in the repo,
  ;; which is a guess, as a target only the third step found is (D32). The env
  ;; is read here and nowhere else, so T07's `.chr` citations can lift this
  ;; whole.
  (define (cite-note env path notes citation)
    (let ([title (citation-title citation)]
          [target (citation-target citation)])
      (if target
          (cite-target env path title target)
          (let ([own (note-ref-of title notes)])
            (if own
                (some (make-cited_note path (cs:note_ref-anchor own) none none))
                (repo-note env title))))))

  ;; The Note the file a citation's target names holds under title, or none
  ;; (§7, §8 item 5): a library's file, or a file by name found beside the
  ;; citing one (D17) and, when no directory on the way holds it, as the one
  ;; file of the repo whose name it is (§6.3's third step) — and then the link
  ;; says it is a guess.
  (define (cite-target env path title target)
    (let ([library (note_target-library target)]
          [file (note_target-file target)])
      (cond
        [library (cite-in-file title (library-interface env path library) none)]
        [file
         (let ([beside (interface-beside env path file)])
           (if beside
               (cite-in-file title (some beside) none)
               (cite-in-file title (repo-file env file)
                             (some cs:note_guess_elsewhere))))]
        [else none])))

  ;; The one file of the repo whose name is name, or none (§6.3's third step,
  ;; §7): two files of one name are no answer, as two Notes of one title are
  ;; none, since the resolver cannot say which the writer meant.
  (define (repo-file env name)
    (let ([paths (hashtable-lookup (cs:import_env-by_name env) name)])
      (if (and paths (null? (cdr paths)))
          (path-interface env (car paths))
          none)))

  ;; The Note a file's interface holds under a title, as the one a citation
  ;; links to, or none (§7): a file may define a title twice, and then a
  ;; citation of it is no link, which the third list says.
  (define (cite-in-file title iface guess)
    (if iface
        (let ([note (note-ref-of title (cs:interface-notes iface))])
          (if note
              (some (make-cited_note (cs:interface-path iface)
                                     (cs:note_ref-anchor note)
                                     (cs:interface-library iface) guess))
              none))
        none))

  ;; The one Note of the repo whose title is title, as a guess (§7, D32), or
  ;; none: a title two files hold is no link, since the resolver cannot say
  ;; which one the writer meant.
  (define (repo-note env title)
    (let ([notes (hashtable-lookup (cs:import_env-notes env) title)])
      (cond
        [(not notes) none]
        [(pair? (cdr notes)) none]
        [else
         (let ([note (car notes)])
           (some (make-cited_note (cs:note_ref-path note) (cs:note_ref-anchor note)
                                  (note-library env (cs:note_ref-path note))
                                  (some cs:note_guess_elsewhere))))])))

  ;; The library the file at path declares, or none for a program (§5.2, §7).
  (define (note-library env path)
    (let ([iface (path-interface env path)])
      (if iface (cs:interface-library iface) none)))

  ;; The Note of a title among a file's Notes, or none (§7): exactly one settles
  ;; it, since two of one title are two entries and a citation cannot say which.
  (define (note-ref-of title notes)
    (let ([found (filter (lambda (note) (string=? (cs:note_ref-title note) title))
                         notes)])
      (if (and (pair? found) (null? (cdr found))) (some (car found)) none)))

  ;; A file's own Notes as the index holds them (§7): the title each defines,
  ;; the file it is in, and the anchor that title is written at, in file order.
  ;; The same records file-interface hands the index, so a page's own citations
  ;; and another file's reach the same anchors.
  (define (note-refs path declarations)
    (let loop ([rest declarations] [found '()])
      (cond
        [(null? rest) (reverse found)]
        [else
         (let ([def (car rest)])
           (loop (cdr rest)
                 (if (note-kind? (cs:definition-kind def))
                     (cons (cs:make-note_ref (cs:definition-name def) path
                                             (cs:definition-anchor def))
                           found)
                     found)))])))

  ;; The line a site's name is on (§7): the token's own, or the line of the
  ;; comment a run's word is on.
  (define (occurrence-line occ)
    (let ([tok (cs:occurrence-token occ)]
          [run (role-run (cs:occurrence-role occ))])
      (if run (+ (cs:token-line tok) (cs:note_run-line run)) (cs:token-line tok))))

  ;; The run of its token's text a role stands for, or none for a role that
  ;; stands for its token whole (§4.3, §7): a Note's title, and a citation's
  ;; word — with the line of the comment it is on, which §7 lets a citation
  ;; choose and a Note never does. Exported because the page's own walk asks it,
  ;; and a second answer could draw a run the resolver did not make.
  (define (role-run role)
    (match role
      [(cs:definition_name def)
       (match (cs:definition-kind def)
         [(cs:def_note run) (some run)]
         [else none])]
      [(cs:citation _ _ _ _ run) (some run)]
      [(cs:citation_miss _ run) (some run)]
      [else none]))

  ;; Does this site stand for a run of its token's text (§4.3, §7)?
  (define (run-site? site)
    (some? (role-run (cs:occurrence-role site))))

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

  ;; One file's resolution in progress: the first definition per name, how
  ;; far pass 2 has got into pass 1's definitions, the sites found so far
  ;; (newest first), what the file's imports can be looked up in and where
  ;; the file stands, the names its imports have brought in so far (§5.2:
  ;; an `(import ...)` counts from where it is), and how far pass 2 has got
  ;; into the export list's def_exports.
  (define-record-type walk
    (fields firsts (mutable rest) (mutable occurrences) env path
            (mutable imports) (mutable exports))
    (sealed #t))

  ;; The def_export definition of the next name the export list holds that
  ;; the file does not define, the cursor moved past it, or none when it is
  ;; spent. Pass 2 meets the export list's tokens in the order pass 1's
  ;; entries read them, and pass 1 reads the export list of the file's own
  ;; library alone, so the export list of a `library` form after another form
  ;; finds the cursor empty, which is no crash but no def_export either
  ;; (D41).
  (define (next-export! w)
    (let ([rest (walk-exports w)])
      (if (null? rest)
          none
          (begin
            (walk-exports-set! w (cdr rest))
            (some (car rest))))))

  ;; The names the file has imported so far, and one import form's more.
  ;; The names of the earlier forms stay in front: the first import of a
  ;; name is the one the resolver takes.
  (define (add-imports! w more)
    (let ([so-far (walk-imports w)])
      (walk-imports-set! w (cs:make-imported_names
                            (cat (cs:imported_names-names so-far)
                                 (cs:imported_names-names more))
                            (cat (cs:imported_names-open so-far)
                                 (cs:imported_names-open more))
                            (cat (cs:imported_names-excluded so-far)
                                 (cs:imported_names-excluded more))))
      w))

  ;; first's elements in front of more's: one cons per element, and no
  ;; append, since a form adds to what the forms before it brought in (§13).
  (define (cat first more)
    (let loop ([rest (reverse first)] [acc more])
      (cond
        [(null? rest) acc]
        [else (loop (cdr rest) (cons (car rest) acc))])))

  ;; The imports a file starts with: none.
  (define (no-imports)
    (cs:make-imported_names '() '() '()))

  ;; One site more. A walk returns the record, so the walks chain.
  (define (add-occurrence! w role tok)
    (walk-occurrences-set! w (cons (cs:make-occurrence role tok)
                                   (walk-occurrences w)))
    w)

  ;; One name a form binds: the name, and the token it is written at. A
  ;; record's constructor is written nowhere but at the record's own name, so
  ;; the two are apart, as a definition's are (§5.3, D35).
  (define-record-type bound_name
    (fields name token)
    (sealed #t))

  ;; The binders of some name tokens: a token's text is the name, which is
  ;; every binder but a body record's own (§5.3).
  (define (binders-of toks)
    (map (lambda (tok) (make-bound_name (cs:token-text tok) tok)) toks))

  ;; The binder sites of some names, in the order given.
  (define (add-binders! w binders)
    (let loop ([rest binders] [w w])
      (cond
        [(null? rest) w]
        [else (loop (cdr rest) (bind! w (car rest)))])))

  ;; One binder site.
  (define (bind! w binder)
    (let ([tok (bound_name-token binder)])
      (add-occurrence! w (cs:make-binder (cs:make-binding
                                          tok (bound_name-name binder)))
                       tok)))

  ;; The environment with the given names in front, the last one innermost.
  (define (env-with env binders)
    (let loop ([rest binders] [env env])
      (cond
        [(null? rest) env]
        [else (loop (cdr rest)
                    (cons (pair (bound_name-name (car rest))
                                (cs:make-binding (bound_name-token (car rest))
                                                 (bound_name-name (car rest))))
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

  ;;; Pass 2: the header and the body

  ;; A file's forms: the header of a leading library, then the top level,
  ;; each form resolved with every top-level definition in scope. An
  ;; `(import ...)` form's names come into scope from there on (§5.2), and
  ;; a library's header is where its own imports stand.
  (define (walk-toplevel! w forms)
    (let loop ([rest forms] [w w])
      (cond
        [(null? rest) w]
        [(head-named? (car rest) "library")
         (loop (cdr rest) (walk-header! w (car rest)))]
        [(head-named? (car rest) "import") (loop (cdr rest) (walk-import! w (car rest)))]
        [else (loop (cdr rest) (walk-top! w (car rest)))])))

  ;; The header of a library (spec §5.2, §5.4): `library` is a keyword, the
  ;; identifiers of the library's own name are library_ref, an exported
  ;; name is the site of the file's definition of it or of the export
  ;; list's own (def_export), its imports come into scope, and the forms
  ;; after the header are the library's body.
  (define (walk-header! w form)
    (let ([items (group-items form)])
      (match items
        [(cons head rest)
         (let ([w (walk-keyword! w head)])
           (match rest
             [(cons name-form header)
              (let ([w (walk-library-name! w name-form)])
                (let loop ([rest header] [w w])
                  (cond
                    [(null? rest) w]
                    [(head-named? (car rest) "export")
                     (loop (cdr rest) (walk-export! w (car rest)))]
                    [(head-named? (car rest) "import")
                     (loop (cdr rest) (walk-import! w (car rest)))]
                    [else (walk-toplevel! w rest)])))]
             [() w]))]
        [() w])))

  ;; The export group of a header (spec §5.4): `export` is a keyword, and
  ;; each name it lists is a use of the file's definition of it, or the
  ;; name of an export the file does not define.
  (define (walk-export! w form)
    (let ([items (group-items form)])
      (match items
        [(cons head rest)
         (let loop ([rest rest] [w (walk-keyword! w head)])
           (cond
             [(null? rest) w]
             [else
              (let ([tok (identifier-token-of (car rest))])
                (loop (cdr rest) (if tok (walk-export-name! w tok) w)))]))]
        [() w])))

  ;; One name of an export list: the site of the file's definition when it
  ;; has one, the def_export the export list mints when pass 1 minted one,
  ;; and no site at all for a name that is neither — the export list of a
  ;; `library` form that is not the file's own, whose names the file does not
  ;; define and whose def_exports are no file's (D41).
  (define (walk-export-name! w tok)
    (let ([def (lookup-top w (cs:token-text tok))])
      (if def
          (add-occurrence! w (cs:make-top def) tok)
          (let ([export-def (next-export! w)])
            (if export-def
                (add-occurrence! w (cs:make-definition_name export-def) tok)
                w)))))

  ;; An `(import ...)` form (spec §5.2, §5.4): `import` and the set words
  ;; are keywords, the identifiers of each library name are library_ref,
  ;; and the names it brings in are in scope from here on.
  (define (walk-import! w form)
    (let* ([items (group-items form)]
           [w (match items
                [(cons head rest) (walk-specs! (walk-keyword! w head) rest)]
                [() w])]
           [more (import-bindings (walk-env w) (walk-path w) form)])
      (add-imports! w more)))

  ;; The specs of an import form, in order.
  (define (walk-specs! w forms)
    (let loop ([rest forms] [w w])
      (cond
        [(null? rest) w]
        [else (loop (cdr rest) (walk-spec! w (car rest)))])))

  ;; One import spec: a set word is a keyword with the spec it wraps after
  ;; it, and anything else is a library name. The names an `only`, `except`
  ;; or `rename` set spells are uses of the library's definitions (§5.4); a
  ;; prefix is no name and a `for`'s levels name a phase.
  (define (walk-spec! w form)
    (match (group-items form)
      [(cons head rest)
       (match head
         [(cs:atom tok)
          (if (and (identifier-token? tok) (set-word? (cs:token-text tok)))
              (let ([w (walk-keyword! w head)])
                (match rest
                  [(cons inner more)
                   (walk-set-names! (walk-spec! w inner) (cs:token-text tok) inner more)]
                  [() w]))
              (walk-library-name! w form))]
         [else (walk-library-name! w form)])]
      [() w]))

  ;; The names a set spells, each a use of the library's definition of it, or
  ;; unresolved when the library has a file and exports no such name (§5.4,
  ;; §4.7).
  (define (walk-set-names! w word form more)
    (let ([library (base-library form)])
      (if library
          (cond
            [(string=? word "rename") (walk-renamings! w library more)]
            [(or (string=? word "only") (string=? word "except"))
             (walk-set-list! w library more)]
            [else w])
          w)))

  ;; The names of an `only` or an `except` set.
  (define (walk-set-list! w library forms)
    (let loop ([rest forms] [w w])
      (cond
        [(null? rest) w]
        [else
         (let ([tok (identifier-token-of (car rest))])
           (loop (cdr rest)
                 (if tok
                     (add-occurrence! w (set-role w library (cs:token-text tok)) tok)
                     w)))])))

  ;; The pairs of a `rename` set: a pair names the library's old name twice,
  ;; once as the name the set drops and once as the name the file goes on to
  ;; use, so both take that name's role (§5.4).
  (define (walk-renamings! w library forms)
    (let loop ([rest forms] [w w])
      (cond
        [(null? rest) w]
        [else
         (let* ([tokens (rename-tokens (car rest))]
                [from (car tokens)])
           (cond
             [(not from) (loop (cdr rest) w)]
             [else
              (let ([role (set-role w library (cs:token-text from))])
                (loop (cdr rest)
                      (fold-left (lambda (w tok)
                                   (if tok (add-occurrence! w role tok) w))
                                 w tokens)))]))])))

  ;; The two name tokens of a `rename` pair, the old name first, each none
  ;; when the pair holds no such name.
  (define (rename-tokens form)
    (let ([items (group-items form)])
      (cond
        [(null? items) (list none none)]
        [(null? (cdr items)) (list (identifier-token-of (car items)) none)]
        [else (list (identifier-token-of (car items))
                    (identifier-token-of (car (cdr items))))])))

  ;; The library a spec takes its names from: the set words wrap it, and a
  ;; spec that names no library has none.
  (define (base-library form)
    (match (group-items form)
      [(cons head rest)
       (let ([word (atom-name head)])
         (cond
           [(and word (set-word? word))
            (match rest
              [(cons inner _) (base-library inner)]
              [() none])]
           [else (form->library-name form)]))]
      [() none]))

  ;; What a name a set spells is (§5.4, §4.7): the library's definition of
  ;; it, the library itself when it has no file in the repo, and unresolved
  ;; when it has one and exports no such name. A schema library's names are
  ;; §6.4's (§5.5), so a name it generates is the role a use of it is, and a
  ;; name it has not is nobody's — `sx` has no `loc`, so a set that renames one
  ;; renames nothing.
  (define (set-role w library name)
    (let ([names (library-bindings (walk-env w) (walk-path w) library)])
      (cond
        [(not names) (cs:make-external library)]
        [(null? names) cs:unresolved]
        [else
         (let ([entry (entry-named names name)])
           (if entry (role-of-entry entry) cs:unresolved))])))

  ;; The text of a form that is the atom of a name, or none.
  (define (atom-name form)
    (let ([tok (identifier-token-of form)])
      (if tok (some (cs:token-text tok)) none)))

  ;; Is str one of the words an import spec is a set of (§5.4)?
  (define (set-word? str)
    (or (string=? str "only") (string=? str "except")
        (string=? str "prefix") (string=? str "rename")
        (string=? str "for")))

  ;; The identifiers of a library name (spec §5.4): each is a library_ref
  ;; with the library and the file the index has for it, so that two
  ;; libraries are told apart on the page and both are told apart from a
  ;; name.
  (define (walk-library-name! w form)
    (let ([library (form->library-name form)])
      (if library
          (let ([file (library-source-file (walk-env w) (walk-path w) library)])
            (let loop ([rest (library-name-forms form)] [w w])
              (cond
                [(null? rest) w]
                [else
                 (let ([tok (identifier-token-of (car rest))])
                   (loop (cdr rest)
                         (if tok
                             (add-occurrence! w (cs:make-library_ref library file) tok)
                             w)))])))
          w)))


  ;; tok as a keyword site.
  (define (walk-keyword! w form)
    (let ([tok (identifier-token-of form)])
      (if tok (add-occurrence! w cs:keyword tok) w)))

  ;; The token of a form that is the atom of a name, or none.
  (define (identifier-token-of form)
    (match form
      [(cs:atom tok) (if (identifier-token? tok) (some tok) none)]
      [else none]))

  ;; One top-level form (spec §5.3): one of the five forms that mint
  ;; definitions mints them and scopes what it binds; anything else is an
  ;; expression.
  (define (walk-top! w form)
    (if (definition-form? form)
        (walk-minted! w form)
        (walk-expr! w '() form)))

  ;; The site of every name the form mints, in the order pass 1 made them,
  ;; and then the parts of the form that are not names. The definitions come
  ;; from pass 1's list, which pass 2 walks in step.
  (define (walk-minted! w form)
    (walk-form-parts! (site-minted! w (form-minted form)) '() form))

  ;; One definition_name site per minted name, the cursor moved past each.
  ;; Two of a record's names may share the token they are written at, so a
  ;; token can hold more than one site (§5.3, D35).
  (define (site-minted! w minted)
    (let loop ([rest minted] [w w])
      (cond
        [(null? rest) w]
        [else
         (let ([def (next-definition! w)])
           (loop (cdr rest)
                 (add-occurrence! w (cs:make-definition_name def)
                                  (minted-token (car rest)))))])))

  ;; The parts of a definition form that are not names (spec §5.3): the head
  ;; is a keyword, a value is an expression, a record's and a condition's
  ;; other parts are keywords and one use, and a `define-syntax`'s body is
  ;; nothing at all. Used at the top level after the definition sites, and in
  ;; a body after the binders.
  (define (walk-form-parts! w env form)
    (let* ([items (group-items form)]
           [head (if (pair? items) (atom-token (car items)) none)]
           [w (if head (add-occurrence! w cs:keyword head) w)]
           [args (form-items-after-head form)])
      (cond
        [(define-form? form) (walk-define-parts! w env args)]
        [(head-named? form "define-values") (walk-forms! w env (after-n args 1))]
        [(head-named? form "define-syntax") w]
        [(head-named? form "define-record-type") (walk-record-parts! w env args)]
        [(head-named? form "define-condition-type") (walk-condition-parts! w env args)]
        [else (walk-forms! w env args)])))

  ;; A define's value: the function shape binds its formals and its body is a
  ;; body; the variable shape resolves one expression.
  (define (walk-define-parts! w env args)
    (if (and (pair? args) (pair? (cdr args)))
        (walk-define-after! w env (car args) (cdr args))
        w))

  ;; A record's parts that are not names: `fields` and the `mutable` and
  ;; `immutable` of a field spec, `sealed`, `nongenerative` and `parent` are
  ;; keywords (§5.3), and a parent's name is a use of another record. The
  ;; name spec, the first item, is the record's own name and no clause of its.
  (define (walk-record-parts! w env args)
    (let loop ([rest (after-n args 1)] [w w])
      (cond
        [(null? rest) w]
        [else (loop (cdr rest) (walk-record-clause! w env (car rest)))])))

  ;; One clause of a record: its head is a keyword, a parent's name is a use,
  ;; and a field spec's `mutable` or `immutable` is a keyword too. A
  ;; `(protocol ...)` clause is dropped whole, its parts and its head read as
  ;; what it writes: §5.3 makes the clause heads keywords and nothing else of
  ;; a clause a name.
  (define (walk-record-clause! w env clause)
    (let ([items (group-items clause)])
      (if (pair? items)
          (let* ([head (atom-token (car items))]
                 [w (if head (add-occurrence! w cs:keyword head) w)])
            (cond
              [(head-named? clause "fields")
               (fold-left (lambda (w spec) (walk-field-spec! w spec))
                          w (cdr items))]
              [(head-named? clause "parent") (walk-forms! w env (cdr items))]
              [else w]))
          w)))

  ;; One field spec's `mutable` or `immutable`: a keyword, and the names it
  ;; gives are the definitions pass 1 minted.
  (define (walk-field-spec! w spec)
    (let ([items (group-items spec)])
      (if (pair? items)
          (let ([head (atom-token (car items))])
            (if head (add-occurrence! w cs:keyword head) w))
          w)))

  ;; A condition's parts that are not names (spec §5.3): the parent, the
  ;; second item, is a use of a condition of the importing library.
  (define (walk-condition-parts! w env args)
    (let ([tokens (after-n args 1)])
      (if (pair? tokens) (walk-expr! w env (car tokens)) w)))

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
  ;; for the rest of the body; an expression sees the runs before it. A
  ;; record, a condition, a syntax and a set of values are definitions too,
  ;; and their names bind the same way.
  (define (walk-body! w env forms)
    (let loop ([rest forms] [env env] [w w])
      (cond
        [(null? rest) w]
        [(definition-form? (car rest))
         (let-values ([(defines after) (split-defines rest)])
           (let* ([binders (body-definition-binders defines)]
                  [w (add-binders! w binders)]
                  [inner (env-with env binders)]
                  [w (walk-body-definitions! w inner defines)])
             (loop after inner w)))]
        [else (loop (cdr rest) env (walk-expr! w env (car rest)))])))

  ;; The run of internal definitions that starts a body's remaining forms,
  ;; and the forms after the run.
  (define (split-defines forms)
    (let loop ([rest forms] [defines '()])
      (cond
        [(null? rest) (values (reverse defines) '())]
        [(definition-form? (car rest)) (loop (cdr rest) (cons (car rest) defines))]
        [else (values (reverse defines) rest)])))

  ;; The names the run binds, in order: a define's name, a set of values'
  ;; names, a syntax's, and a record's or a condition's, each with the token
  ;; it is written at. A body record's constructor is written at the record's
  ;; own name, so the two are no more one here than at the top level (§5.3,
  ;; D35, G7).
  (define (body-definition-binders defines)
    (apply append
           (map (lambda (form)
                  (map (lambda (m)
                         (make-bound_name (minted-name m) (minted-token m)))
                       (form-minted form)))
                defines)))

  ;; The parts of a body's internal definitions, all in the extended env. A
  ;; body's own definitions mint no definition: they bind, and their sites
  ;; are the binders above.
  (define (walk-body-definitions! w env defines)
    (let loop ([rest defines] [w w])
      (cond
        [(null? rest) w]
        [else (loop (cdr rest) (walk-form-parts! w env (car rest)))])))

  ;;; Forms with binders

  ;; (lambda formals body ...) (spec §5.3).
  (define (walk-lambda! w env args)
    (if (null? args)
        w
        (walk-lambda-body! w env (formals-names (car args)) (cdr args))))

  ;; A lambda body, from a lambda, a define's function shape or a
  ;; case-lambda clause: bind the names of the formals, then walk the body.
  (define (walk-lambda-body! w env names body)
    (let* ([binders (binders-of names)]
           [w (add-binders! w binders)])
      (walk-body! w (env-with env binders) body)))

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
               [binders (binders-of (binding-names pairs))]
               [w (add-binders! w binders)]
               [w (walk-inits! w env pairs)]
               [loop (binders-of (formals-names name))]
               [w (add-binders! w loop)])
          (walk-body! w (env-with (env-with env binders) loop) (cdr args)))))

  ;; A let-like form's bindings and body: the binders, then the values
  ;; outside them, then the body inside them.
  (define (walk-bindings-body! w env pairs body)
    (let* ([binders (binders-of (binding-names pairs))]
           [w (add-binders! w binders)]
           [w (walk-inits! w env pairs)])
      (walk-body! w (env-with env binders) body)))

  ;; let*: each value in the environment of the pairs before it (spec
  ;; §5.3). let*-values is the same, one binding pair per formals list.
  (define (walk-let*! w env args)
    (if (null? args)
        w
        (let loop ([rest (binding-pairs (car args))] [env env] [w w])
          (cond
            [(null? rest) (walk-body! w env (cdr args))]
            [else
             (let* ([binders (binders-of (init-names (car rest)))]
                    [w (walk-init! w env (car rest))]
                    [w (add-binders! w binders)])
               (loop (cdr rest) (env-with env binders) w))]))))

  ;; letrec and letrec*: every name is in scope for every value and for the
  ;; body (spec §5.3).
  (define (walk-letrec! w env args)
    (if (null? args)
        w
        (let* ([pairs (binding-pairs (car args))]
               [binders (binders-of (binding-names pairs))]
               [w (add-binders! w binders)]
               [inner (env-with env binders)]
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
               (let* ([binders (binders-of (formals-names (car items)))]
                      [w (add-binders! w binders)]
                      [inner (env-with env binders)])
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

  ;; One clause of a cond or a guard: an else or => head is a keyword, the
  ;; `=>` after a test is one too, and the other items are expressions.
  (define (walk-clause! w env clause)
    (match clause
      [(cs:group _ items _)
       (if (pair? items)
           (let-values ([(w body) (walk-arrow! (walk-clause-head! w env (car items))
                                               env (cdr items))])
             (walk-forms! w env body))
           w)]
      [(cs:atom _) (walk-clause-head! w env clause)]
      [(cs:quoted _ _) (walk-expr! w env clause)]))

  ;; The `=>` of a clause: a keyword when it stands in the second place of the
  ;; clause and nothing binds that name (§5.3). Gives the items the body walk
  ;; takes, which leave it out when it is one.
  (define (walk-arrow! w env items)
    (let ([tok (if (pair? items) (atom-token (car items)) none)])
      (if (and tok (string=? (cs:token-text tok) "=>")
               (not (bound? w env "=>")))
          (values (add-occurrence! w cs:keyword tok) (cdr items))
          (values w items))))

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

  ;; Does the file bind name here, locally or at the top level? §5.3: a form
  ;; head is a keyword only when nothing binds that name. An import does not
  ;; count, and must not: `(vhc match)` exports the syntax `match`, so a
  ;; name it brings in would stop `match` from being a keyword and every
  ;; pattern atom would become a use. The imports decide a use's role only.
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

  ;; One case clause: else is a keyword, the keys are data, a `=>` after them
  ;; is a keyword, and the body is expressions.
  (define (walk-case-clause! w env clause)
    (match clause
      [(cs:group _ items _)
       (if (pair? items)
           (let-values ([(w body) (walk-arrow! (walk-case-keys! w env (car items))
                                               env (cdr items))])
             (walk-forms! w env body))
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
      [(cs:quoted mark inner)
       (let ([kind (cs:token-kind mark)])
         (cond
           [(cs:quasiquote_mark? kind) (walk-quasiquote! w env inner 1)]
           [(or (cs:unquote_mark? kind) (cs:unquote_splice_mark? kind))
            (walk-expr! w env inner)]
           [else w]))]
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
            (if def (cs:make-top def) (import-role w name))))))

  ;; A name the file itself does not bind: the library's definition of one an
  ;; import brings in (§5.4), a name §6.4 generates for a schema module
  ;; (§5.5), a library with no file in the repo (§4.7), or unresolved when no
  ;; import of the file claims it.
  (define (import-role w name)
    (let ([owner (import-owner (walk-imports w) name)])
      (if owner
          (role-of-entry owner)
          (let ([builtin (builtin-library (walk-env w) (walk-imports w) name)])
            (if builtin (cs:make-external builtin) cs:unresolved)))))

  ;; The role an entry of a library's names is (§5.4, §5.5): a definition of a
  ;; library with a file, a generated name of a schema module, or the library
  ;; itself when it has neither (§4.7). The one place the three become roles,
  ;; so that a use and a name a set spells answer alike.
  (define (role-of-entry entry)
    (match entry
      [(cs:imported_from _ library path anchor)
       (cs:make-imported library path anchor)]
      [(cs:imported_generated _ library path anchor label guess)
       (cs:make-generated library path anchor label guess)]
      [(cs:imported_outside _ library) (cs:make-external library)]))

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

  ;; The items of a form whose head is a keyword, one form at a time. A form
  ;; with binders of its own goes to its walker below: a lambda, a `let` and
  ;; its siblings, `guard`, `parameterize`, `cond`, `case`, `match`, `do`,
  ;; and the record, condition and values forms, whose names pass 1 mints and
  ;; whose parts this pass walks. `quote` and `quasiquote` lose their parts,
  ;; their contents being data, and an `unquote` outside a quasiquote is no
  ;; call but its contents expressions (§5.3). Everything else is a call: its
  ;; items are expressions.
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
        [(string=? name "quasiquote")
         (if (pair? args) (walk-quasiquote! w env (car args) 1) w)]
        ;; An unquote outside a quasiquote is no call: what it holds is an
        ;; expression (spec §5.3).
        [(string=? name "unquote") (walk-forms! w env args)]
        [(string=? name "unquote-splicing") (walk-forms! w env args)]
        [(string=? name "do") (walk-do! w env args)]
        ;; A definition form in a body: its names bound above, its parts here.
        [(string=? name "define-record-type") (walk-record-parts! w env args)]
        [(string=? name "define-condition-type") (walk-condition-parts! w env args)]
        [(string=? name "define-values") (walk-forms! w env (after-n args 1))]
        [(string=? name "define-syntax") w]
        [(string=? name "meta-cond") w]
        [(string=? name "library") w]
        [(string=? name "import") w]
        [else (walk-forms! w env args)])))

  ;; (match e clause ...) (spec §5.3): the scrutinee is an expression, and a
  ;; clause's pattern binds its variables in that clause's body alone, with no
  ;; use of its own — a pattern variable read as a use would link to a
  ;; top-level definition of the same name — and the clause's body is an
  ;; expression.
  (define (walk-match! w env args)
    (if (null? args)
        w
        (let loop ([rest (cdr args)] [w (walk-expr! w env (car args))])
          (cond
            [(null? rest) w]
            [else (loop (cdr rest) (walk-match-clause! w env (car rest)))]))))

  ;; One match clause (spec §5.3): the variables of its pattern bind in its
  ;; own body only, and its body is expressions.
  (define (walk-match-clause! w env clause)
    (match clause
      [(cs:group _ items _)
       (if (pair? items)
           (let-values ([(w names) (walk-pattern! w env (car items))])
             (let* ([binders (binders-of names)]
                    [w (add-binders! w binders)])
               (walk-forms! w (env-with env binders) (cdr items))))
           w)]
      [else w]))

  ;; A match pattern (spec §5.3): a variable binds, `_` skips a field without
  ;; binding, `else` is the clause word, `()` and the `cons` and `pair` heads
  ;; are keywords, any other `(C p ...)` head is a name the file defines or a
  ;; constructor's name an import brings in (D44) — and a quoted form is
  ;; data. Gives the pattern's binder tokens in the order they are written.
  (define (walk-pattern! w env form)
    (match form
      [(cs:atom tok)
       (cond
         [(not (identifier-token? tok)) (values w '())]
         [(string=? (cs:token-text tok) "_") (values w '())]
         [(clause-keyword? w env tok)
          (values (add-occurrence! w cs:keyword tok) '())]
         [else (values w (list tok))])]
      [(cs:quoted _ _) (values w '())]
      [(cs:group _ items _) (walk-pattern-group! w env items)]))

  ;; A group pattern: its head decides what the items are. A group with no
  ;; item is the null pattern and holds no name at all.
  (define (walk-pattern-group! w env items)
    (cond
      [(null? items) (values w '())]
      [else
       (let ([tok (head-token (car items))])
         (if (not tok)
             (walk-patterns! w env items)
             (let ([text (cs:token-text tok)])
               (cond
                 [(or (string=? text "cons") (string=? text "pair"))
                  (let-values ([(w names) (walk-patterns! w env (cdr items))])
                    (values (add-occurrence! w cs:keyword tok) names))]
                 [(or (string=? text "quote") (string=? text "quasiquote"))
                  (values w '())]
                 [else
                  (let-values ([(w names) (walk-patterns! w env (cdr items))])
                    (values (add-occurrence! w (pattern-head-role w text) tok)
                            names))]))))]))

  ;; The role of a pattern head (spec §5.3, §6.4, D44): the file's own
  ;; top-level definition of the name, else the name a `(ychr ground-types M)`
  ;; import brings in — a constructor's own name, which its library offers —
  ;; else unresolved. A name a form takes whole is no such name and no local
  ;; binding is asked either: a head is a constructor's, so `list` is
  ;; `(chezscheme)`'s and stays a gap. The env's option is unwrapped before the
  ;; match, since the type checker narrows an `if` and not an option.
  (define (pattern-head-role w text)
    (let ([def (lookup-top w text)])
      (if def
          (cs:make-top def)
          (let ([owner (import-owner (walk-imports w) text)])
            (if owner
                (match owner
                  [(cs:imported_generated _ _ _ _ _ _) (role-of-entry owner)]
                  [else cs:unresolved])
                cs:unresolved)))))

  ;; The binder tokens of a list of patterns, in order, and the sites its
  ;; heads and clause words take.
  (define (walk-patterns! w env forms)
    (let loop ([rest forms] [names '()] [w w])
      (cond
        [(null? rest) (values w (reverse names))]
        [else
         (let-values ([(w more) (walk-pattern! w env (car rest))])
           (loop (cdr rest) (append (reverse more) names) w))])))

  ;; A quasiquote's contents (spec §5.3): data, except the parts an unquote
  ;; hands back, which are expressions. One level of nesting less for an
  ;; unquote, one more for a quasiquote inside, and only depth one is code.
  (define (walk-quasiquote! w env form depth)
    (match form
      [(cs:atom _) w]
      [(cs:group _ items _)
       (let ([head (if (pair? items) (atom-token (car items)) none)])
         (cond
           [(and head (unquote-name? (cs:token-text head)))
            (if (= depth 1)
                (walk-forms! w env (cdr items))
                (walk-quasiquote-items! w env (cdr items) (- depth 1)))]
           [(and head (string=? (cs:token-text head) "quasiquote"))
            (walk-quasiquote-items! w env (cdr items) (+ depth 1))]
           [else (walk-quasiquote-items! w env items depth)]))]
      [(cs:quoted mark inner)
       (let ([kind (cs:token-kind mark)])
         (cond
           [(cs:quasiquote_mark? kind) (walk-quasiquote! w env inner (+ depth 1))]
           [(or (cs:unquote_mark? kind) (cs:unquote_splice_mark? kind))
            (if (= depth 1)
                (walk-expr! w env inner)
                (walk-quasiquote! w env inner (- depth 1)))]
           [else w]))]))

  ;; Is name an unquote word?
  (define (unquote-name? name)
    (or (string=? name "unquote") (string=? name "unquote-splicing")))

  ;; Every form of a quasiquote at one depth, in order.
  (define (walk-quasiquote-items! w env forms depth)
    (let loop ([rest forms] [w w])
      (cond
        [(null? rest) w]
        [else (loop (cdr rest) (walk-quasiquote! w env (car rest) depth))])))

  ;; (do ((var init step ...) ...) (test result ...) body ...) (spec §5.3):
  ;; a var is a binder, its init is an expression outside the binders, its
  ;; step is one inside them, and the test, the results and the body are
  ;; expressions inside them.
  (define (walk-do! w env args)
    (if (null? args)
        w
        (let* ([pairs (binding-pairs (car args))]
               [binders (binders-of (binding-names pairs))]
               [inner (env-with env binders)]
               [w (walk-inits! w env pairs)]
               [w (walk-do-steps! w inner pairs)]
               [w (add-binders! w binders)]
               [test (after-n args 1)])
          (let ([w (if (pair? test)
                       (walk-forms! w inner (group-items (car test)))
                       w)])
            (walk-body! w inner (after-n args 2))))))

  ;; The step expressions of a do loop's bindings, each in the loop's own
  ;; scope.
  (define (walk-do-steps! w env pairs)
    (let loop ([rest pairs] [w w])
      (cond
        [(null? rest) w]
        [else
         (let ([items (group-items (car rest))])
           (loop (cdr rest)
                 (if (pair? (after-n items 2))
                     (walk-forms! w env (after-n items 2))
                     w)))])))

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
          "unquote" "unquote-splicing"
          "only" "except" "prefix" "rename" "for"))

  ;; Is name one of them?
  (define (keyword-name? name)
    (some? (memp (lambda (k) (string=? k name)) keyword-names)))

  ;;; The result

  ;; A file's definitions and name sites, or none for a file the reader
  ;; gave up on (spec §5.3): a broken page is no file with no definitions.
  ;; env is what the file's imports are looked up in (§5.4) and path is
  ;; where the file stands in the repo, which is where its library lookup
  ;; starts (D17). The export list's def_exports come first: a header is
  ;; before the body it heads. The Notes stand among the definitions at their
  ;; comments' positions (Note [A Note is a declaration and no definition] in
  ;; (ychr ground-types cx_scheme)), and every citation a comment holds is a
  ;; name site of its own (Note [A citation is a use of a Note], there).
  (define (resolve-file env path result)
    (match result
      [(cs:read_ok read-tokens read-forms)
       (let* ([forms (without-datum-comments read-forms)]
              [body (body-of forms)]
              [notes (note-minted read-tokens)]
              [top (collect-top-level
                    (merge-by-position (body-minted body) notes))]
              [declarations (reverse (top-level-declarations top))]
              [definitions (reverse (top-level-definitions top))]
              [exports (export-definitions
                        (export-entries (header-exports (file-header forms))
                                        (definition-names definitions)))]
              [w (walk-toplevel!
                  (make-walk (top-level-firsts top) definitions '() env path
                             (no-imports) exports)
                  forms)])
         (some (cs:make-resolved
                (append exports declarations)
                (in-order (append (walk-occurrences w)
                                  (note-occurrences declarations)
                                  (citation-occurrences
                                   env path (note-refs path declarations)
                                   read-tokens))))))]
      [(cs:read_failed _) none]))

  ;; The names of a file's top-level definitions, in file order. The name,
  ;; not the token's text: a record's constructor is written at the record's
  ;; own name (§5.3, D35).
  (define (definition-names definitions)
    (map (lambda (def) (cs:definition-name def)) definitions))

  ;;; What the references pages are built from

  ;; The uses of definitions one file's resolution holds, as the records the
  ;; references pages are built from (spec §8, §10 step 2): a use of a top-level
  ;; definition of the file, of an imported one, or of a name a schema generates
  ;; (§5.5) — in site order, each with the file its definition is in, the anchor
  ;; of that definition, its line and the text of that line. A local binder has
  ;; no entry (§8), so it is left out. An `exp:` anchor is kept, and the
  ;; references pages decide what to do with it (cx_page's Note [A use is what
  ;; the references pages need]). A citation is a use too, of the Note it names,
  ;; and its line is the line of its comment the word is on (Note [A citation is
  ;; a use of a Note]). lines is the file's, and the sites are in (line, col)
  ;; order, so one cursor over the lines serves them all.
  (define (file-uses path lines resolved)
    (let loop ([rest (cs:resolved-occurrences resolved)]
               [cursor lines]
               [cursor-line 1]
               [done '()])
      (cond
        [(null? rest) (cx:make-file_uses path (reverse done))]
        [else
         (let ([line (occurrence-line (car rest))])
           (let-values ([(text from-here)
                         (line-and-rest cursor (+ 1 (- line cursor-line)))])
             (let ([use (role->use path (cs:occurrence-role (car rest)) line text)])
               (loop (cdr rest) from-here line
                     (if use (cons use done) done)))))])))

  ;; The use one name site is, or none for a site that is no use (spec §5.5,
  ;; §8): the anchor the definition it names is written at, and the file that
  ;; definition is in — this file's, the one an import names, or a schema
  ;; module's.
  (define (role->use path role line text)
    (match role
      [(cs:top def) (some (cx:make-use path (cs:definition-anchor def) line text
                                       #f))]
      [(cs:imported _ target anchor)
       (some (cx:make-use target anchor line text #f))]
      [(cs:generated _ target anchor _ guess)
       (some (cx:make-use target anchor line text (some? guess)))]
      ;; A citation is a use of the Note it names (§7): the entry that lists it
      ;; is the Note's, on the Note's file's references page, and it comes for
      ;; free because a use is all those pages ask a resolution for.
      [(cs:citation target anchor _ guess _)
       (some (cx:make-use target anchor line text (some? guess)))]
      [else none]))

  ;; The entries of a file's own definitions, as the records the references pages
  ;; are built from (spec §8, §10 step 2): one per top-level definition, in file
  ;; order, with the anchor its definition is written at, its name, the kind it is
  ;; and the line its name is on. One definition gives one entry per anchor its page
  ;; writes, so a record's constructor, predicate and accessors are entries of their
  ;; own, at the record's line (cx_page's Note [One entry per anchor a page writes]).
  ;; A name the file only exports is no definition (§8, D32): the page shows it and
  ;; no entry lists it. (code-explorer chr-index)'s `chr-file-entries` is this record
  ;; for the other language, and neither can use the other's walk.
  (define (file-entries path resolved)
    (let loop ([rest (cs:resolved-definitions resolved)] [done '()])
      (cond
        [(null? rest) (cx:make-file_entries path (reverse done))]
        [else
         (let ([def (car rest)])
           (let ([kind (entry-kind-of (cs:definition-kind def))])
             (loop (cdr rest)
                   (if kind
                       (cons (cx:make-refs_entry (cs:definition-anchor def)
                                                 (cs:definition-name def)
                                                 kind
                                                 (cs:token-line
                                                  (cs:definition-token def)))
                             done)
                       done))))])))

  ;; The kind an entry marks a definition with, or none for a definition that has no
  ;; entry (spec §8): the kinds a page has, a Note's among them (§7), and none for
  ;; the export list's own name (cx_page's Note [The kinds are one word each]).
  (define (entry-kind-of kind)
    (match kind
      [(cs:def_value) (some cx:rk_definition)]
      [(cs:def_record) (some cx:rk_record)]
      [(cs:def_condition) (some cx:rk_condition)]
      [(cs:def_syntax) (some cx:rk_syntax)]
      [(cs:def_note _) (some cx:rk_note)]
      [(cs:def_export) none]))

  ;;; What one file says about itself

  ;; The interface of the file at path (spec §5.2, §5.4), or none for a file
  ;; the reader gave up on: its library name, the names its header exports,
  ;; the names of its top-level definitions, in file order, and its Notes
  ;; (§7). An exported name the file does not define holds the export list's
  ;; own anchor (exp:, §4.4); following it one step to the library that does
  ;; define it is the index's job, since only the index has every interface.
  ;; The Notes come from the two lists the page pass merges, so a citation of
  ;; one reaches the anchor that Note's own page wrote.
  (define (file-interface path result)
    (match result
      [(cs:read_ok read-tokens read-forms)
       (let* ([forms (without-datum-comments read-forms)]
              [body (body-of forms)]
              [top (collect-top-level
                    (merge-by-position (body-minted body)
                                       (note-minted read-tokens)))]
              [declarations (reverse (top-level-declarations top))]
              [definitions (definition-names (reverse (top-level-definitions top)))]
              [entries (export-entries
                        (header-exports (file-header forms)) definitions)])
         (some (cs:make-interface path
                                  (header-name (file-header forms))
                                  (interface-exports path entries)
                                  definitions
                                  (note-refs path declarations))))]
      [(cs:read_failed _) none]))

  ;; The specs of every `(import ...)` a file holds (spec §5.2, §5.4), in
  ;; file order: the header's and the top level's, each form read into plain
  ;; data. No env, and no token: the index keeps these across its two
  ;; stages and applies them once every interface exists, which is what
  ;; keeps a re-export's follow to one step (§5.4, §13).
  (define (file-imports result)
    (match result
      [(cs:read_ok _ read-forms)
       (let loop ([rest (import-groups (without-datum-comments read-forms))]
                  [specs '()])
         (cond
           [(null? rest) (reverse specs)]
           [else
            (loop (cdr rest) (onto (form->import-specs (car rest)) specs))]))]
      [(cs:read_failed _) '()]))

  ;; The `(import ...)` forms of a file (spec §5.2), a library's header's and
  ;; the top level's, in file order.
  (define (import-groups forms)
    (let loop ([rest forms] [found '()])
      (cond
        [(null? rest) (reverse found)]
        [(head-named? (car rest) "import")
         (loop (cdr rest) (cons (car rest) found))]
        [(head-named? (car rest) "library")
         (loop (cdr rest) (onto (header-imports (group-items (car rest))) found))]
        [else (loop (cdr rest) found)])))

  ;; The `(import ...)` forms among a `library` form's items, reversed.
  (define (header-imports items)
    (let loop ([rest items] [found '()])
      (cond
        [(null? rest) found]
        [(head-named? (car rest) "import") (loop (cdr rest) (cons (car rest) found))]
        [else (loop (cdr rest) found)])))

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

  ;; Is site a before site b in the file? Two sites at one position stand on
  ;; one token and their runs decide: their lines first, so a citation on a
  ;; comment's second line comes after one on its first, then their start
  ;; columns, so two titles of a `Notes [` list come in drawing order (§7);
  ;; two names of no run are ordered by the one the token spells first, so a
  ;; record's own `point` comes before the `point?` and the `make-point` it
  ;; makes up (§5.3, D35).
  (define (occurrence-before? a b)
    (let ([ta (cs:occurrence-token a)]
          [tb (cs:occurrence-token b)])
      (cond
        [(< (cs:token-line ta) (cs:token-line tb)) #t]
        [(> (cs:token-line ta) (cs:token-line tb)) #f]
        [(< (cs:token-col ta) (cs:token-col tb)) #t]
        [(> (cs:token-col ta) (cs:token-col tb)) #f]
        [(< (run-line-of a) (run-line-of b)) #t]
        [(> (run-line-of a) (run-line-of b)) #f]
        [(< (run-from-of a) (run-from-of b)) #t]
        [(> (run-from-of a) (run-from-of b)) #f]
        [else (name-before? a b)])))

  ;; The line of its token's text a site's run is on, 0 for a site that stands
  ;; for its token whole (§7).
  (define (run-line-of site)
    (let ([run (role-run (cs:occurrence-role site))])
      (if run (cs:note_run-line run) 0)))

  ;; The column of that line a site's run starts at, 0 for a site that stands
  ;; for its token whole: two runs on one line — two titles of a `Notes [` list
  ;; — come in the order the page draws them by this, and not by the sort's
  ;; luck (§7, §8 item 9).
  (define (run-from-of site)
    (let ([run (role-run (cs:occurrence-role site))])
      (if run (cs:note_run-from run) 0)))

  ;; Two names at one position, as words: the one its token spells first.
  (define (name-before? a b)
    (let ([na (site-name a)]
          [nb (site-name b)])
      (cond
        [(string=? na nb) #f]
        [(string=? na (cs:token-text (cs:occurrence-token a))) #t]
        [(string=? nb (cs:token-text (cs:occurrence-token b))) #f]
        [else (string<? na nb)])))

  ;; The name a site gives the token it stands on.
  (define (site-name site)
    (match (cs:occurrence-role site)
      [(cs:definition_name def) (cs:definition-name def)]
      [(cs:binder b) (cs:binding-name b)]
      [else (cs:token-text (cs:occurrence-token site))]))

  ;; Have the sites of a sorted list no two at one position, apart from the
  ;; pairs a page draws in order from one token? A record's constructor and
  ;; predicate are written nowhere but in the record's own name, so their sites
  ;; share its position, and an accessor that a field spec does not spell
  ;; shares the field's (§5.3, D35). Two names at one token are what a
  ;; definition makes. Two runs at one token are what a comment makes: a Note's
  ;; title and its citations are runs of one comment's text, and the engine
  ;; draws several runs at a position in order (§4.3, §7) — which is the one
  ;; pair the engine survives and the reason the rule is no wider. A run beside
  ;; a name is a bug in either case: the engine stops the run on it.
  (define (no-two-at-one-position? occurrences)
    (let loop ([rest occurrences])
      (cond
        [(or (null? rest) (null? (cdr rest))) #t]
        [(same-position? (car rest) (car (cdr rest)))
         (and (or (and (run-site? (car rest)) (run-site? (car (cdr rest))))
                  (and (name-site? (car rest))
                       (name-site? (car (cdr rest)))
                       (not (string=? (site-name (car rest))
                                      (site-name (car (cdr rest)))))))
              (loop (cdr rest)))]
        [else (loop (cdr rest))])))

  ;; Is this site the name at a definition, or the name at a binder? Both are
  ;; a name a form gives to a token, and one token may hold several.
  (define (name-site? site)
    (match (cs:occurrence-role site)
      [(cs:definition_name _) #t]
      [(cs:binder _) #t]
      [else #f]))

  ;; Are two sites at one position?
  (define (same-position? a b)
    (let ([ta (cs:occurrence-token a)]
          [tb (cs:occurrence-token b)])
      (and (= (cs:token-line ta) (cs:token-line tb))
           (= (cs:token-col ta) (cs:token-col tb))))))
