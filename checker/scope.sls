;;; The names in scope in a checked library: what its imports bring in.
(library (checker scope)
  (export
    ;; Libraries
    library-kind new-library-env library-file name->path normalize-path
    ;; Scopes
    library-scope! scope-ref scope-con scope-schema-facts scope-schema scope-con-arity
    scope-con-head scope-con-make scope-names scope->lines)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (checker read)
          (checker header)
          (checker schema)
          (checker util)
          (prefix (ychr ground-types sx) sx:)
          (prefix (ychr ground-types scope) scope:)
          (prefix (ychr ground-types check_diag) diag:))

  #| Note [Where exports come from]

  By library kind (see lib_kind in scope.chr):

  - (chezscheme) and (rnrs ...): library-exports. Built-ins are always
    loaded, so this never loads code. An (rnrs ...) name must be in
    library-list first: library-exports raises on an unknown one.
  - (ychr ground-types X): the schema, under the schema dir. See Note
    [Generated names] in (checker schema).
  - Anything else: the export list in its source header, found as
    ROOT/a/b/c.sls under the roots. We don't load the library, so the
    build doesn't need to be current.

  (vhc runtime prims) and (vhc runtime exception) are trusted. prims
  uses Chez internals, exception uses define-condition-type (not in
  the subset). They are never checked. Runtime files import them.
  The umbrella (vhc runtime) is trusted too: it only re-exports the
  runtime for generated code. Its signature table has only the few
  names the tools use (vhc-run, D218). Any other name gets "no type
  for NAME" at each use in a checked library: never unchecked code.

  A checked library can't re-export: each of its exports is defined
  there (the AST pass checks it). So all its names have the library
  itself as origin, and a scope never needs another scope. Trusted
  libraries can re-export ((ychr runtime) does), and their names get
  the trusted library as origin too. That is fine as long as checked
  code can't reach the same binding another way.

  The env caches each library by name, and also what was missing, so a
  missing library is looked up once.
  |#

  #| Note [r6rs names]

  Most (rnrs ...) exports are the same bindings as in (chezscheme). But
  57 are not: for those, (chezscheme) has its own X and exports the R6RS
  one as r6rs:X (=, char>=?, case, eval, ...). So an (rnrs ...) name X
  is the primitive r6rs:X when (chezscheme) exports r6rs:X. Then
  (import (chezscheme) (rnrs)) clashes on these names, as in Chez.
  tests/unit/scope.ss checks the mapping against Chez.
  |#

  #| Note [Duplicate imports]

  The same name from two imports is fine when it is the same binding
  (same origin and original name): (chezscheme) and (only (rnrs) car).
  Else it's a duplicate_import at the later one, with a note at the
  first. This also holds inside one import spec:
  (rename (rnrs) (car x) (cdr x)).

  A constructor clash always comes with a clash of the C? values, so
  constructors keep the first one, with no diag of their own.

  A missing library gives one diag at its import, and the import brings
  in nothing. A missing name under only, except or rename gives a diag
  at the name, and the rest of the import still comes in.
  |#

  ;; What library-scope! needs. roots: where to find sources.
  ;; schema-dir: where the schemas are. chez: the names (chezscheme)
  ;; exports. headers: library name to header, given by the caller.
  ;; found and missing: the cache. See Note [Where exports come from].
  (define-record-type env
    (fields roots schema-dir chez headers found missing)
    (sealed #t))

  ;; The exports of a library. schema: the parsed schema, or none.
  ;; ctors: its constructors, as (head . name) (schema-ctor-heads).
  ;; facts and problems: what schema->sigs gives, kept so it runs once
  ;; per schema per env. All four are for a schema only.
  (define-record-type lib
    (fields items schema ctors facts problems)
    (sealed #t))

  ;; A value an import set brings in. name is its name in the set,
  ;; after prefix and rename. original is its name in its library.
  (define-record-type item
    (fields name origin original)
    (sealed #t))

  ;; A scope. vals: source name to binding. ctors: source name to
  ;; constructor. sig-facts: schema module to its sig facts.
  ;; parsed-schemas: schema module to its parsed schema. The last two
  ;; hold each schema the scope imports.
  (define-record-type scope
    (fields vals ctors sig-facts parsed-schemas)
    (sealed #t))

  ;; Where the diags go.
  (define-record-type sink
    (fields (mutable diags))
    (sealed #t))

  ;;; Libraries

  ;; The kind of the library name. Says where its exports come from:
  ;; see Note [Where exports come from]. Every name has a kind. A
  ;; library that checked code can't import gives "not found" later.
  (define (library-kind name)
    (cond
      [(equal? name '(chezscheme)) scope:k_chez]
      [(eq? (car name) 'rnrs) scope:k_rnrs]
      [(equal? name '(vhc std)) scope:k_std]
      [(equal? name '(vhc match)) scope:k_match]
      [(and (= (length name) 3)
            (eq? (car name) 'ychr)
            (eq? (cadr name) 'ground-types))
       (scope:make-k_ground (caddr name))]
      [(eq? (car name) 'ychr) scope:k_trusted]
      [(equal? name '(vhc runtime prims)) scope:k_trusted]
      [(equal? name '(vhc runtime exception)) scope:k_trusted]
      [(equal? name '(vhc runtime)) scope:k_trusted]
      [else scope:k_project]))

  ;; A new env. roots: the dirs to look for library sources in (main
  ;; passes the source dirs of library-directories). schema-dir: where
  ;; the schemas are (build/gen). headers: headers the caller already
  ;; parsed, used instead of reading their files again.
  (define (new-library-env roots schema-dir headers)
    (let ([chez (make-eq-hashtable)]
          [table (make-hashtable equal-hash equal?)])
      (for-each (lambda (x) (hashtable-set! chez x #t))
                (library-exports '(chezscheme)))
      (for-each (lambda (h) (hashtable-set! table (sx:at-node (scope:header-name h)) h))
                headers)
      (make-env roots schema-dir chez table
                (make-hashtable equal-hash equal?)
                (make-hashtable equal-hash equal?))))

  ;; The exports of the library name, or none. Caches: on none, the
  ;; reason is in env-missing.
  (define (lookup-lib! env name)
    (let ([lib (hashtable-lookup (env-found env) name)])
      (cond
        [lib (some lib)]
        [(hashtable-contains? (env-missing env) name) none]
        [else (load-lib! env name)])))

  (define (found! env name lib)
    (hashtable-set! (env-found env) name lib)
    (some lib))

  ;; Records that name is missing, and why. Returns none.
  (define (missing! env name message)
    (hashtable-set! (env-missing env) name message)
    none)

  (define (load-lib! env name)
    (match (library-kind name)
      [(scope:k_chez) (builtin-lib! env name (lambda (x) x))]
      [(scope:k_rnrs) (builtin-lib! env name (lambda (x) (r6rs-name env x)))]
      [(scope:k_std) (source-lib! env name sx:o_std)]
      [(scope:k_match) (source-lib! env name sx:o_match)]
      [(scope:k_ground mod) (schema-lib! env name mod)]
      [(scope:k_trusted) (source-lib! env name (sx:make-o_library name))]
      [(scope:k_project) (source-lib! env name (sx:make-o_library name))]))

  (define (not-found-message name)
    (format "library ~s not found" name))

  ;; A Chez built-in. original gives the name of an export in Chez.
  ;; Sorted, so diags come out in the same order on every run.
  (define (builtin-lib! env name original)
    (cond
      [(not (some? (member name (library-list))))
       (missing! env name (not-found-message name))]
      [else
       (found! env name
               (make-lib (map (lambda (x) (make-item x sx:o_primitive (original x)))
                              (list-sort name<? (library-exports name)))
                         none '() '() '()))]))

  ;; The Chez name of the (rnrs ...) export x. See Note [r6rs names].
  (define (r6rs-name env x)
    (let ([r (symbol-join 'r6rs: (symbol->string x))])
      (if (hashtable-contains? (env-chez env) r) r x)))

  ;; A library read from its source header, with origin.
  (define (source-lib! env name origin)
    (let ([h (hashtable-lookup (env-headers env) name)])
      (cond
        [h (found! env name (header-lib h origin))]
        [else
         (let ([path (library-file (env-roots env) name)])
           (if path
               (read-lib! env name origin path)
               (missing! env name (not-found-message name))))])))

  ;; The first ROOT/a/b/c.sls that exists, for the name (a b c), or
  ;; none. The path is normalized: root "." gives a/b/c.sls.
  (define (library-file roots name)
    (let ([rel (string-append (name->path name) ".sls")])
      (find file-exists?
            (map (lambda (r) (normalize-path (string-append r "/" rel))) roots))))

  ;; path without empty and "." parts: "./a//b/." is "a/b". A leading
  ;; / stays, and nothing left gives ".". ".." stays too: with
  ;; symlinks, a/../b is not always b.
  (define (normalize-path path)
    (let ([parts (filter (lambda (s) (not (or (string=? s "") (string=? s "."))))
                         (split-path path))])
      (cond
        [(and (> (string-length path) 0) (char=? (string-ref path 0) #\/))
         (string-append "/" (join-path parts))]
        [(null? parts) "."]
        [else (join-path parts)])))

  ;; The parts of path between the /s.
  (define (split-path path)
    (let loop ([i (- (string-length path) 1)] [end (string-length path)] [acc '()])
      (cond
        [(< i 0) (cons (substring path 0 end) acc)]
        [(char=? (string-ref path i) #\/)
         (loop (- i 1) i (cons (substring path (+ i 1) end) acc))]
        [else (loop (- i 1) end acc)])))

  ;; The parts joined with /. "" for none. string-append in a loop is
  ;; fine here: paths are short.
  (define (join-path parts)
    (match parts
      [() ""]
      [(cons p rest) (fold-left (lambda (acc x) (string-append acc "/" x)) p rest)]))

  ;; (a b c) as "a/b/c".
  (define (name->path name)
    (fold-left (lambda (acc x) (string-append acc "/" (symbol->string x)))
               (symbol->string (car name))
               (cdr name)))

  ;; Reads the header of name at path. Its diags are not ours: they
  ;; show up when that library is checked. But a trusted library is
  ;; never checked, so if its header drops a bad export, the name is
  ;; just gone. Raises when the file can't be read (bad UTF-8).
  (define (read-lib! env name origin path)
    (let-values ([(s read-diags) (read-library path (read-file->string path))])
      (cond
        [(not s) (missing! env name (has-errors-message name path))]
        [else
         (let-values ([(h diags) (parse-header path s)])
           (cond
             [(not h) (missing! env name (has-errors-message name path))]
             [(not (equal? (sx:at-node (scope:header-name h)) name))
              (missing! env name (format "~a holds library ~s, not ~s" path
                                         (sx:at-node (scope:header-name h)) name))]
             [else (found! env name (header-lib h origin))]))])))

  (define (has-errors-message name path)
    (format "library ~s has errors (~a)" name path))

  ;; The exports of the header h, all with origin.
  (define (header-lib h origin)
    (make-lib (map (lambda (a)
                     (let ([x (sx:at-node a)])
                       (make-item x origin x)))
                   (scope:header-exports h))
              none '() '() '()))

  ;; (ychr ground-types mod), from its schema.
  (define (schema-lib! env name mod)
    (let* ([dir (env-schema-dir env)]
           [sc (read-schema dir mod)])
      (if sc
          (let-values ([(facts problems) (schema->sigs sc)])
            (found! env name
                    (make-lib (map (lambda (x) (make-item x (sx:make-o_schema mod) x))
                                   (schema-value-names sc))
                              (some sc)
                              (schema-ctor-heads sc)
                              facts
                              problems)))
          (missing! env name (format "library ~s not found: no ~a" name
                                     (schema-path dir mod))))))

  ;;; Scopes

  ;; The scope of h, a checked library, and its diags: those of
  ;; checked-imports, then missing libraries and names, duplicates and
  ;; schema problems.
  ;; Imports that checked-imports drops bring in nothing. Fills the
  ;; cache of env.
  (define (library-scope! env h)
    (let-values ([(specs diags) (checked-imports h)])
      (let ([sink (make-sink (reverse diags))]
            [sc (make-scope (make-eq-hashtable) (make-eq-hashtable) (make-eq-hashtable)
                            (make-eq-hashtable))])
        (for-each (lambda (spec) (add-spec! env sink sc spec)) specs)
        (values sc (reverse (sink-diags sink))))))

  ;; The binding of the source name, or none.
  (define (scope-ref sc name)
    (hashtable-lookup (scope-vals sc) name))

  ;; The constructor the source name stands for in match patterns, or
  ;; none.
  (define (scope-con sc name)
    (hashtable-lookup (scope-ctors sc) name))

  ;; The sig facts of the schema module m (schema->sigs in (checker
  ;; schema)). m must be the module of an o_schema binding in sc.
  (define (scope-schema-facts sc m)
    (let ([facts (hashtable-lookup (scope-sig-facts sc) m)])
      (assert facts)
      facts))

  ;; The schema of module m, when sc imports it, or none.
  (define (scope-schema sc m)
    (hashtable-lookup (scope-parsed-schemas sc) m))

  ;; The number of fields of the constructor c (a con of sc).
  (define (scope-con-arity sc c)
    (let ([sch (scope-schema sc (scope:con-module c))])
      (if sch
          (schema-ctor-arity sch (scope:con-name c))
          (error 'scope-con-arity "no schema for a constructor" c))))

  ;; The pattern head of the constructor c (a con of sc).
  (define (scope-con-head sc c)
    (schema-ctor-head (con-schema sc c) (scope:con-name c)))

  ;; make-C of the constructor c (a con of sc), or C when nullary.
  (define (scope-con-make sc c)
    (schema-ctor-make (con-schema sc c) (scope:con-name c)))

  ;; The schema of the constructor c. Raises when sc has none for it.
  (define (con-schema sc c)
    (let ([sch (scope-schema sc (scope:con-module c))])
      (if sch sch (error 'con-schema "no schema for a constructor" c))))

  ;; The value names in scope, sorted.
  (define (scope-names sc)
    (map fst (sorted-entries (scope-vals sc))))

  ;; sc as text, one line per name: values, then constructors, each
  ;; sorted. For --dump-scope and tests.
  ;;   value NAME ORIGIN ORIGINAL
  ;;   con NAME MODULE CONSTRUCTOR
  (define (scope->lines sc)
    (append
     (map (lambda (e)
            (let ([b (snd e)])
              (format "value ~s ~a ~s" (fst e)
                      (origin->string (scope:binding-origin b))
                      (scope:binding-name b))))
          (sorted-entries (scope-vals sc)))
     (map (lambda (e)
            (let ([c (snd e)])
              (format "con ~s ~s ~s" (fst e) (scope:con-module c) (scope:con-name c))))
          (sorted-entries (scope-ctors sc)))))

  (define (origin->string o)
    (match o
      [(sx:o_primitive) "primitive"]
      [(sx:o_std) "std"]
      [(sx:o_match) "match"]
      [(sx:o_library name) (format "library ~s" name)]
      [(sx:o_schema mod) (format "schema ~s" mod)]))

  ;; The entries of t, sorted by key.
  (define (sorted-entries t)
    (let-values ([(keys vals) (hashtable-entries t)])
      (list-sort (lambda (a b) (name<? (fst a) (fst b)))
                 (map pair (vector->list keys) (vector->list vals)))))

  (define (name<? a b)
    (string<? (symbol->string a) (symbol->string b)))

  ;;; Resolution

  (define (report! sink d)
    (sink-diags-set! sink (cons d (sink-diags sink))))

  ;; Reports an error with no notes.
  (define (report-error! sink loc code message)
    (report! sink (diag:make-diag diag:error loc code message '())))

  ;; Adds what the top-level import spec brings in to sc.
  (define (add-spec! env sink sc spec)
    (let ([items (set-items! env sink spec)]
          [loc (sx:at-loc spec)])
      (when items
        (for-each (lambda (i) (add-value! sink sc loc i)) items)
        (add-schema! env sink sc spec))))

  ;; The items of the import set a, in order. none when a library in it
  ;; is missing. Reports problems to sink. See Note [Duplicate imports].
  (define (set-items! env sink a)
    (match (sx:at-node a)
      [(sx:i_library name)
       (let ([lib (lookup-lib! env name)])
         (cond
           [lib (some (lib-items lib))]
           [else
            (report-error! sink (sx:at-loc a) diag:missing_library
                           (or (hashtable-lookup (env-missing env) name)
                               (error 'set-items! "missing, with no reason" name)))
            none]))]
      [(sx:i_only inner names)
       (let ([items (set-items! env sink inner)])
         (cond
           [(not items) none]
           [else
            (let ([syms (map sx:at-node names)])
              (check-names! sink items names)
              (some (filter (lambda (i) (some? (memq (item-name i) syms))) items)))]))]
      [(sx:i_except inner names)
       (let ([items (set-items! env sink inner)])
         (cond
           [(not items) none]
           [else
            (let ([syms (map sx:at-node names)])
              (check-names! sink items names)
              (some (filter (lambda (i) (not (memq (item-name i) syms))) items)))]))]
      [(sx:i_prefix inner p)
       (let ([items (set-items! env sink inner)])
         (if items
             (some (map (lambda (i) (prefix-item p i)) items))
             none))]
      [(sx:i_rename inner renames)
       (let ([items (set-items! env sink inner)])
         (if items
             (some (rename-items! sink items renames))
             none))]))

  ;; Reports each of names (at(symbol)) that is not the name of an item.
  (define (check-names! sink items names)
    (let ([table (name-table items)])
      (for-each (lambda (a)
                  (unless (hashtable-contains? table (sx:at-node a))
                    (report-error! sink (sx:at-loc a) diag:bad_import
                                   (not-in-set-message (sx:at-node a)))))
                names)))

  ;; items with renames applied. Reports each from that is not in
  ;; items.
  (define (rename-items! sink items renames)
    (let ([table (name-table items)]
          [to (make-eq-hashtable)])
      (for-each (lambda (a)
                  (let ([from (sx:renaming-from (sx:at-node a))])
                    (if (hashtable-contains? table from)
                        (hashtable-set! to from (sx:renaming-to (sx:at-node a)))
                        (report-error! sink (sx:at-loc a) diag:bad_import
                                       (not-in-set-message from)))))
                renames)
      (map (lambda (i)
             (let ([new (hashtable-lookup to (item-name i))])
               (if new
                   (make-item new (item-origin i) (item-original i))
                   i)))
           items)))

  ;; i with the prefix p on its name.
  (define (prefix-item p i)
    (make-item (symbol-join p (symbol->string (item-name i)))
               (item-origin i) (item-original i)))

  (define (not-in-set-message name)
    (format "~s is not in this import set" name))

  ;; The names of items, as a set.
  (define (name-table items)
    (let ([table (make-eq-hashtable)])
      (for-each (lambda (i) (hashtable-set! table (item-name i) #t)) items)
      table))

  ;; Adds the item i, brought in by the import at loc. See Note
  ;; [Duplicate imports].
  (define (add-value! sink sc loc i)
    (let* ([name (item-name i)]
           [b (scope:make-binding (item-origin i) (item-original i) loc)]
           [old (scope-ref sc name)])
      (cond
        [(not old) (hashtable-set! (scope-vals sc) name b)]
        [else
         (unless (same-binding? old b)
           (report! sink (diag:make-diag
                          diag:error loc diag:duplicate_import
                          (format "~s is imported twice, as two different things" name)
                          (list (diag:make-note (scope:binding-import old)
                                                "first imported here")))))])))

  ;; Are a and b the same binding, wherever they were imported?
  (define (same-binding? a b)
    (and (origin=? (scope:binding-origin a) (scope:binding-origin b))
         (eq? (scope:binding-name a) (scope:binding-name b))))

  (define (origin=? a b)
    (match a
      [(sx:o_primitive) (sx:o_primitive? b)]
      [(sx:o_std) (sx:o_std? b)]
      [(sx:o_match) (sx:o_match? b)]
      [(sx:o_library name)
       (match b
         [(sx:o_library other) (equal? name other)]
         [else #f])]
      [(sx:o_schema mod)
       (match b
         [(sx:o_schema other) (eq? mod other)]
         [else #f])]))

  ;; The constructors and sig facts of a (prefix (ychr ground-types X)
  ;; p) import, the only form checked-imports leaves for them. Also
  ;; reports the problems of the schema at the import: a type_name
  ;; field (Note [Schema types] in (checker schema)). Called after the
  ;; values came in, so the library is in the cache.
  (define (add-schema! env sink sc spec)
    (match (sx:at-node spec)
      [(sx:i_prefix inner p)
       (match (sx:at-node inner)
         [(sx:i_library name)
          (match (library-kind name)
            [(scope:k_ground mod)
             (let ([lib (hashtable-lookup (env-found env) name)])
               (when lib
                 (hashtable-set! (scope-sig-facts sc) mod (lib-facts lib))
                 (let ([parsed (lib-schema lib)])
                   (when parsed
                     (hashtable-set! (scope-parsed-schemas sc) mod parsed)))
                 (for-each (lambda (msg)
                             (report-error! sink (sx:at-loc spec) diag:bad_field_type
                                            msg))
                           (lib-problems lib))
                 (for-each (lambda (c) (add-con! sc mod p (sx:at-loc spec) c))
                           (lib-ctors lib))))]
            [else (void)])]
         [else (void)])]
      [else (void)]))

  ;; Adds the constructor head-name, a (head . name) of schema module
  ;; mod, imported at loc with prefix p. The first one stays.
  (define (add-con! sc mod p loc head-name)
    (match head-name
      [(pair head name)
       (let ([source (symbol-join p (symbol->string head))])
         (unless (hashtable-contains? (scope-ctors sc) source)
           (hashtable-set! (scope-ctors sc) source (scope:make-con mod name loc))))])))
