;;; What a `.chr` file declares (spec §6.2): the module, every declaration of
;;; its table with the anchor a link goes to, the export marks its header
;;; gives, the name sites those declarations carry, the positions a token takes
;;; a class of its own at, and the occurrence of every variable in a rule or an
;;; equation (§6.3, §9). Data, not a page: a page draws what this finds (§4.4,
;;; §4.6).
;;;
;;; It never raises. A shape it does not know declares nothing: YCHR drops
;;; such a declaration and rejects the file, and the explorer still draws it
;;; (D3, D22). So a file a later YCHR version grows a shape for is a page
;;; with one declaration fewer, not a page that failed.
(library (code-explorer chr-decl)
  (export
    ;; The declarations of one read
    chr-info
    ;; The name a file with no `:- module` shows (G7)
    module-from-path
    ;; Whether a site is one of an import's entries
    import-entry-site?
    ;; Whether a site is a name inside a clause — a head's, a goal's, an
    ;; argument's or a value's — asked beside `import-entry-site?`, which no
    ;; caller may skip: an entry of an import list carries one of the same rows,
    ;; and a `c/N` entry that spells a constraint's name and arity has no other
    ;; mark of what it is
    body-site?
    ;; The declaration a body name lands on: the rows its position asks, in order
    ;; — a constraint then a function for a head or a goal, a function then a
    ;; constructor for a value — by name and arity for the first two and by name
    ;; alone for a constructor (§6.3), and only for a declaration `admits?`
    ;; accepts. It is the rule chr-index asks of another module's declarations
    find-body-declaration
    ;; The lookups another file's placement asks for (§6.3, code-explorer
    ;; chr-index): the same rule, one copy
    entry-at? find-declaration find-named)
  (import (chezscheme) (vhc std) (vhc match)
          (code-explorer text) (code-explorer note-text)
          (code-explorer chr-read) (code-explorer chr-words)
          (code-explorer anchor)
          (prefix (ychr ground-types cx_chr) cr:))

  #| Note [The two passes agree]

  One fact is out of reach in file order, and it is the header's: an export
  entry's token links to the declaration it names, which stands later in
  the file. So the file is walked twice.

  Pass 1 walks the sentences in file order and mints every declaration with
  its anchor, and the sites those declarations carry, keeping one chunk per
  sentence. It leaves the `:- module` directive's chunk empty: an export
  entry's anchor and its mark are not known yet.

  Between the passes the export marks are set, from the header's list
  against the declarations pass 1 made, and then the header's own two lists
  are built — the `exp:` declarations, and one site per entry. They go into
  the chunk the header's sentence made, and the chunks are concatenated. So
  declarations and sites are in file order by construction: no list is
  sorted, and the header may stand anywhere in the file.

  Pass 2 declares nothing: the one predicate it shares with pass 1 is
  `module-items?`, which finds the header's sentence again, and everything
  else it builds comes from the entries that sentence holds. The lesson is
  D41's: one walk that found a declaration and another that did not would
  mint an anchor nothing links to.
  |#

  #| Note [A declaration is a position, too]

  A `.chr` token's class is usually its kind's (§4.3): a comment is a comment
  wherever it stands. Two classes are not: `directive` and `rule` are
  decisions about *where* a word stands, and this file already walks the
  sentences, so it makes them while it declares.

  - `class_directive`: the word after a `:-` operator that is one of
    (code-explorer chr-words)' sixteen. Why a class by position rather than by
    text: Note [Two classes come from where a word stands] in (code-explorer
    chr-markup).
  - `class_rule`: a rule's name, the atom before the `@` operator (§6.2's own
    row). YCHR reads it from the same place (`convertRule`:
    `Compound "@" [Atom name, body]` at the top level), so it is a fact of
    the sentence and not of the word.

  A `.chr` page has no other positional class. The markup marks what this list
  says and walks no sentence of its own, so the anchors a page writes and the
  classes it marks come out of one walk.
  |#

  #| Note [Unlabelled fields]

  A constructor's fields are either all labelled (`L :: T`) or all
  positional (`T`), and YCHR refuses one that mixes them
  (`convertConFields`: `PartialFieldLabels`). A positional field is written
  nowhere, so what a page can anchor is the field's *generated* name, and
  §6.4 gives it: `C-i`, i counting from 1 among the constructor's fields.

  `def:C-i` and no `C-with-i`: `checker/schema.sls`'s Note [Generated
  names] lists "its accessor `C-L` (or `C-i` when unlabelled), and
  `C-with-L` when labelled", and the generated schema agrees —
  `build/gen/ychr/ground-types/shapes.schema.scm` writes
  `(field #f int (scheme pt-1))` for `pt(int, int)` and no setter at all.
  So nothing this file mints for an unlabelled field may hold `with-`.

  The anchor stands on the constructor's own token, after the constructor's
  run: a name a page writes nowhere has to be written somewhere, and D35's
  mechanism is the empty anchored run on the token it belongs to. The walk
  therefore emits the constructor's site first and then every positional
  field's, before any site of the fields' own tokens: the markup's cursor
  only moves forward (§4.4).

  A partially labelled constructor is the one case where this file declares
  more than YCHR does: YCHR drops the declaration, and §7 flags that the
  per-field rule is not spec'd. Here each field is declared by its own
  shape, so the labelled ones keep their anchors and the positional ones
  get theirs.
  |#

  #| Note [What is no site]

  A name site is a token a page can link or anchor (§4.4). Three kinds of
  name inside a declaration's type positions are no site at all:

  - the seven built-in types — `int`, `float`, `string`, `any`, `type_name`
    (YCHR `Types.hs`'s `baseTypeNames`) and `bool`/`list`, which the
    prelude declares. §6.2 says they are plain text, and a page draws them
    as plain text: no site, no link, no mark;
  - `fun` and `end`, the two words a function type is spelled with
    (`fun(T) -> R end`, or the same in parentheses) — §6.2 says only its
    argument and result types are type names. They are atoms to the reader,
    since §6.1 has no keyword kind, so the walk names them here;
  - a type variable (`tree(A)`'s `A`) and a literal: §6.3 resolves no
    variable, and neither does this.

  A type name that is none of those but names no declaration of this file
  *is* a site, an `unplaced_site`: a type its `use_module`s bring in, or
  one nothing declares. §6.2 gives a type's own module and one it uses.
  Holding the site unsolved is what lets `chr-index` turn it into a link or
  a mark in one place: it places it from the file's imports, and what stays
  unplaced is `tok unresolved` (§4.7).

  Nothing here is marked `unresolved`: that mark is the resolver's verdict
  on a body term (§6.3), and §6.3's miss rule is X4's.
  |#

  ;;; Items

  ;; items without its first n.
  (define (drop items n)
    (if (or (= n 0) (null? items)) items (drop (cdr items) (- n 1))))

  ;; The name an item spells, none for anything that is no atom token: a
  ;; quoted atom's quotes come off, an unquoted atom is its text (§6.2,
  ;; atom-name's one rule), and a variable, a number, a string and a group
  ;; name nothing.
  (define (item-name item)
    (match item
      [(cr:leaf tok _) (if (cr:atom? (cr:token-kind tok)) (some (atom-name tok)) none)]
      [(cr:group _ _ _) none]))

  ;; The token an item names an atom with, none for anything else.
  (define (item-name-token item)
    (match item
      [(cr:leaf tok _) (if (cr:atom? (cr:token-kind tok)) (some tok) none)]
      [(cr:group _ _ _) none]))

  ;; Is the item the operator token that spells text? A quoted atom is no
  ;; operator, and a group is none either.
  (define (operator-item? item text)
    (match item
      [(cr:leaf tok _)
       (and (cr:operator? (cr:token-kind tok))
            (string=? (cr:token-text tok) text))]
      [(cr:group _ _ _) #f]))

  ;; Is the item a `,`? §6.1's three separators are kinds of their own, so
  ;; the test is on the kind and not on an operator's text.
  (define (comma-item? item)
    (match item
      [(cr:leaf tok _) (cr:comma? (cr:token-kind tok))]
      [(cr:group _ _ _) #f]))

  ;; Is the item a `;`? The separator a type's constructors are split at
  ;; (§6.2): §6.1 keeps it a kind of its own, and `|` is the other one.
  (define (semicolon-item? item)
    (match item
      [(cr:leaf tok _) (cr:semicolon? (cr:token-kind tok))]
      [(cr:group _ _ _) #f]))

  ;; The items of the list split at the items that pass the test, in order,
  ;; with the separators dropped and no empty run.
  (define (split-at separator? items)
    (let loop ([rest items] [run '()] [done '()])
      (cond
        [(null? rest) (reverse (close-run (reverse run) done))]
        [(separator? (car rest)) (loop (cdr rest) '() (close-run (reverse run) done))]
        [else (loop (cdr rest) (cons (car rest) run) done)])))

  ;; done with run in front of it, unless run is empty.
  (define (close-run run done)
    (if (null? run) done (cons run done)))

  ;; The items of a comma-separated list, in order.
  (define (split-commas items) (split-at comma-item? items))

  ;; The items of a `;`-separated list, in order.
  (define (split-semicolons items) (split-at semicolon-item? items))

  ;; The items of the group at index i (0-based), none when the list has no
  ;; item there or it is no group. This is the one look of its kind: an export
  ;; list is `none` when the header holds none and `some '()` when it holds an
  ;; empty one, so absent is `none` here and never `'()`.
  (define (group-at items i)
    (let ([rest (drop items i)])
      (match rest
        [(cons item _)
         (match item
           [(cr:group _ inner _) (some inner)]
           [else none])]
        [else none])))

  ;; The integer an item's text is, none when it is no number or not a whole
  ;; one: an arity is a count, and `c/1.5` is no shape §6.2 has.
  (define (item-number item)
    (match item
      [(cr:leaf tok _)
       (if (cr:number_lit? (cr:token-kind tok))
           (let ([n (string->number (cr:token-text tok))])
             (if (and n (exact? n) (integer? n)) (some n) none))
           none)]
      [(cr:group _ _ _) none]))

  ;;; What a sentence declares

  ;; Is the item the operator `:-`, the head of a directive?
  (define (colon-dash? item) (operator-item? item ":-"))

  ;; Is the item an atom whose name passes the test? A quoted atom names its
  ;; word too: `'module'` is `module` (§6.2, atom-name's one rule).
  (define (word-item? item word?)
    (let ([name (item-name item)])
      (if name (word? name) #f)))

  ;; The token of a sentence's directive head, none when the sentence heads
  ;; no directive: the item after the `:-` operator, and an unquoted atom of
  ;; (code-explorer chr-words)' sixteen. The residual lie T02b records is
  ;; unchanged: `:- inline(x)` heads a directive that declares nothing.
  (define (directive-head items)
    (match items
      [(cons first (cons head more))
       (if (colon-dash? first) (directive-head-token head) none)]
      [else none]))

  ;; The token of an item that heads a directive: an atom whose name is one of
  ;; the sixteen. The name and not the text, so that `'module'(m)` is the
  ;; directive `module(m)` — YCHR drops the quotes and reads the same word.
  (define (directive-head-token item)
    (let ([tok (item-name-token item)])
      (if tok
          (if (directive-word? (atom-name tok)) (some tok) none)
          none)))

  ;; The token of a rule's name, none when the sentence is no named rule:
  ;; its first item an atom and its second the `@` operator (§6.2's row).
  (define (rule-name-token items)
    (match items
      [(cons name-item (cons at more))
       (if (operator-item? at "@")
           (let ([tok (item-name-token name-item)])
             (if tok (some tok) none))
           none)]
      [else none]))

  ;;; The walk's state

  ;; What one file's walk has built: the count of each anchor base minted so
  ;; far (D32), every declaration of the file and every class position, both
  ;; in reverse, its `use_module`s in reverse, the declarations and sites of
  ;; the sentence being walked, also in reverse (Note [The two passes agree]),
  ;; the body sites of that sentence, in reverse and in a list of their own,
  ;; how many clauses it has counted, every variable occurrence, in reverse, and
  ;; the file's own lines, which a field's type text is a slice of (§6.4).
  (define-record-type walker
    (fields (mutable counts) (mutable all) (mutable positions)
            (mutable imports) (mutable declarations) (mutable sites)
            (mutable body-sites) (mutable notes) (mutable note-sites)
            (mutable clauses) (mutable variables)
            lines)
    (sealed #t))

  ;; A walk over no sentence yet, slicing what it finds out of text.
  (define (new-walker text)
    (make-walker (make-hashtable string-hash string=?) '() '() '() '() '() '()
                 '() '() 0 '()
                 (split-lines text)))

  ;; A sentence's contribution to the page, in file order: its declarations
  ;; and its sites. header? marks the chunk the `:- module` directive makes,
  ;; which pass 1 leaves empty (Note [The two passes agree]).
  (define-record-type chunk
    (fields header? declarations sites)
    (sealed #t))

  ;; How many anchors of this base have been minted so far.
  (define (count-so-far w base)
    (let ([n (hashtable-lookup (walker-counts w) base)])
      (if n n 0)))

  ;; One more of this base.
  (define (bump! w base)
    (hashtable-set! (walker-counts w) base (+ 1 (count-so-far w base))))

  ;; One declaration more: at the end of this sentence's and of the file's.
  (define (add-declaration! w decl)
    (walker-declarations-set! w (cons decl (walker-declarations w)))
    (walker-all-set! w (cons decl (walker-all w))))

  ;; One site more, at the end of this sentence's sites.
  (define (add-site! w site)
    (walker-sites-set! w (cons site (walker-sites w))))

  ;; One body site more, at the end of this sentence's body sites: a list of its
  ;; own, which `sentence-chunk!` merges into the sentence's sites (Note [A body's
  ;; names]).
  (define (add-body-site! w site)
    (walker-body-sites-set! w (cons site (walker-body-sites w))))

  ;; One Note more: its declaration and its site, both at the end of the walk's
  ;; own two lists, which the sentences' do not disturb (Note [A Note and a
  ;; citation are a run of a comment] in (ychr ground-types cx_chr)).
  (define (add-note! w decl site)
    (walker-notes-set! w (cons decl (walker-notes w)))
    (walker-note-sites-set! w (cons site (walker-note-sites w))))

  ;; One `use_module` more, at the end of the walk's.
  (define (add-import! w import)
    (walker-imports-set! w (cons import (walker-imports w))))

  ;; The site a name that only the lookup can place is held as: unplaced,
  ;; with the rows it would land on — its target and its fallback — and neither
  ;; an anchor nor a file yet.
  (define (make-unplaced-site tok name arity target fallback)
    (cr:make-site cr:unplaced_site (cr:token-line tok) (cr:token-col tok)
                  name arity target none none none none none fallback))

  ;; One class position more, at the end of the walk's.
  (define (add-position! w tok kind)
    (walker-positions-set! w
                           (cons (cr:make-class_position (cr:token-line tok)
                                                         (cr:token-col tok) kind)
                                 (walker-positions w))))

  ;; The name an anchor spells for a declaration: §6.2 anchors a constraint
  ;; and a function by name and arity (`def:p/1`), and every other row by its
  ;; name alone (`def:top`, `def:top-bndr`, `def:vhc-core`).
  (define (anchor-name-of kind name arity)
    (match kind
      [(cr:dk_constraint) (with-arity name arity)]
      [(cr:dk_function) (with-arity name arity)]
      [else name]))

  ;; name/arity, the spelling §6.2 gives a constraint and a function.
  (define (with-arity name arity)
    (string-append name "/" (number->string arity)))

  ;; A declaration about to be minted, but for the token it stands on: what
  ;; §6.2's row says about it. ty is the type a constructor or a field belongs
  ;; to, and owner the constructor a field belongs to; both are none for every
  ;; other row. label and type_text are a field's, and none for every other
  ;; row (Note [A field's type text]).
  (define-record-type declaring
    (fields kind name ty owner arity label type_text)
    (sealed #t))

  ;; One declaration and the site its anchor is written on, minted from the
  ;; count of its anchor base in file order (D32). Every declaration takes a
  ;; `def:` anchor — an export entry, whose anchor is the export list's own
  ;; `exp:` one, is the header's (`header-chunk!`). exported starts #f and the
  ;; header's list decides it afterwards.
  (define (mint! w decl tok)
    (let* ([anchor-name (anchor-name-of (declaring-kind decl)
                                        (declaring-name decl)
                                        (declaring-arity decl))]
           [base (def-anchor anchor-name 1)]
           [n (+ 1 (count-so-far w base))]
           [anchor (def-anchor anchor-name n)])
      (bump! w base)
      (add-declaration! w (cr:make-declaration (declaring-kind decl)
                                               (declaring-name decl)
                                               (some anchor)
                                               (cr:token-line tok)
                                               (cr:token-col tok)
                                               (declaring-ty decl)
                                               (declaring-owner decl)
                                               (declaring-arity decl)
                                               #f
                                               (declaring-label decl)
                                               (declaring-type_text decl)))
      (add-site! w (cr:make-site cr:def_site (cr:token-line tok)
                                 (cr:token-col tok) (declaring-name decl)
                                 (declaring-arity decl)
                                 (some (declaring-kind decl))
                                 (some anchor) none none none none none))))

  ;;; A field's type text

  #| Note [A field's type text]

  §6.4's table needs two things of a field, and only the source has them: its
  label, and its type as the source spells it. G5 quotes a field's type in a
  tooltip, and the generated schema prints that type normalised: `(fun(int,
  string) -> bool)` is `run`'s in `tests/unit/chr/sig_shapes.chr`, and
  `("->" (fun int string) bool)` is what `build/gen` holds. So a tooltip
  cannot be rendered off the schema, and this file slices the source.

  A slice runs from the first token of the field's type to one column past
  its last (`item-end`), over the file's lines as (code-explorer text) splits
  them. What a column is, (code-explorer chr-read)'s `advance` says: 1-based,
  one per character, a `\r` and a `→` included. So a span inside one line is a
  `substring`, and a longer one keeps the newlines between its lines. A CRLF
  inside a multi-line type expression loses its `\r`, which no tooltip can
  show; no tracked `.chr` has one.

  Only a field sets the two. A constructor's fields are its own field
  declarations' — the walk mints one per field, in field order — so nothing
  here has to look at a field twice.
  |#

  ;; Where an item starts: the position of the first token it is written
  ;; with, its own for a leaf and the `(` for a group.
  (define (item-start item)
    (match item
      [(cr:leaf tok _) (values (cr:token-line tok) (cr:token-col tok))]
      [(cr:group open _ _) (values (cr:token-line open) (cr:token-col open))]))

  ;; Where an item ends, one column past its last character: the token it
  ;; ends with, which is a group's `)`.
  (define (item-end item)
    (match item
      [(cr:leaf tok _)
       (values (cr:token-line tok)
               (+ (cr:token-col tok) (string-length (cr:token-text tok))))]
      [(cr:group _ _ close)
       (values (cr:token-line close) (+ (cr:token-col close) 1))]))

  ;; The last item of items, which is not empty.
  (define (last-item items)
    (if (null? (cdr items)) (car items) (last-item (cdr items))))

  ;; The source text of an item list, from its first token to its last, "" for
  ;; a list of none: a field's type, as the source spells it (Note [A field's
  ;; type text]).
  (define (items-text w items)
    (if (null? items)
        ""
        (let-values ([(end-line end-col) (item-end (last-item items))])
          (let-values ([(start-line start-col) (item-start (car items))])
            (slice-lines (walker-lines w) start-line start-col
                         end-line end-col)))))

  ;; The text of lines from-line to to-line, from from-col on the first and
  ;; up to to-col on the last, and whole in between. A column past the end of
  ;; its line stops at it.
  (define (slice-lines lines from-line from-col to-line to-col)
    (call-with-string-output-port
     (lambda (out)
       (let loop ([rest lines] [n 1])
         (unless (null? rest)
           (when (and (>= n from-line) (<= n to-line))
             (let* ([line (car rest)]
                    [len (string-length line)]
                    [start (if (= n from-line) (min (- from-col 1) len) 0)]
                    [end (if (= n to-line) (min (- to-col 1) len) len)])
               (unless (= n from-line) (write-char #\newline out))
               (display (substring line start end) out)))
           (loop (cdr rest) (+ n 1)))))))

  ;;; The directives

  ;; What one `:-` sentence declares, by the word that heads it (§6.2). The
  ;; words are (code-explorer chr-words)' and not this file's:
  ;; `declaring-directive-word?` keeps the six of the sixteen §6.2 gives a row
  ;; to, and of those five have something here to read. `module` has nothing:
  ;; its own two lists are pass 2's. `use_module` declares no declaration — what
  ;; it brings in is another file's — but it is where the import a resolver
  ;; reads and the sites a page draws come from: its module name's, and each
  ;; entry's.
  (define (declare-directive! w head rest)
    (let ([word (atom-name head)])
      (if (declaring-directive-word? word)
          (cond
            [(string=? word "chr_type") (declare-type! w rest)]
            [(string=? word "opaque_type") (declare-opaque! w rest)]
            [(string=? word "chr_constraint") (declare-constraints! w rest)]
            [(string=? word "function") (declare-functions! w rest)]
            [(string=? word "use_module") (declare-import! w rest)]
            [else (void)])
          (void))))

  ;; The declaration a row of no type makes: a type, a constraint, a function.
  (define (plain-declaration kind name arity)
    (make-declaring kind name none none arity none none))

  ;; The declaration a constructor makes: its name, the type it belongs to, and
  ;; its field count.
  (define (constructor-declaration name type-name arity)
    (make-declaring cr:dk_constructor name (some type-name) none arity
                    none none))

  ;; The declaration a field makes: `L`'s or `C-i`'s name, the type the field
  ;; is a field of, the constructor it is written in, and its label and its
  ;; type text — `none` for the label of a positional field, and never for
  ;; the text.
  (define (field-declaration name type-name con-name label type-text)
    (make-declaring cr:dk_field name (some type-name) (some con-name) 0
                    label type-text))

  ;; `:- chr_type T(params) ---> C(...) ; ...`: the type, then each
  ;; constructor with its fields, in order (Note [Unlabelled fields]). A
  ;; head that is no name, or no `--->` after it, declares nothing.
  (define (declare-type! w items)
    (match items
      [(cons name-item rest)
       (let ([tok (item-name-token name-item)])
         (if tok
             (let-values ([(arity after) (type-head-params rest)])
               (match after
                 [(cons arrow targets)
                  (if (operator-item? arrow "--->")
                      (let ([name (atom-name tok)])
                        (mint! w (plain-declaration cr:dk_type name arity) tok)
                        (declare-constructors! w name tok targets))
                      (void))]
                 [else (void)]))
             (void)))]
      [else (void)]))

  ;; A type head's parameters and the items after them: the group right
  ;; after the name when there is one, its comma-separated items counted.
  (define (type-head-params items)
    (match items
      [(cons item rest)
       (match item
         [(cr:group _ inner _) (values (length (split-commas inner)) rest)]
         [else (values 0 items)])]
      [else (values 0 '())]))

  ;; `:- opaque_type T(params)`: the type and nothing else. A constructor
  ;; body after it is no opaque type to YCHR either.
  (define (declare-opaque! w items)
    (match items
      [(cons name-item rest)
       (let ([tok (item-name-token name-item)])
         (if tok
             (let-values ([(arity after) (type-head-params rest)])
               (mint! w (plain-declaration cr:dk_type (atom-name tok) arity) tok))
             (void)))]
      [else (void)]))

  ;; Each constructor of a type, in order.
  (define (declare-constructors! w type-name type-tok items)
    (for-each (lambda (con) (declare-constructor! w type-name type-tok con))
              (split-semicolons items)))

  ;; One constructor: its declaration, then its fields'. A shape that is no
  ;; name and an optional group declares nothing.
  (define (declare-constructor! w type-name type-tok items)
    (match items
      [(cons name-item rest)
       (let ([tok (item-name-token name-item)])
         (if tok
             (let* ([name (atom-name tok)]
                    [group (group-at items 1)]
                    [field-list (if group (split-commas group) '())])
               (mint! w (constructor-declaration name type-name (length field-list))
                      tok)
               (declare-fields! w type-name name tok field-list))
             (void)))]
      [else (void)]))

  ;; A constructor's fields: the positional ones first, since their anchors
  ;; stand on the constructor's own token (Note [Unlabelled fields]), then
  ;; each field's own declaration and the type names its type spells.
  (define (declare-fields! w type-name con-name con-tok field-list)
    (declare-positional! w type-name con-name con-tok field-list)
    (for-each (lambda (field) (declare-field! w type-name con-name field))
              field-list))

  ;; The positional fields' declarations, in field order: `C-i`, i counting
  ;; from 1 among the constructor's fields, anchored on the constructor's own
  ;; token.
  (define (declare-positional! w type-name con-name con-tok field-list)
    (let loop ([rest field-list] [i 1])
      (unless (null? rest)
        (unless (field-labelled? (car rest))
          (mint! w (field-declaration (string-append con-name "-"
                                                     (number->string i))
                                      type-name con-name
                                      none (some (items-text w (car rest))))
                 con-tok))
        (loop (cdr rest) (+ i 1)))))

  ;; Is a field the labelled spelling `L :: T`? The label is an atom and the
  ;; `::` comes right after it, which is where YCHR takes it too
  ;; (convertConFields).
  (define (field-labelled? field)
    (match field
      [(cons label (cons sep _))
       (if (item-name-token label) (operator-item? sep "::") #f)]
      [else #f]))

  ;; One field: a labelled one's declaration — `def:C-L`, on the label's own
  ;; token — and then the type names its type spells. A positional one's
  ;; declaration is minted already, and its type is the whole field.
  (define (declare-field! w type-name con-name field)
    (if (field-labelled? field)
        (let ([tok (item-name-token (car field))])
          (if tok
              (begin
                (mint! w (field-declaration (string-append con-name "-"
                                                           (atom-name tok))
                                            type-name con-name
                                            (some (atom-name tok))
                                            (some (items-text w (drop field 2))))
                       tok)
                (declare-type-uses! w (drop field 2)))
              (void)))
        (declare-type-uses! w field)))

  ;; `:- chr_constraint c/1, note(color, string).`: one declaration per
  ;; entry, by name and arity, then the type names its arguments spell.
  (define (declare-constraints! w items)
    (for-each (lambda (entry) (declare-constraint! w entry)) (split-commas items)))

  ;; One constraint entry: `c`, `c/N` or `c(...)`. Any other shape declares
  ;; nothing. A `requiring`/`refining` clause would be no part of §6.2's row
  ;; and the repo has none; the head is read and the rest is left alone.
  (define (declare-constraint! w items)
    (match items
      [(cons name-item rest)
       (let ([tok (item-name-token name-item)])
         (if tok
             (let ([arity (constraint-arity rest)])
               (if arity
                   (declare-constraint-args! w (atom-name tok) tok rest arity)
                   (void)))
             (void)))]
      [else (void)]))

  ;; `name`, then the declaration and the type names of its arguments.
  (define (declare-constraint-args! w name tok rest arity)
    (mint! w (plain-declaration cr:dk_constraint name arity) tok)
    (let ([args (group-at rest 0)])
      (if args (declare-type-uses! w args) (void))))

  ;; How many arguments a constraint entry is given (§6.2): `c` has none,
  ;; `c/N` says it, and `c(...)` has one per argument. Any other shape is
  ;; none.
  (define (constraint-arity rest)
    (match rest
      [() (some 0)]
      [(cons first more)
       (cond
         [(operator-item? first "/")
          (match more
            [(cons number-item ()) (item-number number-item)]
            [else none])]
         [else
          (let ([args (group-at rest 0)])
            (if args (some (length (split-commas args))) none))])]))

  ;; `:- function (f(a) -> t), g/1.`: one declaration per entry, by name and
  ;; arity, then the type names the signature spells.
  (define (declare-functions! w items)
    (for-each (lambda (entry) (declare-function! w entry)) (split-commas items)))

  ;; One function entry. Three shapes declare — `(f(a) -> t)`, `f(a) -> t`
  ;; and `f/N` — and a bare name declares nothing, since it has no arity
  ;; (YCHR's `anyCore` reads none either).
  (define (declare-function! w items)
    (match items
      [(cons single ())
       (let ([signature (group-at items 0)])
         (if signature (declare-signature! w signature) (void)))]
      [(cons name-item (cons slash (cons arity-item ())))
       (declare-untyped! w cr:dk_function name-item slash arity-item)]
      [else (declare-signature! w items)]))

  ;; The typed spelling's contents: the name, the argument list and the
  ;; result type. Anything else declares nothing.
  (define (declare-signature! w items)
    (match items
      [(cons name-item (cons args-item (cons arrow more)))
       (let ([tok (item-name-token name-item)])
         (match args-item
           [(cr:group _ args _)
            (if (and tok (operator-item? arrow "->"))
                (let ([name (atom-name tok)]
                      [arity (length (split-commas args))])
                  (mint! w (plain-declaration cr:dk_function name arity) tok)
                  (declare-type-uses! w args)
                  (declare-type-uses! w more))
                (void))]
           [else (void)]))]
      [else (void)]))

  ;; The untyped spelling `NAME/ARITY`, of kind and the declaration it
  ;; makes. Nothing else.
  (define (declare-untyped! w kind name-item slash arity-item)
    (let ([tok (item-name-token name-item)]
          [arity (item-number arity-item)])
      (cond
        [(not tok) (void)]
        [(not (operator-item? slash "/")) (void)]
        [(not arity) (void)]
        [else (mint! w (plain-declaration kind (atom-name tok) arity) tok)])))

  ;; The rule a sentence names: a declaration for the outline, with no
  ;; anchor and no site, since no token links to a rule (§6.2). A rule with
  ;; no name declares nothing at all.
  (define (declare-rule! w items)
    (let ([tok (rule-name-token items)])
      (if tok
          (add-declaration! w (cr:make-declaration cr:dk_rule (atom-name tok)
                                                   none
                                                   (cr:token-line tok)
                                                   (cr:token-col tok)
                                                   none none 0 #f none none))
          (void))))

  ;;; The clauses

  #| Note [A clause and its variables]

  §6.3 marks a variable by the rule or equation it stands in, and §9 draws
  that mark, so a page needs to know two things a declaration does not: which
  clause a token belongs to, and where each occurrence of a name is. Both are
  facts of the sentence, so this walk finds them while it declares.

  - A clause is a sentence whose first item is no `:-` and whose own items hold
    a top-level `<=>`, `==>`, `\` or `->`: a rule or an equation, and nothing
    else. The `:-` test is on the first item and not on the head's word: a
    directive's arrow is inside its brackets in this corpus, so only an
    unbracketed one (`:- function f(x) -> int`) needs the test — and a
    `:- unknown_word f(X) -> int` would be a clause without it. The items asked
    are the sentence's own, so a `->` inside brackets counts for nothing.
  - Clauses are numbered from 1 in file order, and the number counts clauses
    and not sentences: a comment, a blank line or a `:- chr_type` between two
    rules moves no number, and a clause with no variable keeps its number.
  - An occurrence is a `variable`-kind leaf whose text is not `_`, and a group
    is descended into, `(` and `[` alike. `_Foo` is a named variable: §6.3
    exempts the character, not the prefix.

  A variable is no site (Note [What is no site]): §6.3 resolves no variable,
  it has no row, no anchor and no file. So it is a list of its own in
  chr_info, and nothing that reads a site ever sees one — the report's total
  above all, which counts the sites nothing placed. Its occurrences reach the
  page through a merge of their own (Note [A variable's occurrences are a
  second list of positions] in (code-explorer chr-markup)).
  |#

  ;; Is one of these operator texts an item of the sentence's own? An item
  ;; inside brackets is no item of the sentence's, so `(f(x) -> int)`'s arrow
  ;; is not found here.
  (define (operator-among? items texts)
    (cond
      [(null? items) #f]
      [(some? (memp (lambda (text) (operator-item? (car items) text)) texts)) #t]
      [else (operator-among? (cdr items) texts)]))

  ;; Is the sentence a clause (Note [A clause and its variables]): a rule or an
  ;; equation, and no `:-` sentence. A macro clause is none either, since
  ;; `--->` is no rule's arrow.
  (define (clause-sentence? items)
    (if (and (pair? items) (colon-dash? (car items)))
        #f
        (operator-among? items '("<=>" "==>" "\\" "->"))))

  ;; Is tok a variable a clause numbers? A `variable`-kind leaf, but for the
  ;; anonymous `_`: each `_` is a variable of its own (§6.3).
  (define (variable-token? tok)
    (and (cr:variable? (cr:token-kind tok))
         (not (string=? (cr:token-text tok) "_"))))

  ;; The tokens of a sentence that are variables a clause numbers, in document
  ;; order: a group is descended into, `(` and `[` alike.
  (define (variable-tokens items)
    (cond
      [(null? items) '()]
      [else
       (let ([more (variable-tokens (cdr items))])
         (match (car items)
           [(cr:leaf tok _) (if (variable-token? tok) (cons tok more) more)]
           [(cr:group _ inner _) (append (variable-tokens inner) more)]))]))

  ;; The number of the clause being walked: 1 for the file's first, and one
  ;; more for each clause after it (Note [A clause and its variables]).
  (define (next-clause! w)
    (walker-clauses-set! w (+ 1 (walker-clauses w)))
    (walker-clauses w))

  ;; One variable occurrence more, at the front of the walk's, which the run
  ;; reverses once.
  (define (add-occurrence! w tok clause)
    (walker-variables-set!
     w (cons (cr:make-variable_occurrence clause (cr:token-line tok)
                                          (cr:token-col tok) (cr:token-text tok))
             (walker-variables w))))

  ;; What a sentence that is no directive gives the walk: the rule's
  ;; declaration and, when the sentence is a clause, its number, its
  ;; variables' occurrences, its `host:` calls and the names of its head and
  ;; goals (Note [A clause and its variables], Note [A body's names]).
  (define (declare-sentence! w items)
    (declare-rule! w items)
    (when (clause-sentence? items)
      (let ([clause (next-clause! w)])
        (for-each (lambda (tok) (add-occurrence! w tok clause))
                  (variable-tokens items)))
      (declare-host-sites! w items)
      (declare-body-sites! w items)))

  ;;; The `host:` calls of a clause

  #| Note [What a host: call is]

  §6.3's last bullet: `host:f(...)` calls the Scheme procedure `f`, and the
  explorer links `f` to the repo's one top-level Scheme definition of that name,
  as a guess. `sx:loc(X)` is the other shape a colon makes in a body, and §6.3
  files it among the forms the repo does not use and resolves it nowhere. So the
  walk asks for the atom `host` with a `:` right after it: a quoted `host` names
  a value, and the `host` of `sx:host(X)` has no colon after it.

  The walk covers the whole sentence, head and guard as much as body.

  The site stands on the procedure's name and not on the `host` token: the page
  links the name, and `host:` stays plain beside it. Its arity is the call's
  argument count, which `type-args-count` reads; its row is none, since the
  definition is Scheme's and this language has no row for one (`host_site` in
  (ychr ground-types cx_chr)).
  |#

  ;; The `host:` calls of a clause's items, in document order: a group is
  ;; descended into, `(` and `[` alike (Note [What a host: call is]).
  (define (declare-host-sites! w items)
    (cond
      [(null? items) (void)]
      [else
       (let ([more (cdr items)])
         (match (car items)
           [(cr:leaf tok quoted)
            (if (host-atom? tok quoted)
                (declare-host-call! w more)
                (declare-host-sites! w more))]
           [(cr:group _ inner _)
            (declare-host-sites! w inner)
            (declare-host-sites! w more)]))]))

  ;; Is this leaf the atom `host`? An unquoted one: `'host'` names a value.
  (define (host-atom? tok quoted)
    (and (not quoted)
         (cr:atom? (cr:token-kind tok))
         (string=? (cr:token-text tok) "host")))

  ;; One `host:NAME(Args)` call among the items after its `host` token: the
  ;; site of NAME, then the walk of the items after it. A `host` with no `:` or
  ;; no name after it is no call, and the walk goes on after the token it stopped
  ;; at.
  (define (declare-host-call! w rest)
    (match rest
      [(cons colon (cons name-item more))
       (if (operator-item? colon ":")
           (let ([tok (item-name-token name-item)])
             (if tok
                 (begin
                   (add-site! w (make-host-site tok (type-args-count more)))
                   (declare-host-sites! w more))
                 (declare-host-sites! w (cdr rest))))
           (declare-host-sites! w rest))]
      [else (declare-host-sites! w rest)]))

  ;; The site of a `host:` call's name (Note [What a host: call is]): no row, no
  ;; anchor and no file until §6.3's lookup places it.
  (define (make-host-site tok arity)
    (cr:make-site cr:host_site (cr:token-line tok) (cr:token-col tok)
                  (atom-name tok) arity none none none none none none none))

  ;;; The names a clause's head, its goals, its arguments and its values spell

  #| Note [A body's names]

  §6.3 resolves a name inside a rule or an equation in two stages. The first
  asks the run's own declarations, by the position the name stands in: a head
  or a goal asks a constraint by name and arity, and then a function, one
  namespace holding the two; an argument, an item of a list, a term after an
  equation's `->` and an operand of `is` or `=` asks a function by name and
  arity, and then a constructor by name alone. A name that both rows miss is
  put to the language — a reserved name, the prelude, or a library the file
  imports (code-explorer chr-builtins) — and a name that is none of those is
  `tok unresolved` and one row of the report (§4.7).

  The second stage is never asked between the two rows. The prelude is a name
  the language has, not a provider the file is in scope of: asked after the
  constraint row, it would draw a file's own `length/1` as plain text instead
  of a link to itself, and a file's `atom/1` the same, since those names are
  the language's too. So a site the first stage placed is never put to the
  second question. That question is asked once, after placement, by
  chr-index's `builtin-body-name?`, which the page and the report both call.

  A body site stands on the atom token it names, and never on a variable:
  §6.3 resolves no variable. So no position is both a site and an occurrence,
  and chr-markup's merge of the two lists holds in either order.

  The walk carries one position down one sentence, and the position is a sum
  type (cx_chr's `body_position`), so the functions that read it name both of
  its cases. A clause's own level is a head's and a goal's — a rule's head, a
  body's goals, and a `when` guard's conjuncts, which §6.3 gives the same rows
  — but for a name beside an `=` or an `is`: both operands of the two are
  arguments of the operator, so they are values, and so is `pt(1, 2)` in
  `pt(1, 2) = X`. An equation's `->` starts a value too and never ends one's
  walk: what follows the arrow is the term the equation means. Everything
  inside a group — an argument, an item of `[...]`, a nested term — is a
  value, but for a lambda's body: `fun(T) -> f(T) end` calls `f`, so its items
  are goals again.

  The two rows are one pair each, and the site holds both: its target is the
  first and its fallback the second, and placement writes the row that
  answered over the target and clears the fallback (cx_chr's `site`).
  `find-body-declaration` is the one place that asks the pair, in this file
  and in another module's declarations alike.

  The `host:` calls of the same clause are found by a walk of their own
  (`declare-host-sites!`), which descends into groups, so it may mint a call
  that stands before a body name. `sentence-chunk!` therefore merges the two
  lists in (line, col) order, which is what the markup's cursor needs (§4.4).
  |#

  ;; The two rows a name at this position asks, in order (§6.3, Note [A body's
  ;; names]).
  (define (position-rows at)
    (match at
      [(cr:goal_position) (list cr:dk_constraint cr:dk_function)]
      [(cr:value_position) (list cr:dk_function cr:dk_constructor)]))

  ;; Is this row one a body name asks?
  (define (body-row? kind)
    (or (eq? kind cr:dk_constraint) (eq? kind cr:dk_function)
        (eq? kind cr:dk_constructor)))

  ;; Is this site the site of a body name — a head's, a goal's, an argument's or
  ;; a value's — rather than a declaration's own name or a type name's? The row it
  ;; asks or landed on is one a body asks. A constructor's is a value's second
  ;; row, so a site a declaration answered with one is a body name as much as the
  ;; one it asked. Two other sites carry one of the same rows and are no body
  ;; name: an entry of an import list, which both callers filter out with
  ;; `import-entry-site?` first, and an entry of an export list, which links to a
  ;; declaration of this file or is an `exp:` name and so is never unplaced — the
  ;; one state both callers look at.
  (define (body-site? site)
    (let ([kind (cr:site-kind site)]
          [row (cr:site-target site)])
      (if row
          (and (body-row? row) (or (cr:unplaced_site? kind) (cr:use_site? kind)))
          #f)))

  ;; The declaration a body name lands on: the first of the rows it asks — the
  ;; site's target and then its fallback — that has a declaration of the name
  ;; that admits? accepts, or none. The arity is strict for a constraint and a
  ;; function, since a body name stands for one arity — `find-declaration`'s
  ;; loose fallback is §6.2's rule for a type and not this one — and none is
  ;; asked of a constructor, which §6.3 looks up by name alone (§6.3, Note [A
  ;; body's names]). chr-index asks this of another module's declarations, and
  ;; admits? there is its import's own question: a declaration the import does
  ;; not carry is no answer, and the next row is asked rather than lost (§6.2,
  ;; D45).
  (define (find-body-declaration declarations site admits?)
    (let loop ([rows (site-rows site)])
      (cond
        [(null? rows) none]
        [else
         (let ([found (find-named declarations (car rows) (cr:site-name site)
                                  (row-arity (car rows) (cr:site-arity site)))])
           (if found
               (if (admits? found) (some found) (loop (cdr rows)))
               (loop (cdr rows))))])))

  ;; Every declaration this file has answers this file's own walk: a name a
  ;; clause spells links wherever in the file it is declared (§6.3).
  (define (any-declaration? decl) #t)

  ;; The rows a site asks, its target first: the pair the walk minted, the second
  ;; of which placement clears when the first answers.
  (define (site-rows site)
    (let ([target (cr:site-target site)]
          [fallback (cr:site-fallback site)])
      (if target
          (if fallback (list target fallback) (list target))
          '())))

  ;; The arity a row is looked up with: the one the name is given for a
  ;; constraint and a function, and none for a constructor (§6.3).
  (define (row-arity kind arity)
    (if (eq? kind cr:dk_constructor) none (some arity)))

  ;; The site of a body name: unplaced, and holding the two rows its position
  ;; asks as its target and its fallback (Note [A body's names]).
  (define (make-body-site tok arity at)
    (let ([rows (position-rows at)])
      (make-unplaced-site tok (atom-name tok) arity (some (car rows))
                          (some (cadr rows)))))

  ;; The body sites of a clause, in document order: the items after a rule's `@`,
  ;; and a group's and a lambda's own (Note [A body's names]).
  (define (declare-body-sites! w items)
    (declare-body-run! w (body-items items) cr:goal_position))

  ;; The items a body's names start at: the ones after the `@` of a named rule,
  ;; which stands in front of its own name and not in front of a body's. Any other
  ;; sentence starts at its first item.
  (define (body-items items)
    (if (rule-name-token items) (cddr items) items))

  ;; One run of items at one position, in document order: the name each item
  ;; spells, the items of a group, and a lambda's three runs.
  (define (declare-body-run! w items at)
    (let loop ([walked '()] [rest items])
      (cond
        [(null? rest) (void)]
        [else
         (let ([item (car rest)] [more (cdr rest)])
           (cond
             ;; An equation's result is a term, so an arrow makes what follows it
             ;; a value and ends no walk (Note [A body's names]).
             [(and (cr:goal_position? at) (operator-item? item "->"))
              (declare-body-run! w more cr:value_position)]
             [(lambda-at? item more)
              (declare-lambda! w more at)]
             [(group-item? item)
              (declare-body-run! w (group-items item) cr:value_position)
              (loop (cons item walked) more)]
             [else
              (declare-body-name! w item walked more at)
              (loop (cons item walked) more)]))])))

  ;; One item of a run: the site of the name it spells in the position it stands
  ;; in, and nothing for anything else. walked is the items in front of it, in
  ;; reverse.
  (define (declare-body-name! w item walked more at)
    (let ([tok (item-name-token item)])
      (when tok
        (when (body-name? tok walked more)
          (add-body-site! w (make-body-site tok (type-args-count more)
                                            (name-position at walked more)))))))

  ;; The position a name stands in (Note [A body's names]): the run's own, but for
  ;; the name of a term beside an `=` or an `is`, which is an argument of the
  ;; operator and so a value (§6.3). The term ends after the name's group, when it
  ;; has one: the `pt` of `pt(1, 2) = X` is the left operand.
  (define (name-position at walked more)
    (let ([operand? (or (beside-value-operator? walked)
                        (beside-value-operator? (term-tail more)))])
      (if (and (cr:goal_position? at) operand?)
          cr:value_position
          at)))

  ;; The items after the term these start: past the group the name is given its
  ;; arguments in, and past nothing for a name with none.
  (define (term-tail more)
    (if (and (pair? more) (group-item? (car more))) (cdr more) more))

  ;; Is this token a name of a body (Note [A body's names])? An atom that is no
  ;; keyword, no reserved name, no second half of a `:` form and no half of a
  ;; `fun name/arity`. A quoted atom is a name whatever it spells: this test and
  ;; the two `:` reads compare the spelling the reader kept, quotes and all, so
  ;; `'note'(X)` names `note`, and `'is'` and `'true'` are names while `is` and
  ;; `true` are not.
  (define (body-name? tok walked more)
    (and (not (keyword-word? (cr:token-text tok)))
         (not (reserved-name? (cr:token-text tok)))
         (not (beside-colon? walked))
         (not (beside-colon? more))
         (not (beside-fun-arity? tok walked more))))

  ;; Is this token one half of a `fun name/arity`? §6.3 files that form with the
  ;; ones it resolves nowhere, so neither half is a body site. It is the atom
  ;; `fun`, a name and a `/`, and what stands after the slash is the form's own
  ;; trouble: `f/1.5` and `f/A` spell the same form. tok is the token, walked the
  ;; items before it in reverse and more the ones after it. A quoted `'fun'` is
  ;; the same atom, since YCHR drops a quoted atom's quotes, and a quoted `fun`
  ;; with a group after it is a name like any other.
  (define (beside-fun-arity? tok walked more)
    (or (and (string=? (atom-name tok) "fun")
             (pair? more) (some? (item-name-token (car more)))
             (pair? (cdr more)) (operator-item? (cadr more) "/"))
        (and (pair? walked) (fun-item? (car walked))
             (pair? more) (operator-item? (car more) "/"))))

  ;; Is this item the atom `fun`? A quoted `'fun'` is the same atom, and a group
  ;; is no atom.
  (define (fun-item? item)
    (let ([tok (item-name-token item)])
      (if tok (string=? (atom-name tok) "fun") #f)))

  ;; Is a `:` the nearest item on this side? A name beside one is the second half
  ;; of `M:name`, which §6.3 resolves nowhere, or of a `host:` call, whose one
  ;; site the walk above mints. walked comes in reverse, so in both lists the item
  ;; nearest the name comes first.
  (define (beside-colon? items)
    (and (pair? items) (operator-item? (car items) ":")))

  ;; Is an `=` or the word `is` the nearest item on this side? Both are value
  ;; operators, and both operands of each are arguments of it (§6.3).
  (define (beside-value-operator? items)
    (and (pair? items)
         (let ([item (car items)])
           (or (operator-item? item "=") (word-item-at? item "is")))))

  ;; Is this item a group — an argument list, a list term or a parenthesised term?
  (define (group-item? item)
    (match item
      [(cr:group _ _ _) #t]
      [(cr:leaf _ _) #f]))

  ;; The items a group holds, in order.
  (define (group-items item)
    (match item
      [(cr:group _ inner _) inner]
      [(cr:leaf _ _) '()]))

  ;; Is the atom `fun` these items spell the start of a lambda: the word, its
  ;; parameters' group, and then `->`? A `fun name/arity` stands in a directive
  ;; and not in a clause, and `fun` of a group's own is a value like any other
  ;; (§6.3, Note [A body's names]).
  (define (lambda-at? item more)
    (and (word-item-at? item "fun")
         (pair? more) (group-item? (car more))
         (pair? (cdr more)) (operator-item? (cadr more) "->")))

  ;; A lambda, wherever it stands (§6.3): its three runs are its parameters, its
  ;; body — a goal's — and what follows its `end`, which is the position the
  ;; lambda stood in.
  (define (declare-lambda! w more at)
    (declare-body-run! w (group-items (car more)) cr:value_position)
    (declare-body-run! w (lambda-body (cddr more)) cr:goal_position)
    (declare-body-run! w (lambda-tail (cddr more)) at))

  ;; The items of a lambda's body: the ones up to the word `end`, and all of
  ;; them when the lambda has none, which YCHR would refuse.
  (define (lambda-body items)
    (if (or (null? items) (word-item-at? (car items) "end"))
        '()
        (cons (car items) (lambda-body (cdr items)))))

  ;; The items after a lambda's `end`: the run that follows the lambda.
  (define (lambda-tail items)
    (cond
      [(null? items) '()]
      [(word-item-at? (car items) "end") (cdr items)]
      [else (lambda-tail (cdr items))]))

  ;; Is this item an unquoted atom spelling word? `is` is a word of the dialect
  ;; and an atom to the reader, and a quoted `'is'` is a name.
  (define (word-item-at? item word)
    (match item
      [(cr:leaf tok quoted)
       (and (not quoted) (cr:atom? (cr:token-kind tok))
            (string=? (cr:token-text tok) word))]
      [(cr:group _ _ _) #f]))

  ;;; The imports

  #| Note [What a `use_module` gives a page]

  §6.2's second row declares nothing: a module is no declaration of the
  language, and what a page can draw for the directive is the module's name,
  which links to the file `M.chr` names (§6.3), and each entry of its import
  list, which links to the declaration it names in that file.

  Both are sites, minted in the walk that declares, for the reason a
  declaration's site is (Note [A declaration is a position, too]): a second
  walk over the sentences could disagree with this one about where a token
  stands.

  - the module's name is a `module_site`, on the name's token, with no anchor
    and no row: a module is nothing a page anchors;
  - each entry of the list is an `unplaced_site`, on the entry's own name
    token, carrying the row the entry names. The shapes are an export list's
    (`type(T/N)`, `c/N`, `fun f/N`), so `export-entry` reads them and no new
    parser is written for a list of imports.

  An entry names the other module's declaration, so this file's own
  declarations must not claim it: `place-sites` leaves every entry site
  alone (`import-entry-site?`), and so does the report, where an entry the
  lookup finds nothing for is plain text and not a gap (§4.7).

  `use_module(library(L))` names a library, which §6.2 says is external: the
  run has no file for it, so no site is minted and the tokens stay plain. The
  import is kept, spelled `library(L)`, because "this file leans on a
  library the repo has no source for" is what the report's second section
  asks (D29). A module actually named `library` would be read as that
  external form, which is what §6.2's row says a `library(...)` module is;
  no file of the repo has one.
  |#

  ;; What one `use_module` gives the walk (Note [What a use_module gives a
  ;; page]): the module's name, the entries of its list, and the import they
  ;; make. The directive's whole argument list is one group, `use_module(...)`
  ;; — `module`'s own shape, and why the header is read with a `group-at` too
  ;; (`module-directive`).
  (define (declare-import! w rest)
    (let ([args (group-at rest 0)])
      (if args
          (match args
            [(cons name-item more)
             (let ([tok (item-name-token name-item)])
               (if tok (declare-import-name! w tok more) (void)))]
            [else (void)])
          (void))))

  ;; One `use_module`, read from the token of the name it gives: the word
  ;; `library` makes a library of the rest, and any other word a module.
  (define (declare-import-name! w tok rest)
    (let ([word (atom-name tok)])
      (if (string=? word "library")
          (declare-library! w rest)
          (declare-module! w tok word rest))))

  ;; `use_module(library(L))`, which has no file in the run and so no site.
  ;; A shape that names no library declares nothing.
  (define (declare-library! w rest)
    (let ([name (library-name (group-at rest 0))])
      (if name
          (add-import! w (cr:make-chr_import (string-append "library(" name ")")
                                             #f '()))
          (void))))

  ;; The name a `library(...)` group holds: its one item, when that item is
  ;; an atom and the group holds nothing else.
  (define (library-name group)
    (if group
        (match group
          [(cons item ()) (item-name item)]
          [else none])
        none))

  ;; `use_module(M)` or `use_module(M, [entries])`: one module site, one site
  ;; per entry in list order, and the import.
  (define (declare-module! w tok name rest)
    (let* ([list-items (import-list rest)]
           [entries (import-entries list-items)])
      (add-site! w (cr:make-site cr:module_site (cr:token-line tok)
                                 (cr:token-col tok) name 0 none none none none
                                 none none none))
      (for-each (lambda (entry) (add-entry-site! w entry)) entries)
      (add-import! w (cr:make-chr_import name (some? list-items) entries))))

  ;; The items of an import list, none when the directive has no list:
  ;; `use_module(M)` holds nothing after the name, and `use_module(M, [..])`
  ;; the comma and the group. An empty list is a list (`some '()`), which is
  ;; what an import that admits nothing says.
  (define (import-list rest)
    (match rest
      [(cons comma (cons item ()))
       (if (comma-item? comma)
           (match item
             [(cr:group _ inner _) (some inner)]
             [else none])
           none)]
      [else none]))

  ;; The entries of an import list, in list order: the shapes of an export
  ;; list's entries (§6.2), and no word for any other shape.
  (define (import-entries list-items)
    (if list-items
        (let loop ([rest (split-commas list-items)] [done '()])
          (cond
            [(null? rest) (reverse done)]
            [else
             (let ([entry (export-entry (car rest))])
               (loop (cdr rest)
                     (if entry (cons (import-entry entry) done) done)))]))
        '()))

  ;; One entry of an import list, from the declaration `export-entry` read it
  ;; as: the row it names, the name and arity it spells, and where it is
  ;; written — the position its site has.
  (define (import-entry decl)
    (cr:make-chr_import_entry (cr:declaration-kind decl)
                              (cr:declaration-name decl)
                              (cr:declaration-arity decl)
                              (cr:declaration-line decl)
                              (cr:declaration-col decl)))

  ;; One entry's site: unplaced, on the entry's own name token, carrying the
  ;; row the entry names so that a page knows what a link would land on.
  (define (add-entry-site! w entry)
    (add-site! w (cr:make-site cr:unplaced_site
                               (cr:chr_import_entry-line entry)
                               (cr:chr_import_entry-col entry)
                               (cr:chr_import_entry-name entry)
                               (cr:chr_import_entry-arity entry)
                               (some (cr:chr_import_entry-kind entry))
                               none none none none none none)))

  ;; Is this site one of these imports' entries? An entry names the other
  ;; module's declaration, so this file's own declarations claim none of
  ;; them, and a page draws one plain where the lookup finds nothing (§4.7).
  (define (import-entry-site? site imports)
    (some? (memp (lambda (import) (entry-at? site (cr:chr_import-entries import)))
                 imports)))

  ;; Does one of these entries stand where site stands? Two sites of one
  ;; file stand at one token each, so the position is the site's identity.
  (define (entry-at? site entries)
    (some? (memp (lambda (entry)
                   (and (= (cr:site-line site) (cr:chr_import_entry-line entry))
                        (= (cr:site-col site) (cr:chr_import_entry-col entry))))
                 entries)))

  ;;; The type names a declaration spells

  ;; The seven built-in type names (§6.2): YCHR's five (`Types.hs`'s
  ;; baseTypeNames) and the prelude's two. A page leaves them plain.
  (define (builtin-type? name)
    (some? (memp (lambda (builtin) (string=? builtin name))
                 '("int" "float" "string" "any" "type_name" "bool" "list"))))

  ;; Is this leaf a type name (Note [What is no site])? An atom, and not one
  ;; of the two words a function type is spelled with.
  (define (type-name-token? tok quoted)
    (and (cr:atom? (cr:token-kind tok))
         (if quoted
             #t
             (not (or (builtin-type? (cr:token-text tok))
                      (string=? (cr:token-text tok) "fun")
                      (string=? (cr:token-text tok) "end"))))))

  ;; The number of arguments a type name is given: the comma-separated items
  ;; of the group right after it, and 0 when nothing follows.
  (define (type-args-count rest)
    (let ([args (group-at rest 0)])
      (if args (length (split-commas args)) 0)))

  ;; The type names a type expression spells, in order (§6.2): an atom that
  ;; is one, and a group's items in order. A type name is a site from here,
  ;; and the declarations settle which kind it is once the file is walked
  ;; (Note [What is no site]).
  (define (declare-type-uses! w items)
    (match items
      [(cons item rest)
       (match item
         [(cr:leaf tok quoted)
          (if (type-name-token? tok quoted)
              (declare-type-name! w tok rest)
              (declare-type-uses! w rest))]
         [(cr:group _ inner _)
          (declare-type-uses! w inner)
          (declare-type-uses! w rest)])]
      [else (void)]))

  ;; One type name's site, and the walk of the type expression after it. A
  ;; name that is qualified — `sx:loc` — is one name: the module part is no
  ;; site of its own and links to nothing, and the group after the second part
  ;; gives its arguments. §6.3 lists qualified names among the forms the repo
  ;; doesn't use, so the page draws the whole text plain.
  (define (declare-type-name! w tok rest)
    (match rest
      [(cons colon (cons second more))
       (let ([name (if (operator-item? colon ":") (item-name second) none)])
         (if name
             (begin
               (add-type-site! w tok (string-append (atom-name tok) ":" name)
                               (type-args-count more))
               (declare-type-uses! w more))
             (declare-whole-name! w tok rest)))]
      [else (declare-whole-name! w tok rest)]))

  ;; The site of a type name that is one token, and the walk after it.
  (define (declare-whole-name! w tok rest)
    (add-type-site! w tok (atom-name tok) (type-args-count rest))
    (declare-type-uses! w rest))

  ;; One type name's site: unplaced until the file's declarations say whether
  ;; a type of that name stands in it (Note [What is no site]), and then
  ;; until the lookup says which module it comes from (§6.3). A type name asks
  ;; one row and no fallback.
  (define (add-type-site! w tok name arity)
    (add-site! w (make-unplaced-site tok name arity (some cr:dk_type) none)))

  ;;; The header

  ;; Is this sentence `:- module(...)`?
  (define (module-items? items)
    (match items
      [(cons first (cons head _))
       (and (colon-dash? first) (word-item? head module-word?))]
      [else #f]))

  ;; The file's header (spec §6.2): the module's name and the entries of its
  ;; export list, each none when the directive is not there. No export list
  ;; at all is none too — YCHR reads `:- module(m).` as "exports
  ;; everything". The first `:- module` directive is the header; a second one
  ;; declares nothing.
  (define (header-of sentences)
    (let loop ([rest sentences])
      (cond
        [(null? rest) (values none none)]
        [(module-items? (cr:sentence-items (car rest)))
         (module-directive (cr:sentence-items (car rest)))]
        [else (loop (cdr rest))])))

  ;; What one `:- module(...)` directive says.
  (define (module-directive items)
    (let ([body (group-at items 2)])
      (if body
          (values (item-name (car body)) (export-entries (group-at body 2)))
          (values none none))))

  ;; The entries of an export list, as declarations in header order: an
  ;; entry names what it would declare, and none of its own here (they are
  ;; the `exp:` ones, or the links, once the file is walked). The three
  ;; shapes §6.2 gives a row, and nothing for any other (`type(T/N, [C,
  ;; ...])`, `macro(f/1)`, `op(...)`; the repo uses none). The argument is an
  ;; `opt`: `none` is a header with no export list at all, which exports
  ;; everything, and `some '()` one that exports nothing.
  (define (export-entries export-list)
    (if export-list
        (some (let loop ([rest (split-commas export-list)] [done '()])
                (cond
                  [(null? rest) (reverse done)]
                  [else
                   (let ([entry (export-entry (car rest))])
                     (loop (cdr rest) (if entry (cons entry done) done)))])))
        none))

  ;; One export entry, or none for a shape that names nothing.
  (define (export-entry entry)
    (match entry
      [(cons first rest)
       (let ([tok (item-name-token first)])
         (if tok
             (let ([word (atom-name tok)])
               (cond
                 [(string=? word "type") (type-entry rest)]
                 [(string=? word "fun") (slash-entry cr:dk_function rest)]
                 [(string=? word "macro") none]
                 [(string=? word "op") none]
                 [else (slash-entry cr:dk_constraint entry)]))
             none))]
      [else none]))

  ;; `type(T/N)`: the group after the word, holding one `T/N` and nothing
  ;; after it.
  (define (type-entry rest)
    (match rest
      [(cons group ())
       (match group
         [(cr:group _ inner _) (slash-entry cr:dk_type inner)]
         [else none])]
      [else none]))

  ;; `NAME/ARITY` alone, as a declaration of kind: none for any other shape.
  (define (slash-entry kind items)
    (match items
      [(cons name-item (cons slash (cons arity-item ())))
       (let ([tok (item-name-token name-item)]
             [arity (item-number arity-item)])
         (cond
           [(not tok) none]
           [(not (operator-item? slash "/")) none]
           [(not arity) none]
           [else (some (cr:make-declaration kind (atom-name tok) none
                                            (cr:token-line tok)
                                            (cr:token-col tok)
                                            none none arity #t none none))]))]
      [else none]))

  ;;; The export marks

  ;; The file's declarations with the mark its header gives them (§6.2): a
  ;; `type(T/N)` entry stands for the type and all its constructors and
  ;; labels, a `c/N` or `fun f/N` entry for the name it spells. A file with
  ;; no `:- module`, or one with no export list, exports everything it
  ;; declares (G7); a rule is in no export list, so a header that has one
  ;; never marks it.
  (define (mark-exports exports declarations)
    (map (lambda (decl)
           (cr:declaration-with-exported decl
                                         (exported? exports declarations decl)))
         declarations))

  ;; Does the header export decl, one of the file's declarations? A header with
  ;; no list exports every name it declares (G7), and a Note is no name: no
  ;; export list can hold one, so a Note is never exported (§7).
  (define (exported? exports declarations decl)
    (cond
      [(cr:dk_note? (cr:declaration-kind decl)) #f]
      [(not exports) #t]
      [else (exported-entry? exports declarations decl)]))

  ;; Does one of the file's entries land on decl? A rule and a Note are in no
  ;; export list — a Note is no name a `type(T/N)` or `c/N` entry can spell
  ;; (§7) —
  ;; and a name the list holds alone is an `exp:` by definition; every other
  ;; row asks whether an entry lands on it. A `type(T/N)` entry stands for its
  ;; type and for every constructor and label of it (§6.2), so those two rows
  ;; ask about the type they belong to.
  (define (exported-entry? exports declarations decl)
    (match (cr:declaration-kind decl)
      [(cr:dk_rule) #f]
      [(cr:dk_export) #t]
      [(cr:dk_note) #f]
      [(cr:dk_type) (entry-lands? exports declarations decl)]
      [(cr:dk_constructor) (type-entry-lands? exports declarations decl)]
      [(cr:dk_field) (type-entry-lands? exports declarations decl)]
      [(cr:dk_constraint) (entry-lands? exports declarations decl)]
      [(cr:dk_function) (entry-lands? exports declarations decl)]))

  ;; Does one of the entries land on decl? `find-entry-target` is the lookup
  ;; the header's own sites ask — and, since YCHR has one namespace for
  ;; constraints and functions, a `c/N` entry names a function when the file
  ;; declares no constraint of that name — so one rule decides both the link
  ;; an entry writes and the mark a declaration gets (§4.4, §4.6).
  (define (entry-lands? exports declarations decl)
    (some? (find (lambda (entry) (lands-on? entry declarations decl)) exports)))

  ;; Does the type a constructor or a field belongs to have an entry landing on
  ;; it? The declaration says which type that is; a field's owner is its
  ;; constructor, whose name two types may share, so the owner cannot decide
  ;; this. A row of no type has no such entry.
  (define (type-entry-lands? exports declarations decl)
    (let ([ty (cr:declaration-ty decl)])
      (if ty
          (let ([type-decl (find-named declarations cr:dk_type ty none)])
            (if type-decl
                (entry-lands? exports declarations type-decl)
                #f))
          #f)))

  ;; Does entry name decl, by the row it lands on?
  (define (lands-on? entry declarations decl)
    (let ([target (find-entry-target declarations
                                     (cr:declaration-kind entry)
                                     (cr:declaration-name entry)
                                     (cr:declaration-arity entry))])
      (and target (eq? target decl))))

  ;;; The header's two lists

  ;; The chunk the header's sentence makes: the `exp:` declaration of every
  ;; entry that names nothing this file declares, and one site on every
  ;; entry's own name token — the anchor it just minted, or a link to the
  ;; declaration it names (§4.4, D32). The `exp:` count is the export list's
  ;; own, in header order, which is how the Scheme resolver numbers its
  ;; `exp:`s.
  (define (header-product w declarations exports)
    (if exports
        (header-chunk! w declarations exports)
        (make-chunk #t '() '())))

  ;; One header, entry by entry, in header order.
  (define (header-chunk! w declarations exports)
    (let loop ([rest exports] [decls '()] [sites '()])
      (cond
        [(null? rest) (make-chunk #t (reverse decls) (reverse sites))]
        [else
         (let* ([entry (car rest)]
                [target (find-entry-target declarations
                                           (cr:declaration-kind entry)
                                           (cr:declaration-name entry)
                                           (cr:declaration-arity entry))])
           (if target
               (let ([anchor (cr:declaration-anchor target)])
                 (if anchor
                     (loop (cdr rest) decls
                           (cons (entry-use-site entry
                                                 (cr:declaration-kind target)
                                                 (some anchor))
                                 sites))
                     (loop (cdr rest) decls sites)))
               (let* ([anchor-name (anchor-name-of (cr:declaration-kind entry)
                                                  (cr:declaration-name entry)
                                                  (cr:declaration-arity entry))]
                      [base (exp-anchor anchor-name 1)]
                      [n (+ 1 (count-so-far w base))]
                      [anchor (exp-anchor anchor-name n)])
                 (bump! w base)
                 (loop (cdr rest)
                       (cons (export-declaration entry anchor) decls)
                       (cons (entry-def-site entry anchor) sites)))))])))

  ;; The use site an export entry makes: a link to the declaration it names,
  ;; on the entry's own name token.
  (define (entry-use-site entry kind anchor)
    (cr:make-site cr:use_site
                  (cr:declaration-line entry) (cr:declaration-col entry)
                  (cr:declaration-name entry) (cr:declaration-arity entry)
                  (some kind) anchor none none none none none))

  ;; The `exp:` declaration an export entry stands for: the export list's own
  ;; anchor, on the entry's own name token (D32).
  (define (export-declaration entry anchor)
    (cr:make-declaration cr:dk_export
                         (cr:declaration-name entry) (some anchor)
                         (cr:declaration-line entry) (cr:declaration-col entry)
                         none none (cr:declaration-arity entry) #t none none))

  ;; The site an `exp:` declaration's anchor is written on.
  (define (entry-def-site entry anchor)
    (cr:make-site cr:def_site
                  (cr:declaration-line entry) (cr:declaration-col entry)
                  (cr:declaration-name entry) (cr:declaration-arity entry)
                  (some cr:dk_export) (some anchor) none none none none none))

  ;; The declaration an export entry names: by its own kind — and, since YCHR
  ;; has one namespace for constraints and functions (§6.3), a `c/N` entry
  ;; also names a function when the file declares no constraint of that name.
  ;; A `type(T/N)` entry matches by name, preferring the type whose parameters
  ;; are N (YCHR's N says so); `c/N` and `fun f/N` by name and arity. A
  ;; mismatch makes no difference to a file that compiles.
  (define (find-entry-target declarations kind name arity)
    (if (eq? kind cr:dk_constraint)
        (let ([constraint (find-declaration declarations cr:dk_constraint name
                                           arity)])
          (if constraint
              (some constraint)
              (find-declaration declarations cr:dk_function name arity)))
        (find-declaration declarations kind name arity)))

  ;; The declaration of this file a name and arity land on: the first in file
  ;; order among those of kind, preferring one whose arity is the one written.
  ;; Nothing found is a name this file does not declare (Note [What is no
  ;; site]).
  (define (find-declaration declarations kind name arity)
    (let ([exact (find-named declarations kind name (some arity))])
      (if exact (some exact) (find-named declarations kind name none))))

  ;; The first declaration of this kind and name, whose arity is arity when
  ;; one is asked for.
  (define (find-named declarations kind name arity)
    (let loop ([rest declarations])
      (cond
        [(null? rest) none]
        [else
         (let ([decl (car rest)])
           (if (and (eq? (cr:declaration-kind decl) kind)
                    (string=? (cr:declaration-name decl) name)
                    (arity-fits? decl arity))
               (some decl)
               (loop (cdr rest))))])))

  ;; Is decl's arity the one asked for, or is none asked for?
  (define (arity-fits? decl arity)
    (if arity (= (cr:declaration-arity decl) arity) #t))

  ;;; §7's Notes, and the citations of them

  #| Note [What a `%` comment spells of a Note]

  A `.chr` comment is one `%` line, so a Note is a whole comment and a citation
  is a word inside one; the rules are §7's, and the shapes are this language's
  (Note [A Note and a citation are a run of a comment] in (ychr ground-types
  cx_chr)). Two things follow, and both are this walk's:

  - A Note is a comment holding *only* `Note [Title]`: the words at its start,
    and nothing after the `]` but blanks. A `%` line with prose around the words
    cites a Note and defines none (§7) — `% See Note [X] for why` is a citation
    of X.
  - A title may run over two `%` lines, and so may a citation's: a shape reads
    its own line and the next one when it is the comment after it, which is
    note-text's `two-line-text`. A `]` in a third line closes nothing (§7).

  The scan reads the token list and no sentence: a comment is in no sentence
  (§6.1), and a Note after the file's last `.` is a Note like any other.

  A Note's anchor is minted in file order among the declarations' — the walk
  mints a file's anchors as one stream, so a Note and a declaration of one name
  take `def:Foo` and `def:Foo:2` in the order they are written (§4.4).
  |#

  ;; A Note as the scan of a comment finds it: the title it names, the comment
  ;; it is (a site's position is a token's), and the run its title is drawn on —
  ;; from the `N` the scan found to the end of the words. The two are 0-based in
  ;; the comment's own text, which starts at its `%`: what the scan reads is the
  ;; body after the `%`, so the two are one more than the body's offsets.
  (define-record-type note
    (fields title token from to)
    (sealed #t))

  ;; A citation as the scan of a comment finds it (§7): its title, the comment
  ;; it is, the run it is drawn on, and the target its words wrote as they wrote
  ;; it — "(vhc std)", "ty.chr" — or none for a citation that names no file.
  (define-record-type citation
    (fields title token run target_text)
    (sealed #t))

  ;; The text of a comment after its `%`: what a Note's words and a citation's
  ;; are read in.
  (define (comment-body tok)
    (let ([text (cr:token-text tok)])
      (substring text 1 (string-length text))))

  ;; The text of the comment after tok when it stands on the next line, or none:
  ;; the second line of a title's window (Note [What a `%` comment spells of a
  ;; Note]).
  (define (next-comment-line tok following)
    (if (null? following)
        none
        (let ([next (car following)])
          (if (and (cr:line_comment? (cr:token-kind next))
                   (= (cr:token-line next) (+ (cr:token-line tok) 1)))
              (some (comment-body next))
              none))))

  ;; The index in a comment's text of the `N` of the `Note [` it opens with, or
  ;; none (§7): the `%` is off, so it is the first word that is no blank.
  (define (note-start body)
    (let ([rest (trim-open body)])
      (if (starts-with? rest note-prefix)
          (some (- (string-length body) (string-length rest)))
          none)))

  ;; Is there nothing but blanks between from and to of text?
  (define (blank-between? text from to)
    (if (>= from to)
        #t
        (if (blank-char? (string-ref text from))
            (blank-between? text (+ from 1) to)
            #f)))

  ;; Is the `]` at close the last thing on its line of the window? A Note holds
  ;; only its words (§7).
  (define (holds-only? window first-len close)
    (if (< close first-len)
        (blank-between? window (+ close 1) first-len)
        (blank-between? window (+ close 1) (string-length window))))

  ;; The Note the comment tok defines, or none (§7): a comment holding only
  ;; `Note [Title]`, its title on this line or the next (Note [What a `%`
  ;; comment spells of a Note]).
  (define (note-of-comment tok following)
    (let* ([body (comment-body tok)]
           [window (two-line-text body (next-comment-line tok following))]
           [start (note-start body)])
      (if start
          (let ([close (char-index #\] window)]
                [title-start (+ start (string-length note-prefix))])
            (cond
              [(not close) none]
              [(<= close title-start) none]
              [(not (holds-only? window (string-length body) close)) none]
              [else
               (let ([title (joined-title (substring window title-start close))])
                 (if (string=? title "")
                     none
                     (some (make-note title tok (+ 1 start)
                                      (+ 1 (title-run-end close body))))))]))
          none)))

  ;; The citations the comment tok holds, in order (§7): every `Note [` and
  ;; `Notes [` from column start, its words read by note-text's scan, which the
  ;; two languages share. start is past a Note's own title: its words are no
  ;; citation of itself.
  (define (citations-of tok following start)
    (map (lambda (text)
           (make-citation (citation-text-title text) tok
                          (cr:make-comment_run
                           (citation-text-line text)
                           (+ 1 (citation-text-from text))
                           (+ 1 (citation-text-to text)))
                          (citation-text-target text)))
         (comment-citations (comment-body tok) start
                            (next-comment-line tok following))))

  ;; The two things one comment gives the walk, in order: the Note it defines,
  ;; and the citations it writes.
  (define (comment-scan tok following)
    (let ([note (note-of-comment tok following)])
      (values note
              (citations-of tok following (if note (note-to note) 0)))))

  ;; Every Note and citation of a file, in file order (§7): one pass over the
  ;; tokens, which is where both stand — a comment is the only place either is
  ;; written.
  (define (scan-comments tokens)
    (let loop ([rest tokens] [notes '()] [citations '()])
      (cond
        [(null? rest) (values (reverse notes) (reverse citations))]
        [(cr:line_comment? (cr:token-kind (car rest)))
         (let-values ([(note here) (comment-scan (car rest) (cdr rest))])
           (loop (cdr rest)
                 (if note (cons note notes) notes)
                 (onto here citations)))]
        [else (loop (cdr rest) notes citations)])))

  ;; The Note's declaration and its site, minted from the count of the title's
  ;; anchor base in file order — a Note is a declaration of its file whose row
  ;; is `dk_note` (Note [A Note and a citation are a run of a comment] in (ychr
  ;; ground-types cx_chr)).
  (define (mint-note! w note)
    (let* ([title (note-title note)]
           [tok (note-token note)]
           [base (def-anchor title 1)]
           [n (+ 1 (count-so-far w base))]
           [anchor (def-anchor title n)])
      (bump! w base)
      (add-note! w
                 (cr:make-declaration cr:dk_note title (some anchor)
                                      (cr:token-line tok) (cr:token-col tok)
                                      none none 0 #f none none)
                 (cr:make-site cr:note_site (cr:token-line tok)
                               (cr:token-col tok) title 0 (some cr:dk_note)
                               (some anchor) none none
                               (some (cr:make-comment_run 0 (note-from note)
                                                       (note-to note)))
                               none none))))

  ;; Every pending Note minted, in file order: what the walk does once the last
  ;; sentence is passed, since every Note is before the end of the file.
  (define (mint-notes! w notes)
    (for-each (lambda (note) (mint-note! w note)) notes))

  ;; The Notes written before line, minted, and the ones not yet: the walk mints
  ;; a file's anchors in file order (Note [What a `%` comment spells of a Note]).
  (define (mint-notes-before! w notes line)
    (cond
      [(null? notes) '()]
      [(< (cr:token-line (note-token (car notes))) line)
       (mint-note! w (car notes))
       (mint-notes-before! w (cdr notes) line)]
      [else notes]))

  ;;; The walk over the sentences

  ;; One sentence's chunk: the class positions it decides, then what it
  ;; declares and the sites those declarations carry, in file order. The two
  ;; lists of sites — the sentence's own and the body names' — are merged in
  ;; (line, col) order, since two walks minted them (Note [A body's names]).
  ;; The `:- module` sentence's chunk is left empty: its lists come from pass 2
  ;; (Note [The two passes agree]).
  (define (sentence-chunk! w sentence)
    (walker-declarations-set! w '())
    (walker-sites-set! w '())
    (walker-body-sites-set! w '())
    (let ([items (cr:sentence-items sentence)])
      (mint-positions! w items)
      (if (module-items? items)
          (make-chunk #t '() '())
          (begin
            (declare-items! w items)
            (make-chunk #f (reverse (walker-declarations w))
                        (site-merge (reverse (walker-sites w))
                                    (reverse (walker-body-sites w))))))))

  ;; The class positions one sentence decides (Note [A declaration is a
  ;; position, too]): a directive's head, or a rule's name.
  (define (mint-positions! w items)
    (let ([head (directive-head items)])
      (if head
          (add-position! w head cr:class_directive)
          (let ([rule (rule-name-token items)])
            (if rule (add-position! w rule cr:class_rule) (void))))))

  ;; What a sentence declares (§6.2's table): a directive's own row, or a
  ;; rule's, and the runs of the variables of the clause it is (§6.3). Anything
  ;; else — an equation with or without a guard, an unnamed rule, a
  ;; `use_module`, a directive that declares nothing — declares nothing, and the
  ;; page is drawn all the same (D3).
  (define (declare-items! w items)
    (let ([head (directive-head items)])
      (if head
          (declare-directive! w head (drop items 2))
          (declare-sentence! w items))))

  ;; The first line of a sentence: the line of its first item's first token. The
  ;; reader ends a sentence only when it has an item (chr-read's `sentence!`),
  ;; so there is always one to ask.
  (define (sentence-line sentence)
    (let-values ([(line col) (item-start (car (cr:sentence-items sentence)))])
      line))

  ;; The chunks of a file's sentences, in file order: a named loop, since the
  ;; walk's effects mint anchors in order and `map` promises no order (§13). The
  ;; Notes before each sentence are minted as it is reached, so that a Note and
  ;; a declaration share one count in file order (Note [What a `%` comment
  ;; spells of a Note]).
  (define (chunks-of! w sentences notes)
    (let loop ([rest sentences] [pending notes] [done '()])
      (cond
        [(null? rest)
         (mint-notes! w pending)
         (reverse done)]
        [else
         (let ([pending (mint-notes-before! w pending (sentence-line (car rest)))])
           (loop (cdr rest) pending
                 (cons (sentence-chunk! w (car rest)) done)))])))

  ;; more's elements consed onto acc, which holds a reversed list: one cons
  ;; per element, and the caller reverses once (§13).
  (define (onto more acc)
    (let loop ([rest more] [acc acc])
      (cond
        [(null? rest) acc]
        [else (loop (cdr rest) (cons (car rest) acc))])))

  ;; The file's declarations and its Notes as one list in file order (§7): the
  ;; two are each in that order already, and no Note shares a position with a
  ;; declaration, since a Note's is a comment's.
  (define (merge-declarations declarations notes)
    (cond
      [(null? notes) declarations]
      [(null? declarations) notes]
      [(declaration-before? (car notes) (car declarations))
       (cons (car notes) (merge-declarations declarations (cdr notes)))]
      [else (cons (car declarations)
                  (merge-declarations (cdr declarations) notes))]))

  ;; Is a's position before b's, in (line, col) order?
  (define (declaration-before? a b)
    (let ([line-a (cr:declaration-line a)] [line-b (cr:declaration-line b)])
      (or (< line-a line-b)
          (and (= line-a line-b)
               (< (cr:declaration-col a) (cr:declaration-col b))))))

  ;; The sites of a file's comments (§7): one per citation, at the comment's own
  ;; position and standing for its run. What the citation names is placed by the
  ;; run's lookup, which reads target_text (code-explorer chr-index).
  (define (citation-sites citations)
    (map (lambda (citation)
           (let ([tok (citation-token citation)])
             (cr:make-site cr:citation_site (cr:token-line tok)
                           (cr:token-col tok) (citation-title citation) 0 none
                           none none none (some (citation-run citation))
                           (citation-target_text citation) none)))
         citations))

  ;; The file's sites as one list in (line, col) order: what the sentences
  ;; declare, and what the comments do. The markup's cursor only moves forward,
  ;; so the order is the page's (§4.4); a Note and a citation in one comment are
  ;; drawn in the order of their runs (markup's check-runs!).
  (define (order-sites declaration-sites note-sites citation-sites)
    (site-merge (site-merge declaration-sites note-sites) citation-sites))

  ;; Two lists of sites, each in (line, col) order, as one.
  (define (site-merge one other)
    (cond
      [(null? one) other]
      [(null? other) one]
      [(site-before? (car other) (car one))
       (cons (car other) (site-merge one (cdr other)))]
      [else (cons (car one) (site-merge (cdr one) other))]))

  ;; Is a's position before b's, in (line, col) and then run order: two names of
  ;; one comment are drawn in the order their runs are written.
  (define (site-before? a b)
    (let ([line-a (cr:site-line a)] [line-b (cr:site-line b)])
      (cond
        [(< line-a line-b) #t]
        [(> line-a line-b) #f]
        [(< (cr:site-col a) (cr:site-col b)) #t]
        [(> (cr:site-col a) (cr:site-col b)) #f]
        [else (run-before? (cr:site-run a) (cr:site-run b))])))

  ;; Is run a's start before run b's? A site with no run is drawn first, and no
  ;; two such sites share a position.
  (define (run-before? a b)
    (cond
      [(not a) #t]
      [(not b) #f]
      [else (< (cr:comment_run-from a) (cr:comment_run-from b))]))

  ;; The file's declarations and its sites, in file order: pass 1's chunks,
  ;; with the header's own two lists where the first `:- module` directive
  ;; stands (Note [The two passes agree]).
  (define (assembly chunks product)
    (let loop ([rest chunks] [decls '()] [sites '()] [filled? #f])
      (cond
        [(null? rest) (values (reverse decls) (reverse sites))]
        [(and (chunk-header? (car rest)) (not filled?))
         (loop (cdr rest)
               (onto (chunk-declarations product) decls)
               (onto (chunk-sites product) sites)
               #t)]
        [else
         (loop (cdr rest)
               (onto (chunk-declarations (car rest)) decls)
               (onto (chunk-sites (car rest)) sites)
               filled?)])))

  ;; Every type name placed, now that the file's declarations are known: a
  ;; name a `chr_type` or an `opaque_type` of this file declares is a
  ;; `use_site` that links to it, and any other stays unplaced (Note [What is
  ;; no site]). An import's entry names another module's declaration, so it is
  ;; no type name of this file's and the lookup places it (Note [What a
  ;; use_module gives a page]).
  (define (place-sites declarations sites imports)
    (map (lambda (site)
           (if (import-entry-site? site imports)
               site
               (place-site declarations site)))
         sites))

  ;; One site placed, if it is a name waiting for an answer: a type name against
  ;; the file's own types (§6.2), and a body name against the rows it asks
  ;; (Note [A body's names]). The target is the first of those rows and a value's
  ;; is a function, so a value lands here as a goal does. An entry of an import
  ;; list is neither, and `place-sites` leaves it for §6.3's lookup (Note [What a
  ;; `use_module` gives a page]).
  (define (place-site declarations site)
    (if (cr:unplaced_site? (cr:site-kind site))
        (let ([target (cr:site-target site)])
          (if target
              (match target
                [(cr:dk_type) (place-type-site declarations site)]
                [(cr:dk_constraint) (place-body-site declarations site)]
                [(cr:dk_function) (place-body-site declarations site)]
                [(cr:dk_constructor) site]
                [(cr:dk_field) site]
                [(cr:dk_rule) site]
                [(cr:dk_export) site]
                [(cr:dk_note) site])
              site))
        site))

  ;; The type name a site spells, placed against the file's own declarations:
  ;; the first type of that name, preferring the one whose parameter count is
  ;; the one written (§6.2, Note [What is no site]).
  (define (place-type-site declarations site)
    (let ([target (find-declaration declarations cr:dk_type
                                    (cr:site-name site) (cr:site-arity site))])
      (if target (link-site site target) site)))

  ;; The body name a site spells, placed against this file's declarations: the
  ;; row that answered becomes the site's target and the fallback is cleared, so
  ;; the site names the row it landed on (Note [A body's names]). A name no row
  ;; answers stays as the walk minted it, both rows and no anchor.
  (define (place-body-site declarations site)
    (let ([target (find-body-declaration declarations site any-declaration?)])
      (if target
          (answered-site site target)
          site)))

  ;; site, with the row of the declaration that answered it, and no fallback to
  ;; ask again: a placed site asks nothing (cx_chr's `site`).
  (define (answered-site site target)
    (let ([linked (link-site site target)])
      (cr:site-with-fallback
       (cr:site-with-target linked (some (cr:declaration-kind target)))
       none)))

  ;; site, the use of the name target declares.
  (define (link-site site target)
    (let ([anchor (cr:declaration-anchor target)])
      (if anchor
          (cr:site-with-kind (cr:site-with-anchor site (some anchor)) cr:use_site)
          site)))

  ;;; The file

  ;; The name a file with no `:- module` shows: its path's last component
  ;; without its `.chr` (G7). `vhc/chr/ir.chr` is `ir`. A page that must name
  ;; the module a link lands in asks this too, for a file the run's list has
  ;; not (§6.3, code-explorer chr-markup).
  (define (module-from-path path)
    (let ([len (string-length path)])
      (let loop ([i (- len 1)])
        (cond
          [(< i 0) (without-chr path 0)]
          [(char=? (string-ref path i) #\/) (without-chr path (+ i 1))]
          [else (loop (- i 1))]))))

  ;; path from index from, without its `.chr` suffix when it has one.
  (define (without-chr path from)
    (let ([len (string-length path)])
      (if (and (>= (- len from) 4)
               (string=? (substring path (- len 4) len) ".chr"))
          (substring path from (- len 4))
          (substring path from len))))

  ;; The declarations of one readable file: two passes over its sentences and
  ;; the header's lists between them (Note [The two passes agree]).
  (define (walk text sentences tokens path)
    (let* ([w (new-walker text)])
      (let-values ([(notes citations) (scan-comments tokens)])
        (let* ([chunks (chunks-of! w sentences notes)]
               [declarations (reverse (walker-all w))]
               [positions (reverse (walker-positions w))]
               [imports (reverse (walker-imports w))]
               [variables (reverse (walker-variables w))])
          (let-values ([(name exports) (header-of sentences)])
            (let* ([product (header-product w declarations exports)])
              (let-values ([(all-declarations all-sites) (assembly chunks product)])
                (let* ([with-notes (merge-declarations all-declarations
                                                       (reverse (walker-notes w)))]
                       [declared (mark-exports exports with-notes)]
                       [sites (order-sites (place-sites declared all-sites imports)
                                           (reverse (walker-note-sites w))
                                           (citation-sites citations))])
                  (cr:make-chr_info
                   (some (or name (module-from-path path)))
                   declared
                   sites
                   positions
                   imports
                   variables)))))))))

  ;; What one read of a YCHR text declares (§6.2): its module, every
  ;; declaration with its anchor, its export mark and the label and type text
  ;; a field has, the name sites, the class positions, the `use_module`s and the
  ;; variable occurrences, in file order. text is the file's own words, which a
  ;; field's type text is a slice of (§6.4, Note [A field's type text]); path is
  ;; the file's path in the repo, which names a file with no `:- module` (G7).
  ;; Pure: no I/O, no state outside the call, and nothing it can raise on — a
  ;; file the reader gave up on declares nothing.
  (define (chr-info text result path)
    (match result
      [(cr:read_ok tokens sentences) (walk text sentences tokens path)]
      [(cr:read_failed err) (cr:make-chr_info none '() '() '() '() '())])))
