;;; The Scheme names §6.4 generates for a module's declarations (spec §6.4,
;;; D10): `T-type?`, `make-C`, `C?`, `C`, `C-L`, `C-with-L` and `C-i`, each
;;; with the row it lands on and the anchor it lands at, made from the `.chr`
;;; source and from nothing else — and, beside them, the constructors' own
;;; names, which §6.4 does not spell and a `match` pattern's head does (D44).
;;;
;;; A name YCHR would have to escape is not here: §6.4 has the explorer leave
;;; it unresolved and report it (G15), so the table holds the names whose
;;; source spelling YCHR keeps as it is.
;;;
;;; The words a page shows for a name (G5) are made here too, once per file:
;;; a Scheme file that imports `(ychr ground-types M)` gets each name with its
;;; anchor and that sentence, so a page formats nothing (Note [A schema in a
;;; Scheme page] in code-explorer chr's cx_chr).
;;;
;;; Nothing here reads `build/gen`. The schema files there are the oracle a
;;; test compares this against, never an input (D10): a name the build gives
;;; that this file does not is a bug in the reading of the source, and the
;;; test says so.
;;;
;;; A module name YCHR escapes is out of scope. `defaultLibraryName` runs it
;;; through `encodeNameStart`, so such a library is `(ychr ground-types
;;; __u…__)` while its schema file is still `M.schema.scm`. No module of the
;;; repo escapes, and `gen-types.sh` takes the module from the file's name,
;;; so nothing here decodes one.
(library (code-explorer chr-schema)
  (export
    ;; Whether a source name is one YCHR keeps as it is
    plain-name? plain-start-name?
    ;; The table of one module's names, its own names, and its two lookups
    module-schema schema-names schema-ctor-names schema-generated
    ;; What a page shows for a name, and the table an import gets
    title-of build-schema-module)
  (import (chezscheme) (vhc std) (vhc match)
          (prefix (ychr ground-types cx_chr) cr:))

  #| Note [A name is a function of one declaration]

  §6.4's table needs nothing that a `.chr` file's declarations do not already
  say, so this file is a fold over them and reads no sentence: `T-type?` is a
  dk_type with at least one dk_constructor whose ty is its name; `make-C`,
  `C?` and `C` are a dk_constructor, nullary or not; `C-L`, `C-with-L` and
  `C-i` are a dk_field, labelled or not. The anchor each name carries is the
  one its declaration minted (code-explorer chr-decl), never one computed
  again: a link needs no lookup and cannot disagree with the page it lands on
  (§4.4, D32).

  The rules are YCHR's, in `SchemeTypes.hs` at f425e2a4. `typePredName` gives
  Nothing for a type with no constructor, so a type's count is what decides a
  `T-type?` and "is it opaque" is no second rule. `ctorNames` gives a
  constructor's value, predicate and accessors, and it is where `C` alone,
  `C-i` and the absence of `C-with-i` come from. §6.4's table restates those
  rules, and `checker/schema.sls`'s Note [Generated names] is the checker's
  reading of them; the `C-i`-only row is this task's decision (G14), and the
  one row §6.4 does not spell out.

  The table is built once per file, where the declarations are in hand
  (code-explorer chr-index), and holds a string table next to the list: a
  Scheme file's use of a name is one lookup, not a walk of the module, and
  the list keeps the file's own order so that a caller never sorts.

  One name §6.4's table does not spell is a constructor's own name, and it is
  the name a `match` pattern's head writes (D44): a library offers
  `make-circle` and `circle?`, never `circle`. `ctorNames` gives a constructor
  its own name as the value when it takes no field, which is the `C` §6.4
  already has, so the own lane is the constructors that have one and nothing
  for the others: one entry per spelling, and the table's two views still
  agree. It is a second list, appended to the first where a Scheme file
  imports the module, so that a prefix, an `only`, an `except` and a `rename`
  apply to it as to any name of the library (code-explorer scheme-import).
  |#

  ;;; The names YCHR keeps (§6.4, G15)

  ;; Is ch one of the characters text spells? A name's character set, written
  ;; once as the string YCHR writes it.
  (define (char-member? ch text)
    (let loop ([i 0])
      (cond
        [(= i (string-length text)) #f]
        [(char=? (string-ref text i) ch) #t]
        [else (loop (+ i 1))])))

  ;; Is ch an ASCII letter? Not `char-alphabetic?`, which is true of letters
  ;; YCHR escapes.
  (define (ascii-letter? ch)
    (or (and (char<=? #\a ch) (char<=? ch #\z))
        (and (char<=? #\A ch) (char<=? ch #\Z))))

  ;; The characters YCHR keeps in a name anywhere (`encodeName`): the ASCII
  ;; letters, the ASCII digits, and sixteen marks.
  (define (kept-char? ch)
    (or (ascii-letter? ch)
        (and (char<=? #\0 ch) (char<=? ch #\9))
        (char-member? ch "!$%&*<=>?^_~+-.@")))

  ;; The characters a name may start with (`encodeNameStart`): the ASCII
  ;; letters and twelve of the marks. A digit and `+ - . @` are escaped there.
  (define (start-char? ch)
    (or (ascii-letter? ch) (char-member? ch "!$%&*<=>?^_~")))

  ;; Is every character of name from i on one YCHR keeps? An empty rest is
  ;; every character of it.
  (define (kept-from? name i)
    (let loop ([i i])
      (cond
        [(= i (string-length name)) #t]
        [(kept-char? (string-ref name i)) (loop (+ i 1))]
        [else #f])))

  ;; Does YCHR keep this source name as it is in a name's middle or end
  ;; (`encodeName`)? So `a b` is no plain name and `a.b` is.
  (define (plain-name? name) (kept-from? name 0))

  ;; And as an identifier's first character (`encodeNameStart`)? `2t` and
  ;; `.x` are not, `t2` and `x.y` are, and no name is the empty name.
  (define (plain-start-name? name)
    (and (> (string-length name) 0)
         (start-char? (string-ref name 0))
         (kept-from? name 1)))

  ;;; The table

  ;; One module's generated names, in file order, the one each name has, and
  ;; the constructors' own names (D44), which a library offers after §6.4's.
  (define-record-type schema
    (fields names by-name ctor-names)
    (sealed #t))

  ;; The names §6.4 generates for a module, from the module's declarations in
  ;; file order (Note [A name is a function of one declaration]), and the
  ;; constructors' own names beside them. Each lane keeps the file's order — a
  ;; type's before its constructors' and a constructor's before its fields' —
  ;; and a library offers §6.4's first, then the other.
  (define (module-schema declarations)
    (let* ([tables (tables-of declarations)]
           [names (names-of tables declarations)]
           [ctor-names (own-names tables declarations)])
      (make-schema names (name-table names) ctor-names)))

  ;; §6.4's name for name, none when this module generates none of that
  ;; spelling: the tests' way into the table, which a run does not use. A
  ;; resolver reads the schema library's own two views instead (§5.5, cx_chr's
  ;; schema_module), since a name is a module's through an import, not alone.
  (define (schema-generated schema name)
    (hashtable-lookup (schema-by-name schema) name))

  ;; One entry per name, keyed by the name: YCHR refuses a schema where two
  ;; declarations give the same name (`TypesNameCollision`), so no entry
  ;; overwrites another.
  (define (name-table names)
    (let ([table (make-hashtable string-hash string=?)])
      (for-each (lambda (name)
                  (hashtable-set! table (cr:generated_name-name name) name))
                names)
      table))

  ;;; The names of one file

  ;; What one walk of a file's declarations gives the table: how many
  ;; constructors each type has, and each constructor's field declarations in
  ;; file order. One walk, since one set of declarations says both, and a
  ;; file of a hundred constructors would otherwise take a hundred folds.
  (define-record-type file-tables
    (fields constructors fields)
    (sealed #t))

  ;; The two tables of one file.
  (define (tables-of declarations)
    (let ([constructors (make-hashtable string-hash string=?)]
          [field-table (make-hashtable string-hash string=?)])
      (for-each (lambda (decl) (table-declaration! constructors field-table decl))
                declarations)
      (make-file-tables constructors field-table)))

  ;; One declaration into the tables, by its row: a constructor counts for its
  ;; type, and a field joins its own constructor's. The other five rows of
  ;; §6.2's table say nothing to either.
  (define (table-declaration! constructors field-table decl)
    (match (cr:declaration-kind decl)
      [(cr:dk_constructor)
       (let ([ty (cr:declaration-ty decl)])
         (when ty
           (hashtable-set! constructors ty (+ 1 (counted constructors ty)))))]
      [(cr:dk_field)
       (let ([ty (cr:declaration-ty decl)]
             [owner (cr:declaration-owner decl)])
         (when (and ty owner) (add-field! field-table ty owner decl)))]
      [else (void)]))

  ;; How many constructors this table has counted for type name so far.
  (define (counted table name)
    (let ([count (hashtable-lookup table name)])
      (if count count 0)))

  ;; decl joined to the fields of owner, a constructor of the type ty. A
  ;; field's owner is a name two types may share, so the type is the outer
  ;; key, and a type's inner table is made by its first field.
  (define (add-field! table ty owner decl)
    (let* ([by-owner (hashtable-lookup table ty)]
           [inner (if by-owner by-owner (make-hashtable string-hash string=?))])
      (let ([old (hashtable-lookup inner owner)])
        (hashtable-set! inner owner (if old (cons decl old) (list decl))))
      (hashtable-set! table ty inner)))

  ;; The fields of one constructor of one type, in file order.
  (define (fields-of tables ty con-name)
    (let ([by-owner (hashtable-lookup (file-tables-fields tables) ty)])
      (if by-owner
          (let ([field-decls (hashtable-lookup by-owner con-name)])
            (if field-decls (reverse field-decls) '()))
          '())))

  ;; The names of one lane of a file's declarations, in file order: §6.4's, or
  ;; the constructors' own when own? (D44). A field's names are its
  ;; constructor's, so the walk takes them there (Note [A name is a function of
  ;; one declaration]). The tables come from the caller, which built them: one
  ;; walk of the file, however many lanes read it.
  (define (declaration-names-of tables declarations own?)
    (let loop ([rest declarations] [done '()])
      (cond
        [(null? rest) (reverse done)]
        [else
         (loop (cdr rest)
               (onto (declaration-names-in tables (car rest) own?) done))])))

  ;; A file's §6.4 names, in file order.
  (define (names-of tables declarations)
    (declaration-names-of tables declarations #f))

  ;; The constructors' own names, in file order (D44). `own-name` skips the
  ;; constructors §6.4's lane already spells.
  (define (own-names tables declarations)
    (declaration-names-of tables declarations #t))

  ;; more's elements consed onto acc, which holds a reversed list: one cons
  ;; per element, and the caller reverses once (§13).
  (define (onto more acc)
    (let loop ([rest more] [acc acc])
      (cond
        [(null? rest) acc]
        [else (loop (cdr rest) (cons (car rest) acc))])))

  ;; One declaration's names in one lane, by its row. In §6.4's lane two rows
  ;; give any: a dk_type its `T-type?`, and a dk_constructor its own two and its
  ;; fields'. A dk_field gives none there, its names being its constructor's,
  ;; and the four rows left give none in either lane. In the own lane one row
  ;; gives one: a constructor that has a field (D44).
  (define (declaration-names-in tables decl own?)
    (match (cr:declaration-kind decl)
      [(cr:dk_type) (if own? '() (type-names tables decl))]
      [(cr:dk_constructor)
       (if own? (own-name tables decl) (constructor-names tables decl))]
      [else '()]))

  ;; A type's names: `T-type?` for a type with at least one constructor, and
  ;; nothing for one with none or for a name YCHR would escape.
  (define (type-names tables decl)
    (let ([name (cr:declaration-name decl)]
          [anchor (cr:declaration-anchor decl)])
      (cond
        [(not anchor) '()]
        [(= 0 (counted (file-tables-constructors tables) name)) '()]
        [(not (plain-start-name? name)) '()]
        [else
         (let ([subject (cr:make-gs_type name)])
           (list (cr:make-generated_name (string-append name "-type?")
                                         cr:dk_type anchor subject)))])))

  ;; A constructor's names, in table order: `make-C` and `C?`, or `C` and
  ;; `C?` when it has no field (`ctorNames`: the value is the constructor
  ;; itself when it takes no argument), then its fields'.
  (define (constructor-names tables decl)
    (let ([name (cr:declaration-name decl)]
          [ty (cr:declaration-ty decl)]
          [anchor (cr:declaration-anchor decl)])
      (cond
        [(not anchor) '()]
        [(not (plain-start-name? name)) '()]
        [(not ty) '()]
        [else
         (let ([field-decls (fields-of tables ty name)])
           (append (constructor-value-names name ty anchor field-decls)
                   (field-names name ty field-decls)))])))

  ;; The two names a constructor's row gives. Both carry the constructor's
  ;; name, its type and its fields in order, so a tooltip is a format (G5).
  (define (constructor-value-names name ty anchor field-decls)
    (let* ([subject (constructor-subject name ty field-decls)]
           [value (if (null? field-decls) name (string-append "make-" name))])
      (list (cr:make-generated_name value cr:dk_constructor anchor subject)
            (cr:make-generated_name (string-append name "?")
                                    cr:dk_constructor anchor subject))))

  ;; The payload a constructor's names carry: its own name, its type and its
  ;; fields in order (G5).
  (define (constructor-subject name ty field-decls)
    (cr:make-gs_constructor name ty (field-subjects field-decls)))

  ;; A constructor's own name, for the constructors that spell it apart from
  ;; `C` (D44): `ctorNames` gives a constructor with no field its own name as
  ;; the value, so §6.4's table holds that one already and this lane skips it,
  ;; one entry per spelling. The three guards are `constructor-names`'s, a
  ;; constructor giving this name under the same three facts.
  (define (own-name tables decl)
    (let ([name (cr:declaration-name decl)]
          [ty (cr:declaration-ty decl)]
          [anchor (cr:declaration-anchor decl)])
      (cond
        [(not anchor) '()]
        [(not (plain-start-name? name)) '()]
        [(not ty) '()]
        [else
         (let ([field-decls (fields-of tables ty name)])
           (if (null? field-decls)
               '()
               (list (cr:make-generated_name
                      name cr:dk_constructor anchor
                      (constructor-subject name ty field-decls)))))])))

  ;; A constructor's fields as a tooltip spells them, in field order: a
  ;; labelled field's label, none for a positional one, where the field
  ;; stands, and its type as the source writes it (G5).
  (define (field-subjects field-decls)
    (let loop ([rest field-decls] [index 1])
      (if (null? rest)
          '()
          (cons (cr:make-generated_field
                 (cr:declaration-label (car rest))
                 (field-position (car rest) index)
                 (type-text-of (car rest)))
                (loop (cdr rest) (+ index 1))))))

  ;; A field's type as the source spells it. It is never `none` and never
  ;; empty: `chr-decl` mints a field with the slice of the items its type is
  ;; written with, and those items are at least one token. The `""` is what a
  ;; `none` would have to mean, and it is here only so that the payload's
  ;; field is a string.
  (define (type-text-of decl)
    (let ([text (cr:declaration-type_text decl)])
      (if text text "")))

  ;; A constructor's fields' names, in field order: `C-L` and `C-with-L` for
  ;; a labelled field, `C-i` alone for a positional one, since `ctorNames`
  ;; gives an update for a labelled field only (G14).
  (define (field-names con-name ty field-decls)
    (let loop ([rest field-decls] [index 1])
      (if (null? rest)
          '()
          (append (field-name-list con-name ty (car rest) index)
                  (loop (cdr rest) (+ index 1))))))

  ;; One field's names. A label YCHR would escape takes both of them away and
  ;; leaves every other name of the type alone (§6.4, G15): the table holds
  ;; what the source spells plainly, not what the encoder would make of it.
  (define (field-name-list con-name ty field index)
    (let ([anchor (cr:declaration-anchor field)]
          [label (cr:declaration-label field)]
          [position (field-position field index)])
      (cond
        [(not anchor) '()]
        [(not label)
         ;; A positional field's name is the one `chr-decl` minted, `C-i` with
         ;; the source's own index, and not this file's count of a filtered
         ;; list: a constructor that mixes labels with none numbers its
         ;; positional fields past the labelled ones.
         (let ([subject (cr:make-gs_field ty con-name none position)]
               [name (cr:declaration-name field)])
           (list (cr:make-generated_name name cr:dk_field anchor subject)))]
        [(not (plain-name? label)) '()]
        [else
         (let ([subject (cr:make-gs_field ty con-name (some label) position)]
               [accessor (string-append con-name "-" label)]
               [update (string-append con-name "-with-" label)])
           (list (cr:make-generated_name accessor cr:dk_field anchor subject)
                 (cr:make-generated_name update cr:dk_field anchor subject)))])))

  ;; Where a field stands among its constructor's fields: a labelled field's
  ;; place in the field list, which is its declarations' order, and a
  ;; positional field's index out of the name `chr-decl` wrote for it, `c-2`
  ;; being the second field of `c`.
  (define (field-position field index)
    (if (cr:declaration-label field)
        index
        (let ([minted (minted-position (cr:declaration-name field))])
          (if minted minted index))))

  ;; The number at the end of a positional field's name, none when what
  ;; follows the last `-` is no number.
  (define (minted-position name)
    (let loop ([i (- (string-length name) 1)])
      (cond
        [(< i 0) none]
        [(char=? (string-ref name i) #\-)
         (string->number (substring name (+ i 1) (string-length name)))]
        [else (loop (- i 1))])))

  ;;; What a page shows (G5), and what an import gets

  ;; The sentence a name's tooltip opens with (G5), and the only formatter of
  ;; it: a page appends the library and the guess to this string, and a
  ;; resolver carries it (cx_chr's schema_name).
  (define (title-of entry)
    (match (cr:generated_name-subject entry)
      [(cr:gs_type ty) (string-append "type " ty)]
      [(cr:gs_constructor con ty field-decls)
       (call-with-string-output-port
        (lambda (port)
          (put-string port "constructor ")
          (put-string port con)
          (put-string port "(")
          (put-fields! port field-decls)
          (put-string port ") of type ")
          (put-string port ty)))]
      [(cr:gs_field _ owner label position)
       (string-append "field "
                      (if label label (number->string position))
                      " of constructor "
                      owner)]))

  ;; A constructor's fields as that sentence spells them, in order: a labelled
  ;; field `label :: text`, a positional one its source text alone (G5).
  (define (put-fields! port field-decls)
    (let loop ([rest field-decls] [first? #t])
      (unless (null? rest)
        (unless first? (put-string port ", "))
        (put-string port (field-title (car rest)))
        (loop (cdr rest) #f))))

  ;; One field of that sentence.
  (define (field-title field)
    (let ([label (cr:generated_field-label field)]
          [text (cr:generated_field-text field)])
      (if label (string-append label " :: " text) text)))

  ;; One module's schema library as the run hands it around (§5.5): the
  ;; module, the file the names were made from, the names in file order, each
  ;; with its anchor and its title, and the same names by lookup (cx_chr's
  ;; schema_module, Note [A schema in a Scheme page]). One book per file, since
  ;; two files can spell one module and a name must not leave its own page.
  ;; §6.4's names come first and the constructors' own names after them (D44),
  ;; so that a name a pattern head spells is one an import can bring in.
  (define (build-schema-module module path schema)
    (let ([names (map (lambda (entry)
                        (cr:make-schema_name (cr:generated_name-name entry)
                                             (cr:generated_name-anchor entry)
                                             (title-of entry)))
                      (append (schema-names schema)
                              (schema-ctor-names schema)))])
      (cr:make-schema_module module path names (schema-name-table names))))

  ;; Those names by name: one lookup, and the list next to it keeps the file's
  ;; order (the same two views module-schema has).
  (define (schema-name-table names)
    (let ([table (make-hashtable string-hash string=?)])
      (for-each (lambda (entry)
                  (hashtable-set! table (cr:schema_name-name entry) entry))
                names)
      table))
)
