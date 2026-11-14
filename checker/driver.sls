;;; The driver's pipeline: from source files to checked libraries and
;;; their diags, then typing (spec §2.3, The driver). No printing here:
;;; main does it.
(library (checker driver)
  (export
    ;; Pipeline
    front-end read-header
    unit-header unit-scope unit-lib unit-given?
    ;; Typing
    type-units
    ;; Diags
    hide-unbound sort-diags diag->lines error-diag?
    ;; Files
    sls-files-under)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (checker read)
          (checker header)
          (checker scope)
          (checker order)
          (checker ast)
          (checker util)
          (checker session)
          (only (checker scc) library-groups)
          (only (checker sigs) origin-sigs origin-special?)
          (only (checker schema) read-schema schema->sigs)
          (prefix (ychr ground-types sx) sx:)
          (prefix (ychr ground-types sigs) sg:)
          (prefix (ychr ground-types ty) ty:)
          (prefix (ychr ground-types scope) scope:)
          (prefix (ychr ground-types check_diag) diag:))

  #| Note [The pipeline]

  front-end runs these steps on the files it is given:

  1. normalize the paths, drop duplicates, sort. Only the spelling is
     normalized: an absolute and a relative path, a/../b or a symlink
     still give two files;
  2. read each file and parse its header;
  3. library-order: the project libraries to check, chased ones too, in
     dependency order;
  4. one env for all, with the same roots as library-order. It gets
     the headers library-order kept. Of two with one name, that is the
     first. It also gets the given non-project headers (std, match), so
     they are not read again. Of two of those with one name, the first
     wins too, with no diag;
  5. for each library, in order: its scope, then its AST. The AST step
     runs even after scope errors, so body errors still show;
  6. hide-unbound, then sort-diags.

  Groups are not computed here: type-units and --dump-groups compute
  them. Typing is a step of its own, see Note [Typing].
  |#

  ;; One library the driver checked. lib is its AST, or none when its
  ;; body has errors. given? is #f for a library found by the chase.
  (define-record-type unit
    (fields header scope lib given?)
    (sealed #t))

  ;;; Pipeline

  ;; The libraries to check, as units in check order, and all the
  ;; diags, sorted. paths: the files to read (no dirs). roots: the dirs
  ;; to find imported libraries in. schema-dir: where the schemas are.
  ;; Raises when a file can't be read (bad UTF-8): the caller catches
  ;; it. See Note [The pipeline].
  (define (front-end roots schema-dir paths)
    (let*-values ([(files) (unique-sorted (map normalize-path paths))]
                  [(given given-diags) (read-given files)]
                  [(ordered order-diags) (library-order roots given)]
                  [(env) (new-library-env roots schema-dir
                                          (append (non-project given) ordered))]
                  [(units unit-diags) (check-all! env (path-set files) ordered)])
      (values units
              (sort-diags (hide-unbound (append given-diags order-diags unit-diags))))))

  ;; The header of the file at path, or none, and the diags of reading
  ;; and parsing it. Raises when the file can't be read.
  ;; read-header! in (checker order) and read-lib! in (checker scope)
  ;; do the same, each with its own diags. They can't import the driver
  ;; (a cycle), so each has its own copy.
  (define (read-header path)
    (let-values ([(s read-diags) (read-library path (read-file->string path))])
      (if s
          (let-values ([(h header-diags) (parse-header path s)])
            (values h (append read-diags header-diags)))
          (values none read-diags))))

  ;; strs sorted, each once.
  (define (unique-sorted strs)
    (let loop ([xs (list-sort string<? strs)] [acc '()])
      (match xs
        [() (reverse acc)]
        [(cons x rest)
         (if (and (pair? acc) (string=? x (car acc)))
             (loop rest acc)
             (loop rest (cons x acc)))])))

  ;; The headers of files that parse, in order, and all the diags.
  (define (read-given files)
    (let loop ([files files] [headers '()] [diags '()])
      (match files
        [() (values (reverse headers) (reverse diags))]
        [(cons path rest)
         (let-values ([(h ds) (read-header path)])
           (loop rest
                 (if h (cons h headers) headers)
                 (append (reverse ds) diags)))])))

  ;; The headers that are not project libraries, for the env. Reversed:
  ;; the env keeps the last header of a name, and we want the first.
  (define (non-project headers)
    (reverse (filter (lambda (h) (not (project-name? (sx:at-node (scope:header-name h)))))
                     headers)))

  ;; The paths as a set.
  (define (path-set paths)
    (let ([t (make-hashtable string-hash string=?)])
      (for-each (lambda (p) (hashtable-set! t p #t)) paths)
      t))

  ;; The units of headers, in order, and their scope and AST diags.
  ;; given-paths: the set of given paths. Fills the cache of env.
  (define (check-all! env given-paths headers)
    (let loop ([headers headers] [units '()] [diags '()])
      (match headers
        [() (values (reverse units) (reverse diags))]
        [(cons h rest)
         (let*-values ([(sc scope-diags) (library-scope! env h)]
                       [(lib ast-diags) (header->library h sc)])
           (loop rest
                 (cons (make-unit h sc lib
                                  (hashtable-contains? given-paths (scope:header-file h)))
                       units)
                 (append (reverse ast-diags) (reverse scope-diags) diags)))])))

  ;;; Typing

  #| Note [Typing]

  type-units types the units in check order, one session each
  (check-library in (checker session)).

  A unit is typed when it has an AST, no error diag of the front end is
  in its file, and every project library its header imports was typed
  before it. So no member of an import cycle is: each one imports
  another member, and that one comes later (no iface yet) or earlier
  (not typed, by the same rule). A unit that is not typed gets no diag
  for it.

  The facts come from the unit's scope, not from its imports (an import
  may have been rejected: then its file has an error anyway). For each
  name in scope, by the origin of its binding:

  - o_primitive, o_std, a trusted o_library: a sig fact from the
    tables, or a special fact. Else nothing, and a use gets "no type
    for NAME";
  - o_schema M: all the facts of schema->sigs of M. Its messages (a
    type_name field) are scope diags, so such a unit is not typed;
  - a project o_library L: L's iface, from the run (L was typed before,
    by the rule above). A name in it gets a sig fact with its schemes.
    A name a record of L makes gets a hole fact: the iface has no type
    for it yet (Note [Holes] in infer.chr). Else nothing: a record type
    name is not a value, so a use gets "no type for NAME";
  - o_match: nothing, match is a form.

  Two source names for one binding give the same fact twice. Harmless.

  At most max-type-diags diags per unit, the first by position. When
  some are cut, a warning says how many.
  |#

  ;; The most type diags shown for one library.
  (define max-type-diags 50)

  ;; What typing keeps of the typed libraries, by library name. equal?
  ;; is fine on a library name: a short list of symbols. ifaces: the
  ;; iface of each. holes: the names its records make.
  (define-record-type typed
    (fields ifaces holes)
    (sealed #t))

  ;; The type diags of units, in check order, and the iface of each
  ;; typed library, by library name. tables: the signature tables.
  ;; schema-dir: where the schemas are. diags: the front end's diags, to
  ;; skip files with errors. See Note [Typing].
  (define (type-units tables schema-dir units diags)
    (let ([bad-files (error-files diags)]
          [typed-libs (make-typed (make-hashtable equal-hash equal?)
                                  (make-hashtable equal-hash equal?))]
          [schemas (make-eq-hashtable)])
      (let loop ([units units] [acc '()])
        (match units
          [() (values (append-lists (reverse acc)) (typed-ifaces typed-libs))]
          [(cons u rest)
           (loop rest
                 (cons (type-unit! tables schema-dir schemas typed-libs bad-files u)
                       acc))]))))

  ;; The type diags of u, or '() when it is not typed. Adds its iface
  ;; and record names to typed-libs. schemas: the cache of schema
  ;; facts, by module.
  (define (type-unit! tables schema-dir schemas typed-libs bad-files u)
    (let ([lib (unit-lib u)]
          [h (unit-header u)])
      (cond
        [(not lib) '()]
        [(hashtable-contains? bad-files (scope:header-file h)) '()]
        [(not (imports-typed? h typed-libs)) '()]
        [else
         (let*-values ([(facts)
                        (scope-facts tables schema-dir schemas typed-libs (unit-scope u))]
                       [(type-diags iface)
                        (check-library lib (library-groups lib) facts)])
           (let ([name (sx:at-node (scope:header-name h))])
             (hashtable-set! (typed-ifaces typed-libs) name iface)
             (hashtable-set! (typed-holes typed-libs) name (library-record-names lib)))
           (cap-diags (sort-diags type-diags)))])))

  ;; The names the records of lib make.
  (define (library-record-names lib)
    (append-lists
     (map (lambda (a)
            (match (sx:at-node a)
              [(sx:top_record r) (record-names r)]
              [(sx:top_define _) '()]
              [(sx:top_expr _) '()]))
          (sx:library-body lib))))

  ;; The files of the error diags, as a set.
  (define (error-files diags)
    (let ([t (make-hashtable string-hash string=?)])
      (for-each (lambda (d)
                  (when (error-diag? d)
                    (hashtable-set! t (diag-file d) #t)))
                diags)
      t))

  ;; Was every project library that h imports typed?
  (define (imports-typed? h typed-libs)
    (for-all (lambda (e) (hashtable-contains? (typed-ifaces typed-libs) (fst e)))
             (project-imports h)))

  ;; The bindings of the names in sc, in name order.
  (define (scope-bindings sc)
    (map (lambda (name)
           (let ([b (scope-ref sc name)])
             (assert b)
             b))
         (scope-names sc)))

  ;; The sig facts of the names in sc. typed-libs: the typed
  ;; libraries. See Note [Typing].
  (define (scope-facts tables schema-dir schemas typed-libs sc)
    (let ([mods (make-eq-hashtable)])
      (let loop ([bs (scope-bindings sc)] [facts '()])
        (match bs
          [() (append-lists (reverse facts))]
          [(cons b rest)
           (match (scope:binding-origin b)
             [(sx:o_library lib-name)
              (if (project-name? lib-name)
                  (loop rest (cons (project-facts typed-libs lib-name b) facts))
                  (loop rest (cons (table-facts tables b) facts)))]
             [(sx:o_schema m)
              (cond
                [(hashtable-contains? mods m) (loop rest facts)]
                [else
                 (hashtable-set! mods m #t)
                 (loop rest (cons (schema-facts! schemas schema-dir m) facts))])]
             [(sx:o_match) (loop rest facts)]
             [(sx:o_primitive) (loop rest (cons (table-facts tables b) facts))]
             [(sx:o_std) (loop rest (cons (table-facts tables b) facts))])]))))

  ;; The fact of b from the tables: a sig, a special, or none.
  (define (table-facts tables b)
    (let* ([o (scope:binding-origin b)]
           [name (scope:binding-name b)]
           [sigs (origin-sigs tables o name)])
      (cond
        [sigs (list (sg:make-sf_value o name sigs))]
        [(origin-special? tables o name) (list (sg:make-sf_special o name))]
        [else '()])))

  ;; The facts of b, from the project library lib-name: a sig from its
  ;; iface, a hole for a record name, or the empty list.
  (define (project-facts typed-libs lib-name b)
    (let ([o (scope:binding-origin b)]
          [name (scope:binding-name b)]
          [iface (hashtable-lookup (typed-ifaces typed-libs) lib-name)]
          [holes (hashtable-lookup (typed-holes typed-libs) lib-name)])
      (assert iface)
      (assert holes)
      (let ([s (iface-sig-ref iface name)])
        (cond
          [s (list (sg:make-sf_value o name (ty:iface_sig-sigs s)))]
          [(memq name holes) (list (sg:make-sf_hole o name))]
          [else '()]))))

  ;; The iface_sig of name in iface, or none.
  (define (iface-sig-ref iface name)
    (find (lambda (s) (eq? (ty:iface_sig-name s) name)) (ty:iface-sigs iface)))

  ;; The sig facts of the schema of module m, read once per run. A
  ;; missing schema gives none: the scope has reported it.
  (define (schema-facts! schemas schema-dir m)
    (or (hashtable-lookup schemas m)
        (let ([facts (let ([schema (read-schema schema-dir m)])
                       (if schema
                           (let-values ([(facts msgs) (schema->sigs schema)])
                             facts)
                           '()))])
          (hashtable-set! schemas m facts)
          facts)))

  ;; ds (already sorted), cut after max-type-diags. A cut adds a
  ;; warning at the first diag left out.
  (define (cap-diags ds)
    (let ([n (length ds)])
      (cond
        [(<= n max-type-diags) ds]
        [else
         (let ([first-out (list-ref ds max-type-diags)]
               [left-out (- n max-type-diags)])
           (append (list-head ds max-type-diags)
                   (list (diag:make-diag diag:warning (diag:diag-loc first-out)
                                         diag:too_many_errors
                                         (format "~a more type error~a not shown"
                                                 left-out (if (= left-out 1) "" "s"))
                                         '()))))])))

  ;;; Diags

  ;; diags without the unbound_name ones in a file that also has a
  ;; missing_library or any bad_import diag. The names may come from a
  ;; library that was dropped. A bad_import that drops nothing (a
  ;; missing name under except) hides them too: one rule is simpler.
  (define (hide-unbound diags)
    (let ([bad (make-hashtable string-hash string=?)])
      (for-each (lambda (d)
                  (let ([c (diag:diag-code d)])
                    (when (or (diag:missing_library? c) (diag:bad_import? c))
                      (hashtable-set! bad (diag-file d) #t))))
                diags)
      (filter (lambda (d)
                (not (and (diag:unbound_name? (diag:diag-code d))
                          (hashtable-contains? bad (diag-file d)))))
              diags)))

  (define (diag-file d)
    (sx:loc-file (diag:diag-loc d)))

  ;; diags sorted by file, then line, then col. Diags at the same place
  ;; keep their order. Notes stay with their diag.
  (define (sort-diags diags)
    (list-sort (lambda (a b) (loc<? (diag:diag-loc a) (diag:diag-loc b))) diags))

  (define (loc<? x y)
    (match x
      [(sx:loc file line col)
       (match y
         [(sx:loc file2 line2 col2)
          (cond
            [(not (string=? file file2)) (string<? file file2)]
            [(not (= line line2)) (< line line2)]
            [else (< col col2)])])]))

  ;; d as text: "path:line:col: error: message" (or warning), then one
  ;; "path:line:col: note: message" line per note.
  (define (diag->lines d)
    (match d
      [(diag:diag severity loc _ message notes)
       (cons (format-line loc (severity->string severity) message)
             (map (lambda (n)
                    (match n
                      [(diag:note note-loc note-message)
                       (format-line note-loc "note" note-message)]))
                  notes))]))

  ;; "path:line:col: kind: message".
  (define (format-line loc kind message)
    (match loc
      [(sx:loc file line col) (format "~a:~a:~a: ~a: ~a" file line col kind message)]))

  (define (severity->string s)
    (match s
      [(diag:error) "error"]
      [(diag:warning) "warning"]))

  ;; Is d an error, not a warning?
  (define (error-diag? d)
    (match (diag:diag-severity d)
      [(diag:error) #t]
      [(diag:warning) #f]))

  ;;; Files

  ;; The *.sls files under dir, at any depth, sorted. Names that start
  ;; with a dot are skipped (.git, .worktrees). A symlink to a file is
  ;; taken, a symlink to a dir is not followed (no loops).
  (define (sls-files-under dir)
    (list-sort string<? (walk-dir dir '())))

  ;; found with the *.sls files under dir in front.
  (define (walk-dir dir found)
    (fold-left (lambda (acc name)
                 (let ([path (string-append dir "/" name)])
                   (cond
                     [(dot-name? name) acc]
                     [(file-directory? path #f) (walk-dir path acc)]
                     [(and (string=? (path-extension name) "sls") (file-regular? path))
                      (cons path acc)]
                     [else acc])))
               found
               (directory-list dir)))

  (define (dot-name? name)
    (and (> (string-length name) 0) (char=? (string-ref name 0) #\.))))
