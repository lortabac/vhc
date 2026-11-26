;;; The driver's pipeline: from source files to checked libraries and
;;; their diags, then typing (spec §2.3, The driver). No printing here:
;;; main does it.
(library (checker driver)
  (export
    ;; Pipeline
    front-end front-end/stats read-header
    unit-header unit-scope unit-lib unit-given?
    ;; Typing
    type-units type-units/stats default-max-type-diags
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
          (checker stats)
          (only (checker matches) match-diags)
          (only (checker scc) library-groups)
          (only (checker sigs) origin-sigs origin-special? special-fact)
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
    (front-end/stats roots schema-dir paths #f none))

  ;; front-end, and the times of each unit go in st, when it is not
  ;; none (Note [Stats windows] in (checker stats)). untyped? is #t
  ;; with --no-types (Note [Record clauses] in (checker ast)).
  (define (front-end/stats roots schema-dir paths untyped? st)
    (let*-values ([(files) (unique-sorted (map normalize-path paths))]
                  [(given given-diags) (read-given files st)]
                  [(ordered order-diags) (library-order roots given)]
                  [(env) (new-library-env roots schema-dir
                                          (append (non-project given) ordered))]
                  [(units unit-diags)
                   (check-all! env (path-set files) ordered untyped? st)])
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
  (define (read-given files st)
    (let loop ([files files] [headers '()] [diags '()])
      (match files
        [() (values (reverse headers) (reverse diags))]
        [(cons path rest)
         (let*-values ([(m) (stats-mark st)]
                       [(h ds) (read-header path)])
           (stats-front! m path)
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
  ;; given-paths: the set of given paths. untyped?: as front-end/stats.
  ;; Fills the cache of env.
  (define (check-all! env given-paths headers untyped? st)
    (let loop ([headers headers] [units '()] [diags '()])
      (match headers
        [() (values (reverse units) (reverse diags))]
        [(cons h rest)
         (let*-values ([(m) (stats-mark st)]
                       [(sc scope-diags) (library-scope! env h)]
                       [(lib ast-diags) (header->library h sc untyped?)])
           (stats-front! m (scope:header-file h))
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
  - o_schema M: all the facts of schema->sigs of M, kept by the scope
    (scope-schema-facts). Its messages (a type_name field) are scope
    diags, so such a unit is not typed;
  - a project o_library L: L's iface, from the run (L was typed before,
    by the rule above). A name in it gets a sig fact with its schemes,
    the names a record makes included. Else nothing: a record type name
    is not a value, so a use gets "no type for NAME";
  - o_match: nothing, match is a form.

  Two source names for one binding give the same fact twice. Harmless.

  After the session, match-diags adds the diags of the match checks
  (Note [Match checks] in (checker matches)). They count as type diags.

  At most cap diags per unit, the first by position (--max-type-errors,
  0 = no cap). When some are cut, a warning says how many.
  |#

  ;; The most type diags shown for one library, when
  ;; --max-type-errors is not given.
  (define default-max-type-diags 50)

  ;; The type diags of units, in check order, and the iface of each
  ;; typed library, by library name. tables: the signature tables.
  ;; diags: the front end's diags, to skip files with errors. cap: the
  ;; most type diags per unit, 0 = no cap. See Note [Typing].
  (define (type-units tables units diags cap)
    (type-units/stats tables units diags cap none))

  ;; type-units, and the times of each unit go in st, when it is not
  ;; none (Note [Stats windows] in (checker stats)).
  (define (type-units/stats tables units diags cap st)
    (let ([bad-files (error-files diags)]
          [ifaces (make-hashtable equal-hash equal?)])
      (let loop ([units units] [acc '()])
        (match units
          [() (values (append-lists (reverse acc)) ifaces)]
          [(cons u rest)
           (loop rest
                 (cons (type-unit! tables ifaces bad-files cap st u)
                       acc))]))))

  ;; The type diags of u, or '() when it is not typed. Adds its iface
  ;; to ifaces, the ifaces of the typed libraries by library name
  ;; (equal? is fine on a library name: a short list of symbols).
  ;; st: the stats, or none.
  (define (type-unit! tables ifaces bad-files cap st u)
    (let* ([lib (unit-lib u)]
           [h (unit-header u)]
           [path (scope:header-file h)])
      (cond
        [(not lib) '()]
        [(hashtable-contains? bad-files path) '()]
        [(not (imports-typed? h ifaces)) '()]
        [else
         (let* ([m (stats-mark st)]
                [groups (library-groups lib)]
                [facts (scope-facts tables ifaces (unit-scope u))])
           (stats-prep! m path)
           (let*-values ([(m) (stats-mark st)]
                         [(type-diags iface session)
                          (check-library/session lib groups facts)])
             (stats-types! m path)
             ;; Outside the windows: listing the store allocates.
             (when st
               (stats-store! st path (store-size session)))
             (hashtable-set! ifaces (sx:at-node (scope:header-name h)) iface)
             (let* ([m (stats-mark st)]
                    [ds (cap-diags
                         cap
                         (sort-diags
                          (append type-diags
                                  (match-diags (unit-scope u) lib type-diags))))])
               (stats-match! m path)
               ds)))])))

  ;; The files of the error diags, as a set.
  (define (error-files diags)
    (let ([t (make-hashtable string-hash string=?)])
      (for-each (lambda (d)
                  (when (error-diag? d)
                    (hashtable-set! t (diag-file d) #t)))
                diags)
      t))

  ;; Was every project library that h imports typed?
  (define (imports-typed? h ifaces)
    (for-all (lambda (e) (hashtable-contains? ifaces (fst e)))
             (project-imports h)))

  ;; The bindings of the names in sc, in name order.
  (define (scope-bindings sc)
    (map (lambda (name)
           (let ([b (scope-ref sc name)])
             (assert b)
             b))
         (scope-names sc)))

  ;; The sig facts of the names in sc. ifaces: those of the typed
  ;; libraries. See Note [Typing].
  (define (scope-facts tables ifaces sc)
    (let ([mods (make-eq-hashtable)])
      (let loop ([bs (scope-bindings sc)] [facts '()])
        (match bs
          [() (append-lists (reverse facts))]
          [(cons b rest)
           (match (scope:binding-origin b)
             [(sx:o_library lib-name)
              (if (project-name? lib-name)
                  (loop rest (cons (project-facts ifaces lib-name b) facts))
                  (loop rest (cons (table-facts tables b) facts)))]
             [(sx:o_schema m)
              (cond
                [(hashtable-contains? mods m) (loop rest facts)]
                [else
                 (hashtable-set! mods m #t)
                 (loop rest (cons (scope-schema-facts sc m) facts))])]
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
        [(origin-special? tables o name) (list (special-fact o name))]
        [else '()])))

  ;; The facts of b, from the project library lib-name: a sig from its
  ;; iface, or the empty list.
  (define (project-facts ifaces lib-name b)
    (let ([o (scope:binding-origin b)]
          [name (scope:binding-name b)]
          [iface (hashtable-lookup ifaces lib-name)])
      (assert iface)
      (let ([s (iface-sig-ref iface name)])
        (if s
            (list (sg:make-sf_value o name (ty:iface_sig-sigs s)))
            '()))))

  ;; The iface_sig of name in iface, or none.
  (define (iface-sig-ref iface name)
    (find (lambda (s) (eq? (ty:iface_sig-name s) name)) (ty:iface-sigs iface)))

  ;; ds (already sorted), cut after cap diags (0 = no cap). A cut adds
  ;; a warning at the first diag left out.
  (define (cap-diags cap ds)
    (let ([n (length ds)])
      (cond
        [(or (= cap 0) (<= n cap)) ds]
        [else
         (let ([first-out (list-ref ds cap)]
               [left-out (- n cap)])
           (append (list-head ds cap)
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
