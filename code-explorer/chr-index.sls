;;; The run's `.chr` files, indexed by path and by declared module name (spec
;;; §6.3): the one lookup that turns a `use_module(M)` into the file `M.chr`
;;; names, and a type name no declaration of its own file settles into a link
;;; to the module that has it. Data of the page pass, holding no page: a
;;; declaration is a thing the language has, whether or not anything draws it
;;; (§10).
;;;
;;; Nothing here looks at the filesystem: every step of §6.3 is a lookup in
;;; the tables the run's file list builds (Note [The index holds the run's
;;; list and nothing else]). One table is keyed by path, which is what a step
;;; looks a candidate up with and what the third step folds over; the other is
;;; keyed by the module name a file declares, which answers one question of
;;; its own and supplies no candidate (Note [A module's file and a module's
;;; name]).
;;;
;;; The same build makes each module's schema library — the names §6.4 gives
;;; it and the constructors' own names after them (D44), with the anchor and
;;; the words a page shows (§5.5, code-explorer chr-schema) — and answers which
;;; of a module's files a Scheme file's import lands on (Note [The three steps
;;; of §6.3]).
(library (code-explorer chr-index)
  (export
    ;; Building it
    build-chr-index
    ;; Asking it
    chr-index-paths chr-index-info chr-index-module chr-index-modules-of
    chr-index-names
    ;; What §6.3 places, what the report gets, and what the references pages get
    chr-place chr-file-gaps chr-file-uses chr-file-entries
    ;; Which rows those entries are: the rule a page asks, so it links a name only
    ;; to a row §8 lists
    entry-kind-of
    ;; What a Scheme file's schema import gets (§5.5)
    chr-schema-modules chr-schema-file chr-placed-path chr-placed-guess)
  (import (chezscheme) (vhc std) (vhc match)
          (code-explorer text) (code-explorer chr-read) (code-explorer chr-decl)
          (code-explorer chr-schema)
          (prefix (ychr ground-types cx_page) cx:)
          (prefix (ychr ground-types cx_chr) cr:))

  #| Note [The index holds the run's list and nothing else]

  §6.3's three steps are a table lookup each: the using file's own directory,
  the repo's `chr/`, then a fold over every other file that declares the
  name. So the index is built from the run's file list and from nothing else
  — no `file-exists?`, no `directory-list`, no candidate path built in order
  to test it — and a `.chr` file on disk that the list does not name is no
  module's file at all.

  `bench/**/*.chr` is the case that makes this a rule and not a taste: those
  files are untracked, in the main checkout and absent in a worktree. A run
  over the list sees the same tracked files either way, which is what the
  smoke test's count and `tests/unit/chr-index.ss`'s second pin say.

  The list is walked once, when the index is built. The text of a `.chr` file
  is read twice — here, and by the page pass that draws its lines, since a
  page is the file's own text. What a lookup needs is not the text but the
  declaration data (code-explorer chr-decl) made from the first read, and
  `chr-page-output` takes that record from the index (`chr-index-info`) rather
  than walking the same text a second time. The names §6.4 generates for a
  file are made in the same step, where its declarations are already in hand,
  and so is the file's library, one per file (Note [A schema in a Scheme page]
  in code-explorer chr's cx_chr). So its text is still read twice and no
  more.
  |#

  #| Note [A module's file and a module's name]

  The file of a module `M` is `M.chr` (§6.3), and the repo breaks that rule
  on purpose twice: `tests/unit/data/chr-name/wrong.chr` declares `right`,
  and `code-explorer/tests/fixtures/tree/nested/broken-string.chr` declares
  `broken`. So a path is not enough to answer "is this `M`'s file": a step
  looks a candidate up by path, and `find-in` then compares the declared name
  of the record it found. A candidate whose declared name is another word is
  no hit, and the module's name stays plain text.

  A file that does not read has no declared name and no evidence against it,
  so a candidate found by path is still a link (§4.7): `use_module(broken)`
  beside a `broken.chr` with an unclosed bracket links, and no guess is
  involved, since the path is what §6.3's first step asked for.

  The second table answers one question of its own, `chr-index-modules-of`:
  which files of the run can be `M`'s file, in path order. A file is in it
  when its name is `M.chr` *and* it declares `M` or nothing — exactly the set
  §6.3's steps can land on — which is why `wrong.chr` answers for no name at
  all, and why `use_module(right)` and this table agree that it is not
  `right`'s. `tests/unit/data/chr-dup/scheme.chr` beside `chr/scheme.chr` is
  the case it exists for, and `chr-schema-file` is what asks (a schema
  import's candidates). A caller that wants a file's declared name, mismatch
  and all, asks `chr-index-module`: that is the path's answer, and not the
  name's.
  |#

  #| Note [The three steps of §6.3]

  For `use_module(M)` from path:

  1. `(dir-of path)/M.chr`;
  2. `chr/M.chr`, the repo root's;
  3. any other `M.chr` of the run: the one whose directory shares the longest
     prefix with `(dir-of path)`, the first in path order when two share as
     much, and always a guess.

  Steps 1 and 2 are the build's own two rules (the `.chr` groups of the root
  `Makefile`: a group sees its own directory and `chr/`), so a hit there is
  the file the build compiles. Step 3 is no such rule — the build never sees
  that directory from here — and the page says so in the link's tooltip
  (§4.4, D22). A tie at step 3 is still a guess: §6.3 says "the one whose
  directory shares the longest prefix", and a tie means the repo has two
  files named `M.chr` that no rule tells apart.

  Steps 1 and 2 build a path and look it up; they never ask the filesystem
  whether it is there (Note [The index holds the run's list and nothing
  else]).
  |#

  ;;; The index

  ;; The run's `.chr` files (Note [A module's file and a module's name]): the
  ;; paths in path order, the record of the file at each path, the module
  ;; names, each with the paths that can be its file, in path order, and one
  ;; schema library per file that is its module's (Note [A schema in a Scheme
  ;; page] in code-explorer chr's cx_chr).
  (define-record-type chr-index
    (fields paths by-path by-module schema-modules)
    (sealed #t))

  ;; The record of the file at path, none when the run has no such file: a
  ;; path no `.chr` of the list names is no module's file.
  (define (chr-index-info index path)
    (hashtable-lookup (chr-index-by-path index) path))

  ;; The module name the file at path declares: none when the run has no such
  ;; file, or the file declares none — one the reader gave up on has nothing
  ;; to say (§6.2, D22).
  (define (chr-index-module index path)
    (let ([info (chr-index-info index path)])
      (if info (cr:chr_info-module info) none)))

  ;; The files of the run that can be module's file, in path order: none, one,
  ;; or the several a repo with two `scheme.chr`s has. A file is here when its
  ;; name is `M.chr` and it declares `M` or nothing, so the answer is the same
  ;; set §6.3's steps can land on (Note [A module's file and a module's name]).
  ;; The table builds a name's list by prepending, as the builder reads the
  ;; paths in order, so reading it out reverses it once.
  (define (chr-index-modules-of index name)
    (let ([paths (hashtable-lookup (chr-index-by-module index) name)])
      (if paths (reverse paths) '())))

  ;; The schema libraries of the run, in path order: one per readable file that
  ;; declares the module its own name spells (Note [A schema in a Scheme page]
  ;; in code-explorer chr's cx_chr). The same list every time, and what the run
  ;; hands the Scheme index next (code-explorer main).
  (define (chr-schema-modules index)
    (chr-index-schema-modules index))

  ;; Every name the run's `.chr` files declare, in path order and then file
  ;; order: a `.chr` declaration is a top-level definition of the repo like a
  ;; Scheme one (§6.2), so D29's rule — does the repo define this name — asks
  ;; about these too. A name two files declare is here twice: this is the
  ;; list of declarations the run has, and whoever wants a set makes one.
  (define (chr-index-names index)
    (reverse
     (fold-left
      (lambda (acc path)
        (fold-left (lambda (acc decl) (cons (cr:declaration-name decl) acc))
                   acc
                   (defined-declarations (chr-index-info index path))))
      '()
      (chr-index-paths index))))

  ;;; Building it

  ;; The `.chr` files among paths, read from root: one read per file, and the
  ;; modules' libraries once every file is read (Note [The index holds the
  ;; run's list and nothing else]).
  (define (build-chr-index root paths)
    (let* ([chr-paths (list-sort string<? (filter chr-path? paths))]
           [by-path (make-hashtable string-hash string=?)]
           [by-module (make-hashtable string-hash string=?)])
      (for-each
       (lambda (path)
         (let ([info (file-info root path)])
           (hashtable-set! by-path path info)
           ;; A file declares its own name: the table holds the files whose
           ;; name and declaration agree, as §6.3's steps require.
           (let ([module (cr:chr_info-module info)])
             (when (and module (string=? (base-name path) (file-name module)))
               (add-module! by-module module path)))))
       chr-paths)
      ;; The libraries, in a second pass: one per file, and a file's module is
      ;; known from its own read.
      (make-chr-index chr-paths by-path by-module
                      (schema-modules-of chr-paths by-path))))

  ;; One schema library per readable `.chr` file of the run, in path order: a
  ;; file's names stay with the file, since two files may spell one module and
  ;; a name must not leave the page that holds its anchor (Note [A schema in a
  ;; Scheme page] in code-explorer chr's cx_chr).
  (define (schema-modules-of chr-paths by-path)
    (let loop ([rest chr-paths] [done '()])
      (cond
        [(null? rest) (reverse done)]
        [else
         (let ([path (car rest)])
           (let ([info (hashtable-lookup by-path path)])
             (if info
                 (loop (cdr rest) (append (new-schema path info) done))
                 (loop (cdr rest) done))))])))

  ;; The library info's file makes, none unless it is `M.chr` and declares `M`:
  ;; the file a module's name names, and not just some file that spells it
  ;; (Note [A module's file and a module's name]). A list, so the caller
  ;; appends it on as it is.
  (define (new-schema path info)
    (let ([module (cr:chr_info-module info)])
      (cond
        [(not module) '()]
        [(not (string=? (base-name path) (file-name module))) '()]
        [else
         (list (build-schema-module module path
                                    (module-schema
                                     (cr:chr_info-declarations info))))])))

  ;; Does path name a YCHR file? The extension decides, as it decides a page's
  ;; kind (§3).
  (define (chr-path? path)
    (ends-with? path ".chr"))

  ;; path added to the files that can be module's: one module name, a list of
  ;; its files (Note [A module's file and a module's name]).
  (define (add-module! table module path)
    (let ([old (hashtable-lookup table module)])
      (hashtable-set! table module (if old (cons path old) (list path)))))

  ;; What one `.chr` file declares: its text read, or nothing at all for a
  ;; file that is no text (§3, D28). A file the reader gave up on is present
  ;; with no module and no declaration (§5.4's rule for the Scheme index): its
  ;; page is a banner (D22), and a path that finds it still links.
  (define (file-info root path)
    (match (file->content (string-append root "/" path))
      [(cx:text_content text) (chr-info text (read-chr text) path)]
      [(cx:stub_content _ _) (cr:make-chr_info none '() '() '() '())]))

  ;; The declarations of a file that define a name: a type, a constructor, a
  ;; constraint or a function. A field's name is the Scheme accessor §6.4
  ;; generates from it and not a name the source writes, a rule is in no
  ;; export list and no Scheme file's reach, and an export-list name is one
  ;; the file does not declare (§4.4, D32; the names §6.4 generates from
  ;; these are `chr-schema`'s).
  (define (defined-declarations info)
    (if info
        (filter (lambda (decl) (defining-kind? (cr:declaration-kind decl)))
                (cr:chr_info-declarations info))
        '()))

  ;; Does a declaration of this row define a name a Scheme file could use?
  (define (defining-kind? kind)
    (match kind
      [(cr:dk_type) #t]
      [(cr:dk_constructor) #t]
      [(cr:dk_constraint) #t]
      [(cr:dk_function) #t]
      [(cr:dk_field) #f]
      [(cr:dk_rule) #f]
      [(cr:dk_export) #f]))

  ;;; §6.3's lookup

  ;; The file a module's name names, and why it is a guess when it is one
  ;; (§6.3, Note [The three steps of §6.3]). A Scheme file's schema import
  ;; gets one too (chr-schema-file), so its two readers are exported and §6.3
  ;; is read by one shape.
  (define-record-type chr-placed
    (fields path guess)
    (sealed #t))

  ;; The file module names from path, none when the run has none.
  (define (find-module path name index)
    (let ([own (find-in (join (dir-of path) (file-name name)) name index)])
      (if own
          (some (make-chr-placed own none))
          (let ([shared (find-in (join "chr" (file-name name)) name index)])
            (if shared
                (some (make-chr-placed shared none))
                (guess-module path index name))))))

  ;; §6.3's first two steps: the candidate path, when the run has it and it
  ;; may be the module's file (Note [A module's file and a module's name]).
  (define (find-in candidate name index)
    (let ([info (chr-index-info index candidate)])
      (if info
          (let ([declared (cr:chr_info-module info)])
            (cond
              [(not declared) (some candidate)]
              [(string=? declared name) (some candidate)]
              [else none]))
          none)))

  ;; §6.3's third step: any other `M.chr` of the run — a fold over the paths
  ;; the index holds, not a walk of the filesystem — the one whose directory
  ;; shares the longest prefix with path's, and the first in path order when
  ;; two share as much. A guess, since the build's groups do not see that file
  ;; from here, and the reason carries how many files of that name the run had
  ;; for the tooltip to say (Note [The three steps of §6.3]).
  (define (guess-module path index name)
    (let ([found (step-three (dir-of path) (third-step-candidates name index))])
      (if found
          (some (make-chr-placed
                 found
                 (some (cr:make-guess_third_step
                        (length (chr-index-modules-of index name))))))
          none)))

  ;; The run's files that §6.3's third step may take, in path order: the paths
  ;; named `M.chr` that may be `M`'s file at all (Note [A module's file and a
  ;; module's name]).
  (define (third-step-candidates name index)
    (filter (lambda (candidate)
              (and (string=? (base-name candidate) (file-name name))
                   (some? (find-in candidate name index))))
            (chr-index-paths index)))

  ;; The third step itself, over the files a caller has already ruled in: the
  ;; one whose directory shares the longest prefix with dir, the first in path
  ;; order when two share as much, and none when there is none. Two callers
  ;; ask — a module's name (above) and a Scheme file's schema import
  ;; (chr-schema-file) — and §6.3's rule is written once here.
  (define (step-three dir candidates)
    (if (null? candidates)
        none
        (some (nearest dir (car candidates) (cdr candidates)))))

  ;; The nearest of rest to dir, best so far being the one to beat (Note [The
  ;; three steps of §6.3], which is where the tie-break is written).
  (define (nearest dir best rest)
    (cond
      [(null? rest) best]
      [else
       (let ([candidate (car rest)])
         (nearest dir (if (closer? dir candidate best) candidate best)
                  (cdr rest)))]))

  ;;; Paths

  ;; The last component of path: its name, which is what §6.3's third step
  ;; looks a module's file up by.
  (define (base-name path)
    (let loop ([i (- (string-length path) 1)])
      (cond
        [(< i 0) (substring path 0 (string-length path))]
        [(char=? (string-ref path i) #\/)
         (substring path (+ i 1) (string-length path))]
        [else (loop (- i 1))])))

  ;; The directory part of path: what stands before its last slash, "" for a
  ;; file at the root.
  (define (dir-of path)
    (let loop ([i (- (string-length path) 1)])
      (cond
        [(< i 0) ""]
        [(char=? (string-ref path i) #\/) (substring path 0 i)]
        [else (loop (- i 1))])))

  ;; The file a module called name has (§6.3): `M.chr`.
  (define (file-name name)
    (string-append name ".chr"))

  ;; dir and name joined by the one slash between them: a file at the root has
  ;; no dir, and no path of the run starts with a slash.
  (define (join dir name)
    (if (string=? dir "") name (string-append dir "/" name)))

  ;; Is candidate's directory nearer to dir than best's is? The caller reads
  ;; the paths in order, which is what decides a tie (Note [The three steps of
  ;; §6.3]).
  (define (closer? dir candidate best)
    (> (shared-prefix dir (dir-of candidate)) (shared-prefix dir (dir-of best))))

  ;; How many leading components two directories share: 2 for `a/b/c` and
  ;; `a/b/d`, 0 for `checker` and `spikes/h5-unify`. It is what §6.3's third
  ;; step compares.
  (define (shared-prefix first second)
    (let loop ([as (components first)] [bs (components second)] [n 0])
      (cond
        [(null? as) n]
        [(null? bs) n]
        [(string=? (car as) (car bs)) (loop (cdr as) (cdr bs) (+ n 1))]
        [else n])))

  ;; The components of a directory path, in order: none for "".
  (define (components path)
    (let loop ([i 0] [start 0] [done '()])
      (cond
        [(= i (string-length path))
         (reverse (if (> i start) (cons (substring path start i) done) done))]
        [(char=? (string-ref path i) #\/)
         (loop (+ i 1) (+ i 1)
               (if (> i start) (cons (substring path start i) done) done))]
        [else (loop (+ i 1) start done)])))

  ;;; The file a Scheme file's schema import lands on

  ;; §6.3's last paragraph, for a Scheme file (§5.5, §6.4): when exactly one of
  ;; the module's candidate files is outside a test data directory, that one
  ;; wins and no guess is attached. Every other case is the third step and a
  ;; guess, with how many candidates the run had for the tooltip to say; none
  ;; when the run has no candidate at all (Note [The three steps of §6.3]).
  ;; A `.chr` group of the build sees its own directory and `chr/`, and a
  ;; Scheme file is in neither, so its own directory is no rule to try first.
  (define (chr-schema-file importer candidates)
    (let ([outside (filter (lambda (path) (not (test-data-path? path)))
                           candidates)])
      (cond
        [(null? candidates) none]
        [(= 1 (length outside))
         (some (make-chr-placed (car outside) none))]
        [else
         (let ([found (step-three (dir-of importer) candidates)])
           (if found
               (some (make-chr-placed
                      found
                      (some (cr:make-guess_third_step (length candidates)))))
               none))])))

  ;; Is path test data (G12)? A path with a component exactly `tests`, so
  ;; `code-explorer/tests/...` is one and `code-explorer/chr/` is not: a
  ;; module's file under a test directory is a guess for every Scheme file
  ;; that imports it, and the explorer's own schemas are none.
  (define (test-data-path? path)
    (some? (memp (lambda (part) (string=? part "tests")) (components path))))

  ;;; What §6.3 places

  ;; info with every name site placed (spec §6.3): a `use_module`'s module
  ;; name to the file it names, and a name its own file's declarations left
  ;; unplaced to a declaration of a module the file uses. The sites are walked
  ;; once, and each import is looked up once for the file (Note [One lookup per
  ;; import]).
  (define (chr-place path info index)
    (let* ([imports (cr:chr_info-imports info)]
           [hits (import-hits path imports index)])
      (cr:chr_info-with-sites
       info
       (map (lambda (site) (place-across-files site hits imports index))
            (cr:chr_info-sites info)))))

  ;; One import of the file, and the file the lookup found for it (§6.3).
  (define-record-type import-hit
    (fields import module)
    (sealed #t))

  #| Note [One lookup per import]

  A file with a hundred type names and ten imports would take a thousand
  lookups if every name asked §6.3 about every import. The imports are looked
  up once, before the sites are walked, so §6.3's steps cost one per import of
  the file and nothing per name; the answer is the import and the file it
  names, none when the run has no such file.
  |#

  ;; Each import of the file with the file it names, in file order.
  (define (import-hits path imports index)
    (map (lambda (import)
           (make-import-hit import
                            (find-module path (cr:chr_import-module import) index)))
         imports))

  ;; One site placed against the rest of the run, by what it is: a module's
  ;; name, a name the file's own declarations left, an import's entry (whose
  ;; own directive says where to look), or a site this file already settled
  ;; (chr-decl's own place-site is the other half: the file's declarations).
  (define (place-across-files site hits imports index)
    (match (cr:site-kind site)
      [(cr:module_site) (place-module site hits)]
      [(cr:unplaced_site)
       (if (import-entry-site? site imports)
           (place-entry site hits index)
           (place-use site hits index))]
      [(cr:def_site) site]
      [(cr:use_site) site]))

  ;; A `use_module`'s module name: the file its own import names, if the run
  ;; has one. A module with no file in the run stays plain text (§4.7).
  (define (place-module site hits)
    (let ([hit (import-named site hits)])
      (if hit
          (let ([module (import-hit-module hit)])
            (if module
                (cr:site-with-guess
                 (cr:site-with-path site (some (chr-placed-path module)))
                 (chr-placed-guess module))
                site))
          site)))

  ;; The import whose module name this site spells.
  (define (import-named site hits)
    (find (lambda (hit) (string=? (cr:chr_import-module (import-hit-import hit))
                                  (cr:site-name site)))
          hits))

  ;; An import's entry: the declaration it names in the module its own
  ;; directive names — one module, so no ambiguity to settle.
  (define (place-entry site hits index)
    (let ([hit (import-of-entry site hits)])
      (if hit
          (let ([module (import-hit-module hit)])
            (if module
                (let ([target (find-target index (import-hit-import hit)
                                           (chr-placed-path module) site)])
                  (if target (linked-site site target module #f) site))
                site))
          site)))

  ;; The import one of whose entries stands at this site's token.
  (define (import-of-entry site hits)
    (find (lambda (hit) (entry-at? site (cr:chr_import-entries
                                         (import-hit-import hit))))
          hits))

  ;; A declaration one of the file's imports provides for a name: the
  ;; declaration, and the file that declares it.
  (define-record-type provided
    (fields decl module)
    (sealed #t))

  ;; A type name its own file's declarations left unplaced: the first import,
  ;; in file order, whose module declares, exports and (if the import carries
  ;; a list) lists it. Two imports of *different* files that both provide the
  ;; name are a guess — YCHR rejects such a file, and the first is kept (§6.3,
  ;; §4.7) — while two imports of one file are one answer written twice, and
  ;; no guess.
  (define (place-use site hits index)
    (let loop ([rest hits] [found none] [several? #f])
      (cond
        [(null? rest)
         (if found
             (linked-site site (provided-decl found) (provided-module found)
                          several?)
             site)]
        [else
         (let ([hit (car rest)] [module (import-hit-module (car rest))])
           (cond
             [(not module) (loop (cdr rest) found several?)]
             [else
              (let ([target (find-target index (import-hit-import hit)
                                         (chr-placed-path module) site)])
                (cond
                  [(not target) (loop (cdr rest) found several?)]
                  [found
                   (loop (cdr rest) (some found)
                         (or several?
                             (not (same-file? module (provided-module found)))))]
                  [else (loop (cdr rest)
                              (some (make-provided target module)) several?)]))]))])))

  ;; Do these two lookups name one file? Two imports of one module — the same
  ;; `use_module` written twice — both find the same file, and a name it
  ;; provides is a name the file has, not a choice between two.
  (define (same-file? one other)
    (string=? (chr-placed-path one) (chr-placed-path other)))

  ;; The declaration the file at path has for this site: the one its row and
  ;; name and arity name, exported, and listed by the import when the import
  ;; carries a list (§6.2: only the listed entries come in).
  (define (find-target index import path site)
    (let ([info (chr-index-info index path)]
          [kind (cr:site-target site)])
      (cond
        [(not info) none]
        [(not kind) none]
        [else
         (let ([decl (find-target-declaration (cr:chr_info-declarations info)
                                              kind (cr:site-name site)
                                              (cr:site-arity site))])
           (cond
             [(not decl) none]
             [(not (cr:declaration-exported decl)) none]
             [(listed-by? import decl) (some decl)]
             [else none]))])))

  ;; The declaration of another module that a name of some row lands on:
  ;; chr-decl's find-declaration, and — since YCHR has one namespace for
  ;; constraints and functions (§6.3) — a function when a constraint's own
  ;; name has none, the one rule chr-decl's own find-entry-target spells.
  (define (find-target-declaration decls kind name arity)
    (let ([decl (find-declaration decls kind name arity)])
      (if decl
          (some decl)
          (if (eq? kind cr:dk_constraint)
              (find-named decls cr:dk_function name none)
              none))))

  ;; Does the import admit this declaration? An import with no list admits
  ;; everything the module exports; a list admits the entries that land on it.
  (define (listed-by? import decl)
    (if (cr:chr_import-list import)
        (some? (memp (lambda (entry) (entry-lands? entry decl))
                     (cr:chr_import-entries import)))
        #t))

  ;; Does entry name decl? A `type(T/N)` entry stands for the type, and one
  ;; namespace holds constraints and functions (§6.2, §6.3).
  (define (entry-lands? entry decl)
    (and (same-namespace? (cr:chr_import_entry-kind entry)
                          (cr:declaration-kind decl))
         (string=? (cr:chr_import_entry-name entry) (cr:declaration-name decl))
         (= (cr:chr_import_entry-arity entry) (cr:declaration-arity decl))))

  ;; Is an entry of the first row a name of the second row's (§6.3)?
  (define (same-namespace? entry-kind decl-kind)
    (or (eq? entry-kind decl-kind)
        (and (eq? entry-kind cr:dk_constraint) (eq? decl-kind cr:dk_function))))

  ;; site, the link to decl, a declaration of the file module names: the
  ;; other file, its anchor, the row it lands on, and why the run guessed
  ;; when it did. A declaration with no anchor is no link: a page has nowhere
  ;; to send it (§4.7).
  (define (linked-site site decl module several?)
    (let ([anchor (cr:declaration-anchor decl)])
      (if anchor
          (let* ([linked (cr:site-with-kind site cr:use_site)]
                 [anchored (cr:site-with-anchor linked (some anchor))]
                 [targeted (cr:site-with-target anchored
                                                (some (cr:declaration-kind decl)))]
                 [pathed (cr:site-with-path targeted (some (chr-placed-path module)))])
            (cr:site-with-guess pathed (guess-of module several?)))
          site)))

  ;; Why a name's link is a guess, none when it is none (§6.3): two imports of
  ;; different files both providing the name is the name's own trouble, and
  ;; the reason says so rather than the file's; otherwise the file's own
  ;; reason, §6.3's third step. Both can hold — a third-step module imported
  ;; twice by name — and then the name's trouble is the one a reader needs.
  (define (guess-of module several?)
    (if several? (some cr:guess_ambiguous) (chr-placed-guess module)))

  ;;; What the report gets

  ;; What this file gives the unresolved report (spec §4.7, G11): its path,
  ;; the names its lookup placed nowhere, in line order, whether it leans on
  ;; something whose names nobody here has (chr-leans?), and no citation — a
  ;; YCHR comment cites no Note until T07 gives its pages the lookup (§7).
  ;; info is the file's record as chr-place left it.
  (define (chr-file-gaps path info index)
    (cx:make-file_gaps path (gap-names info) (chr-leans? path info index) '()))

  ;; The names a `.chr` file leaves unresolved: its unplaced sites, but for
  ;; the entries of its imports. An entry names another module's declaration,
  ;; and one the lookup finds nothing for stays plain text (§4.7); a type name
  ;; nothing places is a gap, like a Scheme file's.
  (define (gap-names info)
    (let loop ([rest (cr:chr_info-sites info)] [done '()])
      (cond
        [(null? rest) (reverse done)]
        [else
         (let ([site (car rest)])
           (if (and (cr:unplaced_site? (cr:site-kind site))
                    (not (import-entry-site? site (cr:chr_info-imports info))))
               (loop (cdr rest)
                     (cons (cx:make-unresolved_name (cr:site-name site)
                                                    (cr:site-line site))
                           done))
               (loop (cdr rest) done)))])))

  ;; Does this file import something whose names nobody here has? `library(L)`
  ;; is external by §6.2, and so is a module whose `M.chr` is not in the run
  ;; (§4.7): either is what puts a file's names in the report's second
  ;; section (D29). This is a rule about *imports*, and the other lean is not:
  ;; `leans-outside?` in unresolved.sls asks it of a Scheme file's resolved
  ;; names, a name whose library has no export list in the run. A file reaches
  ;; the second section by either rule, and the gap it hands over says which.
  (define (chr-leans? path info index)
    (some? (memp (lambda (import) (no-file? path import index))
                 (cr:chr_info-imports info))))

  ;; Is this import one no file of the run answers?
  (define (no-file? path import index)
    (let ([name (cr:chr_import-module import)])
      (if (library-import? name)
          #t
          (not (find-module path name index)))))

  ;; Is this an import of a library rather than of a module of the run? The
  ;; external form is spelled `library(L)` (§6.2), which is the one shape no
  ;; module name can take.
  (define (library-import? name)
    (starts-with? name "library("))

  ;;; What the references pages are built from

  ;; The entries of a `.chr` file's own declarations, as the references pages'
  ;; records (spec §8, §10 step 2): one per declaration that is an entry, in file
  ;; order, with the anchor it minted, its name, the kind it is and its line. A
  ;; rule and an export-list name are no entry (cx_page's Note [The kinds are one
  ;; word each]): a rule's line is no anchor, and an export's name is a declaration
  ;; the file does not have (§4.4, D32). Every other row is anchored, and a field
  ;; the source labels nowhere stands on its constructor's token, its line that
  ;; token's (§6.4, D35). (code-explorer scheme-resolve)'s `file-entries` is this
  ;; record for the other language, and neither can use the other's walk.
  (define (chr-file-entries path info)
    (let loop ([rest (cr:chr_info-declarations info)] [done '()])
      (cond
        [(null? rest) (cx:make-file_entries path (reverse done))]
        [else
         (let ([decl (car rest)])
           (let ([kind (entry-kind-of (cr:declaration-kind decl))])
             (loop (cdr rest)
                   (if kind
                       (let ([anchor (cr:declaration-anchor decl)])
                         (assert anchor)
                         (cons (cx:make-refs_entry anchor
                                                   (cr:declaration-name decl)
                                                   kind
                                                   (cr:declaration-line decl))
                               done))
                       done))))])))

  ;; The kind an entry marks a declaration with, or none for a row that is no entry
  ;; (spec §8), read off the row this walk found: the five kinds a page has, and
  ;; none for a rule or an export-list name (cx_page's Note [The kinds are one word
  ;; each]). Two matches read the same seven rows: `defining-kind?` above asks
  ;; whether the row defines a name a Scheme file could use, which a field's does
  ;; not (§6.4 gives it a name inside its schema and no Scheme name), and
  ;; chr-markup's `def-mark` picks the class a name is drawn in. A field is no
  ;; Scheme name and is an entry all the same: §8 lists fields, and a use of one
  ;; lands on its anchor.
  ;; This is the rule, so a reader asks it rather than reading the rows again:
  ;; chr-markup's `def-piece` calls it to know whether a declaration's name is one
  ;; the references pages list, which is whether the name is a link (§4.4).
  (define (entry-kind-of kind)
    (match kind
      [(cr:dk_type) (some cx:rk_type)]
      [(cr:dk_constructor) (some cx:rk_constructor)]
      [(cr:dk_field) (some cx:rk_field)]
      [(cr:dk_constraint) (some cx:rk_constraint)]
      [(cr:dk_function) (some cx:rk_function)]
      [(cr:dk_rule) none]
      [(cr:dk_export) none]))

  ;; The uses of declarations a `.chr` file's sites hold, as the references
  ;; pages' records (spec §8, §10 step 2): every `use_site` the walk placed, in
  ;; site order, with the file its declaration is in — this file's path when the
  ;; declaration is its own — the anchor that declaration minted, its line and
  ;; the text of that line. A `module_site` names a module and no declaration
  ;; (§6.2); a `def_site` is a declaration's own name; an `unplaced_site` has no
  ;; anchor and links nowhere (§4.7). lines is the file's, and info the record
  ;; chr-place left.
  (define (chr-file-uses path lines info)
    (let loop ([rest (cr:chr_info-sites info)]
               [cursor lines]
               [cursor-line 1]
               [done '()])
      (cond
        [(null? rest) (cx:make-file_uses path (reverse done))]
        [else
         (let ([line (cr:site-line (car rest))])
           (let-values ([(text from-here)
                         (line-and-rest cursor (+ 1 (- line cursor-line)))])
             (let ([use (site->use path (car rest) line text)])
               (loop (cdr rest) from-here line
                     (if use (cons use done) done)))))])))

  ;; The use one site is, or none for a site that is no use (§6.2, §4.7): the
  ;; declaration it names, in another file or this one, and whether the link is
  ;; a guess (§6.3). A use site with no anchor is drawn as plain text, so it is
  ;; no use either (§4.4).
  (define (site->use path site line text)
    (match (cr:site-kind site)
      [(cr:def_site) none]
      [(cr:use_site)
       (let ([anchor (cr:site-anchor site)] [target (cr:site-path site)])
         (if anchor
             (some (cx:make-use (if target target path) anchor line text
                                (some? (cr:site-guess site))))
             none))]
      [(cr:unplaced_site) none]
      [(cr:module_site) none])))
