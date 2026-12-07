;;; Libraries and imports (spec §5.4): the file a library name points at,
;;; nearest first (D17), and the names an `(import ...)` form brings into
;;; the importing file. Nothing here reads a file — the index has every
;;; interface, and an import is a lookup in them — and nothing here
;;; resolves a form, so this library sits under the resolver with no cycle.
;;;
;;; A library's names come from one place (`library-bindings`), and a library
;;; whose names are not a `.sls` export list is a schema module: §6.4 makes
;;; `(ychr ground-types M)`'s names from `M.chr`'s declarations (§5.5), so the
;;; four set operations apply to one as they apply to any other library.
;;;
;;; A form is read once into plain spec data (`form->import-specs`), and the
;;; specs are then applied against an environment (`apply-imports`). That is
;;; what lets the index read a file in one stage and apply its imports in the
;;; next, once every interface exists, with no token kept in between (§13).
(library (code-explorer scheme-import)
  (export
    ;; The one table the resolver is given, which every lookup is made in
    import-env-of
    ;; The same tables before the run's top-level definitions are in them: the
    ;; first stage of the index applies imports and reads no definition (§13)
    import-env-tables
    ;; The names a library brings in (a `.sls` export list, or a schema), the
    ;; file they are in, and the entry one of them goes by
    library-bindings library-source-file entry-named
    ;; Library names
    form->library-name library-name-forms
    ;; What an import form brings in
    form->import-specs apply-imports import-bindings
    import-owner imported-name-of imported-definition builtin-library
    empty-names)

  (import (chezscheme) (vhc std) (vhc match)
          (code-explorer text) (code-explorer note-text)
          (code-explorer note-lookup) (code-explorer chr-index)
          (code-explorer chr-program)
          (prefix (ychr ground-types cx_scheme) cs:)
          (prefix (ychr ground-types cx_chr) cr:))

  ;;; Forms

  ;; The items of a group, or none for a form that isn't one.
  (define (group-items form)
    (match form
      [(cs:group _ items _) items]
      [else '()]))

  ;; The text of a form that is an atom, or none.
  (define (atom-text form)
    (match form
      [(cs:atom tok) (some (cs:token-text tok))]
      [else none]))

  ;; Is form the atom of a name? A number or a string in a library name is
  ;; no part of it.
  (define (identifier-form? form)
    (match form
      [(cs:atom tok)
       (match (cs:token-kind tok)
         [(cs:identifier) #t]
         [else #f])]
      [else #f]))

  ;; The texts of the identifier forms of a list, in order.
  (define (identifier-texts forms)
    (let loop ([rest forms] [texts '()])
      (cond
        [(null? rest) (reverse texts)]
        [else
         (let ([text (atom-text (car rest))])
           (loop (cdr rest) (if text (cons text texts) texts)))])))

  ;; Is form a version list, as `(rnrs base (6))` has at the end (§5.4)? A
  ;; version is a group of numbers.
  (define (version-form? form)
    (let ([items (group-items form)])
      (and (pair? items)
           (for-all (lambda (item)
                      (match item
                        [(cs:atom tok)
                         (match (cs:token-kind tok)
                           [(cs:number_lit) #t]
                           [else #f])]
                        [else #f]))
                    items))))

  ;;; Library names

  ;; The forms a library name is made of (spec §5.4): the spec without a
  ;; `library` wrapper — `(library (rnrs lists))` names `(rnrs lists)` — and
  ;; without the version list `(rnrs base (6))` ends with. A `for` that no
  ;; one dropped has a group among them, so it names nothing.
  (define (library-name-forms form)
    (let ([items (group-items form)])
      (cond
        [(null? items) '()]
        [(atom-named? (car items) "library")
         (if (pair? (cdr items)) (library-name-forms (car (cdr items))) '())]
        [else (without-version items)])))

  ;; A library name's items without the version list it may end with:
  ;; `(rnrs base (6))` names `(rnrs base)`, and a lone group is no version.
  (define (without-version items)
    (let loop ([rest items] [kept '()])
      (cond
        [(null? rest) (reverse kept)]
        [(and (null? (cdr rest)) (pair? kept) (version-form? (car rest)))
         (reverse kept)]
        [else (loop (cdr rest) (cons (car rest) kept))])))

  ;; The library name a form is (spec §5.4), or none when it isn't one:
  ;; every form of it an identifier.
  (define (form->library-name form)
    (let ([forms (library-name-forms form)])
      (cond
        [(null? forms) none]
        [(for-all identifier-form? forms) (some (cs:make-library_name
                                                 (identifier-texts forms)))]
        [else none])))

  ;; Is form the atom str?
  (define (atom-named? form str)
    (let ([text (atom-text form)])
      (if text (string=? text str) #f)))

  ;; The environment of some interfaces, each under the path it is at: the
  ;; table is what a lookup uses, and the list is not kept (§13). The notes
  ;; table is filled from the same walk, under the titles the interfaces'
  ;; Notes define (§7): a title two files hold has two values, since a citation
  ;; of one of them is no link and the guess needs the count (ychr
  ;; ground-types cx_scheme's Note [A citation is a use of a Note]). The
  ;; by-name table is the same walk keyed by each file's own name, which is what
  ;; §6.3's third step asks when a citation's `in name.sls` names no file beside
  ;; the citing one (§7). The schema table is empty here and the run's own pass
  ;; fills it (scheme-index's index-add-schema-modules!): an env built by hand
  ;; has no schema module, and its `(ychr ground-types M)` is the open library
  ;; it was (§4.7). The seventh table is empty here, and import-env-of fills it.
  ;; So is the program table, for the same reason and by the same pass
  ;; (scheme-index's index-add-programs!): a program's names come from the chr
  ;; index, and a hand-made env of interfaces has none (§6.5).
  (define (import-env-tables interfaces)
    (let ([by-path (make-hashtable string-hash string=?)]
          [schemas (make-hashtable string-hash string=?)]
          [notes (make-hashtable string-hash string=?)]
          [by-name (make-hashtable string-hash string=?)]
          [file-notes (make-hashtable string-hash string=?)]
          [programs (make-hashtable string-hash string=?)])
      (for-each (lambda (iface)
                  (hashtable-set! by-path (cs:interface-path iface) iface)
                  (let* ([path (cs:interface-path iface)]
                         [name (base-name path)]
                         [old (hashtable-lookup by-name name)])
                    (hashtable-set! by-name name (cons path (if old old '())))
                    (when (pair? (cs:interface-notes iface))
                      (hashtable-set! file-notes path (cs:interface-notes iface))))
                  (for-each (lambda (note)
                              (let* ([title (cs:note_ref-title note)]
                                     [old (hashtable-lookup notes title)])
                                (hashtable-set! notes title
                                                (cons note (if old old '())))))
                            (cs:interface-notes iface)))
                interfaces)
      (cs:make-import_env by-path (empty-names) (empty-names) schemas notes
                          by-name file-notes (make-hashtable string-hash string=?)
                          programs)))

  ;; The same env with its seventh table filled from the same interfaces: the
  ;; run's top-level definitions, which a `host:` call asks (§6.3).
  (define (import-env-of interfaces)
    (let ([env (import-env-tables interfaces)])
      (for-each (lambda (iface)
                  (add-top-level! (cs:import_env-top_level_definitions env)
                                  (cs:interface-path iface)
                                  (cs:interface-definitions iface)))
                interfaces)
      env))

  ;; One file's top-level definitions added to the table, in file order.
  (define (add-top-level! table path definitions)
    (let ([counts (make-hashtable string-hash string=?)])
      (for-each
       (lambda (name)
         (let* ([n (+ 1 (let ([so-far (hashtable-lookup counts name)])
                          (if so-far so-far 0)))]
                [old (hashtable-lookup table name)])
           (hashtable-set! counts name n)
           (hashtable-set! table name
                           (cons (cs:make-top_level path n)
                                 (if old old '())))))
       definitions)))

  ;;; Reading a form into spec data

  ;; The specs of an `(import spec ...)` form (spec §5.4): the items after
  ;; the head, each as plain data, in the form's order.
  (define (form->import-specs form)
    (let loop ([rest (import-items form)] [specs '()])
      (cond
        [(null? rest) (reverse specs)]
        [else
         (let ([spec (form->import-spec (car rest))])
           (loop (cdr rest) (if spec (cons spec specs) specs)))])))

  ;; The items of an `(import ...)` form after its head.
  (define (import-items form)
    (let ([items (group-items form)])
      (if (pair? items) (cdr items) '())))

  ;; One spec as data:
  ;; `whole`, `only_set`, `except_set`, `prefixed` or `renamed`, with the
  ;; library name at the bottom and a `for` wrapper dropped.
  (define (form->import-spec form)
    (let ([items (group-items form)])
      (cond
        [(null? items) none]
        [else
         (let ([head (atom-text (car items))]
               [inner (if (pair? (cdr items)) (some (car (cdr items))) none)]
               [named (identifier-texts (after-inner items))])
           (cond
             [(and head (string=? head "for")) (if inner (form->import-spec inner) none)]
             [(and head (string=? head "only"))
              (spec-over inner (lambda (inner) (cs:make-only_set inner named)))]
             [(and head (string=? head "except"))
              (spec-over inner (lambda (inner) (cs:make-except_set inner named)))]
             [(and head (string=? head "prefix"))
              (let ([prefix (prefix-text items)])
                (if prefix
                    (spec-over inner (lambda (inner) (cs:make-prefixed inner prefix)))
                    none))]
             [(and head (string=? head "rename"))
              (spec-over inner (lambda (inner)
                                 (cs:make-renamed inner (rename-pairs items))))]
             [else (whole-spec form)]))])))

  ;; The spec a set wraps, as data, or none when there is none to wrap.
  (define (spec-over inner wrap)
    (if inner
        (let ([spec (form->import-spec inner)])
          (if spec (some (wrap spec)) none))
        none))

  ;; The `whole` spec a plain `(lib ...)` form is, or none for a form that
  ;; names no library.
  (define (whole-spec form)
    (let ([library (form->library-name form)])
      (if library (some (cs:make-whole library)) none)))

  ;; The items after a spec's first two.
  (define (after-inner items)
    (cond
      [(null? items) '()]
      [(null? (cdr items)) '()]
      [else (cdr (cdr items))]))

  ;; The name a prefix spec puts in front, or none.
  (define (prefix-text items)
    (let ([after (after-inner items)])
      (if (pair? after) (atom-text (car after)) none)))

  ;; The (from to) names of a rename set, a pair that is no pair of names
  ;; dropped.
  (define (rename-pairs forms)
    (let loop ([rest (after-inner forms)] [pairs '()])
      (cond
        [(null? rest) (reverse pairs)]
        [else
         (let ([pair (form->rename-pair (car rest))])
           (loop (cdr rest) (if pair (cons pair pairs) pairs)))])))

  ;; One `(from to)` of a rename set as data, or none.
  (define (form->rename-pair form)
    (let ([items (group-items form)])
      (if (and (pair? items) (pair? (cdr items)))
          (let ([from (atom-text (car items))])
            (if from
                (let ([to (atom-text (car (cdr items)))])
                  (if to (some (cs:make-rename_pair from to)) none))
                none))
          none)))

  ;;; Applying specs to an environment

  ;; The names an `(import spec ...)` form brings into the file at path
  ;; (spec §5.4), from the interfaces env has.
  (define (import-bindings env path form)
    (apply-imports env path (form->import-specs form)))

  ;; The names some specs bring into the file at path (spec §5.4), from the
  ;; interfaces env has: a `for` already dropped, the four set operations
  ;; applied as R6RS says, and a name a set takes away in `excluded` (§4.7).
  ;; The names are in the form's order, and a name two specs both bring in
  ;; comes from the first of them.
  (define (apply-imports env path specs)
    (let loop ([rest specs] [names '()] [open '()] [excluded '()])
      (cond
        [(null? rest)
         (cs:make-imported_names (reverse names) (reverse open) (reverse excluded))]
        [else
         (let ([more (spec-bindings env path (car rest))])
           (loop (cdr rest)
                 (onto (cs:imported_names-names more) names)
                 (onto (cs:imported_names-open more) open)
                 (onto (cs:imported_names-excluded more) excluded)))])))

  ;; more's elements consed onto acc, which holds a reversed list: one cons
  ;; per element, no append, and the caller reverses once (§13).
  (define (onto more acc)
    (let loop ([rest more] [acc acc])
      (cond
        [(null? rest) acc]
        [else (loop (cdr rest) (cons (car rest) acc))])))

  ;; What one spec brings in: its set operation applied to what it wraps.
  (define (spec-bindings env path spec)
    (match spec
      [(cs:whole library) (whole-bindings env path library)]
      [(cs:only_set inner wanted) (only-bindings env path inner wanted)]
      [(cs:except_set inner gone) (except-bindings env path inner gone)]
      [(cs:prefixed inner prefix) (prefix-bindings env path inner prefix)]
      [(cs:renamed inner pairs) (rename-bindings env path inner pairs)]))

  ;; The import that brings in nothing.
  (define (no-names)
    (cs:make-imported_names '() '() '()))

  ;; A plain `(lib ...)`: every name the library offers, or, for a library
  ;; with no source here, the library itself as an open one — any name may
  ;; come from there (§4.7).
  (define (whole-bindings env path library)
    (let ([names (library-bindings env path library)])
      (if names
          (cs:make-imported_names names '() '())
          (cs:make-imported_names
           '() (list (cs:make-open_library library none)) '()))))

  ;; (only inner n ...): the names of inner the set lists, and the rest of
  ;; inner as excluded (§4.7, D30). A set over a library with no file spells
  ;; every name it brings in: that is all the form says about a library
  ;; nothing can be asked of — unless the library is one of the two the
  ;; explorer has a list of, whose names are then known, and the names the
  ;; set leaves out are excluded like any other library's.
  (define (only-bindings env path inner wanted)
    (let* ([base (spec-bindings env path inner)]
           [offered (cs:imported_names-names base)]
           [known (builtin-offer env base)])
      (cond
        [(pair? known)
         (cs:make-imported_names
          (filter (lambda (entry) (member? wanted (imported-name-of entry))) known)
          '()
          (append (cs:imported_names-excluded base)
                  (filter (lambda (name) (not (member? wanted name)))
                          (offered-names known))))]
        [(null? offered) (outside-only base wanted)]
        [else
         (cs:make-imported_names
          (filter (lambda (entry) (member? wanted (imported-name-of entry))) offered)
          '()
          (append (cs:imported_names-excluded base)
                  (missing-offers wanted offered)))])))

  ;; The names an `only` set is choosing from, when its inner library is one
  ;; the env has a list of: one entry per name that library exports, behind
  ;; the prefix the form put in front of it, if any (§4.7, D30). '() for a
  ;; library whose names nobody has, which is the case the plain `only` path
  ;; handles.
  (define (builtin-offer env base)
    (cond
      [(pair? (cs:imported_names-names base)) '()]
      [(null? (cs:imported_names-open base)) '()]
      [else
       (let* ([open (car (cs:imported_names-open base))]
              [prefix (cs:open_library-prefix open)]
              [library (cs:open_library-library open)])
         (map (lambda (name)
                (cs:make-imported_outside (behind prefix name) library))
              (builtin-library-names env library)))]))

  ;; (except inner n ...): inner without the names the set lists, which no
  ;; import of the file claims from there on (§4.7).
  (define (except-bindings env path inner gone)
    (let ([base (spec-bindings env path inner)])
      (cs:make-imported_names
       (filter (lambda (entry) (not (member? gone (imported-name-of entry))))
               (cs:imported_names-names base))
       (cs:imported_names-open base)
       (append (cs:imported_names-excluded base) gone))))

  ;; (prefix inner p): the names of inner and the libraries it takes whole,
  ;; each behind p. A prefix is the one thing an import can say about the
  ;; names of a library that has no file (D17, §5.4).
  (define (prefix-bindings env path inner prefix)
    (let ([base (spec-bindings env path inner)])
      (cs:make-imported_names
       (map (lambda (entry) (prefixed-name prefix entry))
            (cs:imported_names-names base))
       (map (lambda (open) (prefixed-open prefix open))
            (cs:imported_names-open base))
       (map (lambda (name) (string-append prefix name))
            (cs:imported_names-excluded base)))))

  ;; (rename inner (from to) ...): the names of inner under their new
  ;; names. The old names are excluded, so that no import of the file
  ;; claims them any more (§4.7).
  (define (rename-bindings env path inner pairs)
    (let ([base (spec-bindings env path inner)])
      (cs:make-imported_names
       (map (lambda (entry) (renamed-name pairs entry))
            (cs:imported_names-names base))
       (cs:imported_names-open base)
       (append (cs:imported_names-excluded base)
               (map (lambda (renaming) (cs:rename_pair-from renaming)) pairs)))))

  ;; A set over a library with no file: the names the set spells, and
  ;; nothing else, so no library of the form claims another name. A library
  ;; the index has and that exports nothing makes every spelled name
  ;; excluded instead.
  (define (outside-only base wanted)
    (let ([open (cs:imported_names-open base)])
      (cond
        [(null? open)
         (cs:make-imported_names '() '() (append (cs:imported_names-excluded base)
                                                 wanted))]
        [else
         (let* ([entry (car open)]
                [prefix (cs:open_library-prefix entry)]
                [library (cs:open_library-library entry)])
           (cs:make-imported_names
            (map (lambda (name) (cs:make-imported_outside (behind prefix name) library))
                 wanted)
            '()
            (cs:imported_names-excluded base)))])))

  ;; name behind a prefix, or as it is with no prefix.
  (define (behind prefix name)
    (if prefix (string-append prefix name) name))

  ;; The names of wanted that the offers do not hold, in wanted's order.
  (define (missing-offers wanted offered)
    (filter (lambda (name) (not (member? (offered-names offered) name))) wanted))

  ;; The names a list of imported names goes by.
  (define (offered-names offered)
    (map (lambda (entry) (imported-name-of entry)) offered))

  ;; The name an imported name goes by in the importing file.
  (define (imported-name-of entry)
    (match entry
      [(cs:imported_from name _ _ _) name]
      [(cs:imported_outside name _) name]
      [(cs:imported_generated name _ _ _ _ _) name]))

  ;; The entry under a new name. A schema name keeps its file and its words:
  ;; only what the importing file calls it changes.
  (define (under-name entry name)
    (match entry
      [(cs:imported_from _ library path anchor)
       (cs:make-imported_from name library path anchor)]
      [(cs:imported_outside _ library) (cs:make-imported_outside name library)]
      [(cs:imported_generated _ library path anchor label guess)
       (cs:make-imported_generated name library path anchor label guess)]))

  ;; An entry behind a prefix, which is the same entry under another name.
  (define (prefixed-name prefix entry)
    (under-name entry (string-append prefix (imported-name-of entry))))

  ;; An open library with one more prefix in front of its names.
  (define (prefixed-open prefix entry)
    (let ([inner (cs:open_library-prefix entry)])
      (cs:make-open_library (cs:open_library-library entry)
                            (if inner
                                (some (string-append prefix inner))
                                (some prefix)))))

  ;; An entry with its old name renamed, if a pair renames it.
  (define (renamed-name pairs entry)
    (let ([to (rename-target pairs (imported-name-of entry))])
      (if to (under-name entry to) entry)))

  ;; The new name a rename set gives name, or none.
  (define (rename-target pairs name)
    (let loop ([rest pairs])
      (cond
        [(null? rest) none]
        [(string=? (cs:rename_pair-from (car rest)) name)
         (some (cs:rename_pair-to (car rest)))]
        [else (loop (cdr rest))])))

  ;; Is name one of names?
  (define (member? names name)
    (some? (memp (lambda (n) (string=? n name)) names)))

  ;;; The names a library offers

  ;; The names a library brings in, in its own order, or none for a library
  ;; with no source here: the one place an import asks what a library offers
  ;; (§5.4, §5.5, §6.5). A `.sls` interface answers its export list; a schema
  ;; module answers §6.4's names, each with the file §6.3 picks for this
  ;; importing file and the words its tooltip opens with; a program answers
  ;; §6.5's, each with the file its own declaration is in; anything else answers
  ;; none, and then the form is the open library it always was (§4.7).
  ;; The interface is asked first, and it is safe that it wins: a generated
  ;; library's `.sls` lives under `build/gen`, which no file list of the run
  ;; names, so neither a schema module nor a program has an interface to answer
  ;; with.
  (define (library-bindings env path library)
    (let ([iface (library-interface env path library)])
      (if iface
          (some (map (lambda (e) (cs:make-imported_from (cs:export-name e)
                                                        library
                                                        (cs:export-path e)
                                                        (cs:export-anchor e)))
                     (cs:interface-exports iface)))
          (let ([schema (schema-bindings env path library)])
            (if schema (some schema) (program-bindings env path library))))))

  ;; The file the run has for a library, from the importing file's place, or
  ;; none when it has none: a `.sls` interface's own path, the `.chr` file §6.3
  ;; picks — even a module whose file mints no name, whose page is its page all
  ;; the same (§4.7, §5.5) — or a program's maker file (§6.5).
  (define (library-source-file env path library)
    (let ([iface (library-interface env path library)])
      (if iface
          (some (cs:interface-path iface))
          (let ([file (schema-placed env path library)])
            (if file (some (chr-placed-path file)) (program-maker env path library))))))

  ;; The names a `(ychr ground-types M)` import brings in (§5.5, §6.4), or none
  ;; for a library that is no schema module of the run: the module's library
  ;; for the file §6.3 picks for this importing file, and its names under the
  ;; library as the form spells it. The choice is per importing file, which is
  ;; why it is here and not in the table: a module's two `.chr` files make two
  ;; libraries, and a name must not leave the file it was made from.
  (define (schema-bindings env path library)
    (let ([file (schema-placed env path library)])
      (if file
          (let* ([libraries (schema-libraries env library)]
                 [chosen (chr-placed-path file)]
                 ;; A file here means the table had a library for the module.
                 [module (if libraries
                             (schema-library-at libraries chosen)
                             none)])
            (if module
                (some (map (lambda (name)
                             (cs:make-imported_generated
                              (cr:schema_name-name name) library chosen
                              (some (cr:schema_name-anchor name))
                              (cr:schema_name-title name)
                              (chr-placed-guess file)))
                           (cr:schema_module-names module)))
                none))
          none)))

  ;; The file §6.3 picks for a schema module, as the placed record that carries
  ;; why it is a guess; none for a library that is no schema module of the run
  ;; and for one the run has no `.chr` of (§5.5).
  (define (schema-placed env path library)
    (let ([libraries (schema-libraries env library)])
      (if libraries
          (chr-schema-file path (map cr:schema_module-path libraries))
          none)))

  ;; The schema libraries the env has under a library's module, or none for a
  ;; library that is no schema module: one list per readable `.chr` that
  ;; declares it, in path order.
  (define (schema-libraries env library)
    (let ([module (schema-module-name library)])
      (if module
          (hashtable-lookup (cs:import_env-schemas env) module)
          none)))

  ;; The library of these whose file is at path, or none: `chr-schema-file`
  ;; answers with one of the paths it was given, so this is a check and not a
  ;; choice.
  (define (schema-library-at libraries path)
    (find (lambda (module) (string=? (cr:schema_module-path module) path))
          libraries))

  ;;; A program's names (spec §6.5)

  ;; The names a `(ychr generated P)` import brings in (§6.5), or none for a
  ;; library that is no program of the run: the maker `P`, each exported
  ;; constraint of the program as `MOD:NAME/ARITY`, and the short names, which
  ;; are plain text because the library exports them and no file uses them
  ;; (Note [What a program's library exports] in (code-explorer chr-program)).
  ;; No entry is a guess but the maker's: a constraint's file is the module's
  ;; own, and no lookup chose it.
  (define (program-bindings env path library)
    (let-values ([(program guess) (program-placed env path library)])
      (if program
          (some (append (maker-entry library program guess)
                        (constraint-entries library program)
                        (map (lambda (name) (cs:make-imported_outside name library))
                             (cr:program-short_names program))))
          none)))

  ;; The programs the env has under a library's program name, or none for a
  ;; library that is no program of the run (§6.5).
  (define (program-candidates env library)
    (let ([name (program-name library)])
      (if name (hashtable-lookup (cs:import_env-programs env) name) none)))

  ;; The program a library means for the file at path, and why it is a guess
  ;; (§6.5, §6.3): the directory §6.3's third step picks among the program's,
  ;; and the program in it. Two nones for `(ychr generated h5)`, which is no
  ;; program of the run and stays the open library it was (§4.7).
  (define (program-placed env path library)
    (let ([programs (program-candidates env library)])
      (if programs
          (find-program path programs)
          (values none none))))

  ;; The maker `P` of a program (§6.5): a link to `P.chr`'s page when the
  ;; program has one, and the plain name of a library when it has none. Its
  ;; anchor is none because a maker is no declaration of any file: §6.5 has it
  ;; link to the page, and a whole page names no fragment (§4.4). The guess is
  ;; the directory's, which is why it is the maker's alone.
  (define (maker-entry library program guess)
    (let ([path (cr:program-path program)]
          [name (cr:program-name program)])
      (if path
          (list (cs:make-imported_generated
                 name library path none
                 (string-append "program " name) guess))
          (list (cs:make-imported_outside name library)))))

  ;; Each exported constraint of a program as `MOD:NAME/ARITY` (§6.5): the
  ;; modules in path order, each module's names in its file's order. The file is
  ;; the module's own and the anchor the one its declaration minted, so a name
  ;; never leaves the page that holds it (§4.4) and none is a guess.
  (define (constraint-entries library program)
    (let loop ([rest (cr:program-modules program)] [done '()])
      (cond
        [(null? rest) done]
        [else
         (let* ([module (car rest)]
                [path (cr:schema_module-path module)]
                [entries (map (lambda (name)
                                (cs:make-imported_generated
                                 (cr:schema_name-name name) library path
                                 (some (cr:schema_name-anchor name))
                                 (cr:schema_name-title name) none))
                              (cr:schema_module-names module))])
           (loop (cdr rest) (append done entries)))])))

  ;; The file a program's library name links to, or none: the maker's file
  ;; (§6.5). `(ychr generated h5)` is no program of the run, and its name is
  ;; plain text like any library's with no source here (§4.7).
  (define (program-maker env path library)
    (let-values ([(program guess) (program-placed env path library)])
      (if program (cr:program-path program) none)))

  ;;; What the imports make of one name

  ;; What the imports of one file make of a name (spec §5.4, §5.5): the
  ;; entry a set gives it, or an entry of the name itself for a library the
  ;; form takes whole. A name a set took away is nobody's, and among the
  ;; libraries taken whole the longest matching prefix claims it, and then
  ;; the first of those with none: `cx:pair` from `(prefix (ychr
  ;; ground-types cx_page) cx:)` is no name of `(chezscheme)`.
  (define (import-owner imports name)
    (let ([entry (entry-named (cs:imported_names-names imports) name)])
      (cond
        [entry (some entry)]
        [(member? (cs:imported_names-excluded imports) name) none]
        [else
         (let ([open (claiming (cs:imported_names-open imports) name)])
           (if open
               (some (cs:make-imported_outside name (cs:open_library-library open)))
               none))])))

  ;; An empty table of names: the resolver's builtin list when a caller has
  ;; none, as a test's hand-made env does (spec §4.7). Both of the env's
  ;; builtin tables are name-keyed, so one constructor does for the two.
  (define (empty-names) (make-hashtable string-hash string=?))

  ;; The names a builtin library's committed list holds, sorted, or '() for a
  ;; library no list of the env names (§4.7, D30). The env keeps them under a
  ;; key, so this is one lookup: an `only` set over `(chezscheme)` needs the
  ;; whole of that library to say what it took away.
  (define (builtin-library-names env library)
    (let ([names (hashtable-lookup (cs:import_env-builtin_names env)
                                   (builtin-key library))])
      (if names names '())))

  ;; A library name as the env's builtin tables key it: its parts, joined.
  (define (builtin-key library)
    (let loop ([parts (cs:library_name-parts library)] [key ""])
      (cond
        [(null? parts) key]
        [(= 0 (string-length key)) (loop (cdr parts) (car parts))]
        [else (loop (cdr parts) (string-append key "/" (car parts)))])))

  ;; The library a name is a plain name of, or none: a name `(chezscheme)` or
  ;; `(rnrs)` exports, whose file is no file of the repo, so no import of the
  ;; file could claim it and no page could link it (§4.7, D30). A name an
  ;; `only`, `except` or `rename` set of the file took away is not one of
  ;; them: the file said what it wants, and that name is nobody's (D34).
  (define (builtin-library env imports name)
    (if (member? (cs:imported_names-excluded imports) name)
        none
        (hashtable-lookup (cs:import_env-builtin env) name)))

  ;; The entry a list of imported names holds for name, or none.
  (define (entry-named entries name)
    (let loop ([rest entries])
      (cond
        [(null? rest) none]
        [(string=? (imported-name-of (car rest)) name) (some (car rest))]
        [else (loop (cdr rest))])))

  ;; The library that claims name among the ones taken whole, or none: a
  ;; prefix first, the longest one if two of them fit, and then a library
  ;; with no prefix.
  (define (claiming open name)
    (let ([by-prefix (prefix-claimant open name "")])
      (if (some? by-prefix) by-prefix (plain-claimant open))))

  ;; The open library whose prefix name starts with, the longest such
  ;; prefix, or none. best is the longest prefix found so far.
  (define (prefix-claimant open name best)
    (let loop ([rest open] [best best] [found none])
      (cond
        [(null? rest) found]
        [else
         (let ([prefix (cs:open_library-prefix (car rest))])
           (cond
             [(not prefix) (loop (cdr rest) best found)]
             [(and (starts-with? name prefix)
                   (> (string-length prefix) (string-length best)))
              (loop (cdr rest) prefix (some (car rest)))]
             [else (loop (cdr rest) best found)]))])))

  ;; The first open library with no prefix, or none.
  (define (plain-claimant open)
    (let loop ([rest open])
      (cond
        [(null? rest) none]
        [(cs:open_library-prefix (car rest)) (loop (cdr rest))]
        [else (some (car rest))])))

  ;; The export a name a file imports comes from (§5.4), followed one step:
  ;; the library the form gives the name from, and its export of it. none
  ;; when no such library exports it, and then the name's own file's export
  ;; list holds the anchor. A prefix or a rename in the way stops the step:
  ;; the follow asks the library for the name the file uses. A schema name
  ;; needs no step: its entry is its declaration (§5.5).
  (define (imported-definition env path imports name)
    (let ([owner (import-owner imports name)])
      (if owner
          (match owner
            [(cs:imported_from _ _ path0 anchor)
             (some (cs:make-export name path0 anchor))]
            ;; A name with no anchor declares nothing a re-export can follow: a
            ;; program's maker is a whole page (§6.5).
            [(cs:imported_generated _ _ path0 anchor _ _)
             (if anchor (some (cs:make-export name path0 anchor)) none)]
            [(cs:imported_outside _ library) (export-of env path library name)])
          none)))

  ;; The export of a library by a name, or none.
  (define (export-of env path library name)
    (let ([iface (library-interface env path library)])
      (if iface
          (let loop ([rest (cs:interface-exports iface)])
            (cond
              [(null? rest) none]
              [(string=? (cs:export-name (car rest)) name) (some (car rest))]
              [else (loop (cdr rest))]))
          none)))
)
