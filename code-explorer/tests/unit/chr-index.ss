;;; Tests for (code-explorer chr-index): §6.3's lookup over the run's `.chr`
;;; files — its three steps, the name a hit must declare, what an import's list
;;; admits and leaves out — the two records it hands the page pass and the
;;; report (§4.7, G11), the schema library it makes for each module with the
;;; file a Scheme file's import of one lands in (§5.5), and the uses of
;;; declarations it hands the references pages (§8).
;;;
;;; Every lookup is over a list the test builds, never over the filesystem: a
;;; `.chr` file on disk that the list does not name is no module's file, and
;;; the two pins of §1.5 are what would fail on an implementation that reads
;;; the disk. A section of its own is the corpus pass, the real index over
;;; every tracked `.chr`, with floors and a printed tally.
;;;
;;; Everything is local to the let, and every definition stands above every
;;; check: run.ss loads every test file into one process over one body, so a
;;; top-level define here would shadow another file's, and a `let` body defines
;;; before it checks.
(import (chezscheme) (code-explorer text) (code-explorer chr-read)
        (code-explorer chr-decl) (code-explorer chr-schema)
        (code-explorer chr-index) (code-explorer chr-builtins)
        (code-explorer scheme-import)
        (code-explorer scheme-index) (code-explorer note-lookup)
        (prefix (ychr ground-types cx_scheme) cs:)
        (code-explorer tests harness)
        (vhc std) (vhc match) (prefix (ychr ground-types cx_chr) cr:)
        (prefix (ychr ground-types cx_page) cx:))

(let ()

  ;;; Views and readers

  ;; The info of a text read at a path: a file with no `:- module` takes the
  ;; path's last component (G7), so the path is part of every check below.
  (define (info-at path text) (chr-info text (read-chr text) path))

  ;; The info of a file of the repo, read as it is.
  (define (info-of-file path) (info-at path (read-file->string path)))

  ;; The env those pages resolve their citations against: nothing of the repo
  ;; is in it, so a citation finds only the Note its own file defines (§7).
  (define test-env (import-env-of '()))

  ;; A path's sites, placed against an index.
  (define (placed-file index path)
    (chr-place path (info-of-file path) index test-env))

  ;; A text's sites, placed against an index: a file that stands nowhere, for
  ;; the cases whose file is a probe and not a fixture.
  (define (placed-text index path text)
    (placed-in test-env index path text))

  ;; A text's sites placed against index and looked up in env: the citation
  ;; checks bring a table of their own, since what a citation finds is what an
  ;; env holds (§7).
  (define (placed-in env index path text)
    (chr-place path (info-at path text) index env))

  ;;; What the references pages are built from (spec §8, §10 step 2)

  ;; One use as the checks compare it: the file its declaration is in, the
  ;; anchor that declaration minted, the line the use is on, that line's text
  ;; and whether the link is a guess.
  (define (use-row u)
    (list (cx:use-definition_path u) (cx:use-anchor u) (cx:use-line u)
          (cx:use-text u) (cx:use-guess u)))

  ;; What one file's page pass gives the references pages: its own path, and its
  ;; uses in site order.
  (define (uses-view fu)
    (list (cx:file_uses-path fu) (map use-row (cx:file_uses-uses fu))))

  ;; The record a probe text at path gives, its sites placed against index.
  (define (uses-of-text index path text)
    (uses-view (chr-file-uses path (split-lines text) (placed-text index path text))))

  ;; The record a file of the fixture tree gives, at path relative to the tree's
  ;; root, which is where §6.3's steps start.
  (define (fixture-uses path)
    (uses-of-text fixture-index path
                  (read-file->string
                   (string-append "code-explorer/tests/fixtures/tree/" path))))

  ;; One entry as the checks compare it: the anchor the declaration minted, its
  ;; name, the kind it is and the line it is written on.
  (define (entry-row entry)
    (list (cx:refs_entry-anchor entry) (cx:refs_entry-name entry)
          (cx:refs_entry-kind entry) (cx:refs_entry-line entry)))

  ;; What one file's page pass gives the references pages: its own path, and one
  ;; entry per declaration that has one, in file order.
  (define (entries-view fe)
    (list (cx:file_entries-path fe) (map entry-row (cx:file_entries-entries fe))))

  ;; The entries a file of the fixture tree gives, at path relative to the tree's
  ;; root, which is the path a page records. The walk's declarations are what
  ;; `chr-file-entries` reads, and §6.3's placement leaves them alone, so the file
  ;; is read as it is on disk.
  (define (fixture-entries path)
    (entries-view
     (chr-file-entries path
                       (info-of-file
                        (string-append "code-explorer/tests/fixtures/tree/" path)))))

  ;; Why a link is a guess, as the checks compare it: #f for one the lookup is
  ;; sure of, the third step's own candidate count, or the name two imports
  ;; provide (§6.3).
  (define (guess-view site) (reason-view (cr:site-guess site)))

  ;; The same for a reason of its own, which a placed file carries too.
  (define (reason-view reason)
    (if reason
        (match reason
          [(cr:guess_third_step count) (list 'third-step count)]
          [(cr:guess_ambiguous) 'ambiguous]
          [(cr:guess_note_elsewhere) 'note-elsewhere])
        #f))

  ;; A placed site as the checks compare it: its kind, the name it spells, the
  ;; file it lands in and why that file is a guess. A path is a string or #f,
  ;; so a check reads `"…/base.chr"` or `#f` and never `(some …)`.
  (define (site-view site)
    (list (cr:site-kind site) (cr:site-name site) (cr:site-arity site)
          (cr:site-path site) (guess-view site)))

  ;; The sites of a file that are `use_module`s' module names.
  (define (module-sites info)
    (map site-view
         (filter (lambda (site) (cr:module_site? (cr:site-kind site)))
                 (cr:chr_info-sites info))))

  ;; The first type name a file spells, as its kind, its path, its anchor and
  ;; why that path was a guess: what a link goes to, and what it lands on.
  ;; An import's entry of the same name is skipped: it names the other
  ;; module's declaration and is checked on its own (`entry-target`).
  (define (target-of info name)
    (let ([imports (cr:chr_info-imports info)])
      (let ([found (find (lambda (site)
                           (and (not (cr:module_site? (cr:site-kind site)))
                                (not (cr:def_site? (cr:site-kind site)))
                                (not (import-entry-site? site imports))
                                (string=? (cr:site-name site) name)))
                         (cr:chr_info-sites info))])
        (if found
            (list (cr:site-kind found) (cr:site-name found)
                  (if (cr:site-path found) (cr:site-path found) #f)
                  (if (cr:site-anchor found) (cr:site-anchor found) #f)
                  (guess-view found))
            none))))

  ;; How many sites of a placed file are still unplaced.
  (define (unplaced-count info)
    (length (filter (lambda (site) (cr:unplaced_site? (cr:site-kind site)))
                    (cr:chr_info-sites info))))

  ;; An import as the checks compare it: the module's name, whether it carries
  ;; a list, and its entries as (kind name arity).
  (define (import-view import)
    (list (cr:chr_import-module import) (cr:chr_import-list import)
          (map (lambda (entry)
                 (list (cr:chr_import_entry-kind entry)
                       (cr:chr_import_entry-name entry)
                       (cr:chr_import_entry-arity entry)))
               (cr:chr_import-entries import))))

  ;; The imports of a text, in file order.
  (define (imports-of text)
    (map import-view (cr:chr_info-imports (info-at "x/probe.chr" text))))

  ;; The site of one import's entry after the lookup, as (module path anchor):
  ;; the entry names a declaration of the module its own directive names.
  (define (entry-target index text name)
    (let* ([placed (placed-text index "x/probe.chr" text)]
           [found (find (lambda (site)
                          (and (cr:use_site? (cr:site-kind site))
                               (string=? (cr:site-name site) name)))
                        (cr:chr_info-sites placed))])
      (if found
          (list (cr:chr_import-module (car (cr:chr_info-imports placed)))
                (cr:site-path found) (cr:site-anchor found))
          none)))

  ;;; The Notes and the citations of them (spec §7; the checks that place a
  ;;; title against the fixtures' files stand here, and `fixture-index` below is
  ;;; the one the rest of the file places against)

  ;; An interface a check builds by hand: the file a library name says, its
  ;; parts, no export and the Notes its file defines (§7) — a library's Note is
  ;; the one thing these checks ask an interface for.
  (define (interface-with path parts notes)
    (cs:make-interface path (some (cs:make-library_name parts)) '() '() notes))

  ;; One Note of a Scheme file, as the run's table keeps it: the title it
  ;; defines, the file it is in, the anchor the title is written at, and no
  ;; module — a Scheme file declares a library, and a `.chr` file's module is
  ;; what a tooltip names (§4.6, G5).
  (define (note-at title path)
    (cs:make-note_ref title path (string-append "def:" title) none))

  ;; An index over nothing: a citation's own file and the notes the checks hand
  ;; it are all these checks read, and no import of a probe is looked up.
  (define citation-index (build-chr-index "." '()))

  ;; The env the citation checks look their titles up in (§7): the files here
  ;; and the Notes each holds, added the way (code-explorer main) adds the run's.
  (define (citation-env files)
    (let ([env (import-env-of '())])
      (for-each (lambda (entry) (add-file-notes! env (car entry) (cdr entry)))
                files)
      env))

  ;; The citations of a placed file, in site order, as the checks compare them:
  ;; the title they name, the file they land in, the anchor they open and why
  ;; that file is a guess.
  (define (citation-views info)
    (map (lambda (site)
           (list (cr:site-name site)
                 (if (cr:site-path site) (cr:site-path site) #f)
                 (if (cr:site-anchor site) (cr:site-anchor site) #f)
                 (guess-view site)))
         (filter (lambda (site) (cr:citation_site? (cr:site-kind site)))
                 (cr:chr_info-sites info))))

  ;; The report's record of a text, with the lookup applied first.
  (define (gaps-of index path text)
    (chr-file-gaps path (placed-text index path text) index))

  ;; The names of a gaps record, as (name line).
  (define (gap-names gap)
    (map (lambda (name) (list (cx:unresolved_name-name name)
                              (cx:unresolved_name-line name)))
         (cx:file_gaps-names gap)))

  ;; The schema library of a path of the run, none when the run makes none for
  ;; it: one per readable `.chr` file, in path order (F2: one book per file).
  (define (schema-library-of index path)
    (find (lambda (library) (string=? (cr:schema_module-path library) path))
          (chr-schema-modules index)))

  ;; That library's names, in file order, '() when there is no library.
  (define (schema-names-of-path index path)
    (let ([library (schema-library-of index path)])
      (if library
          (map cr:schema_name-name (cr:schema_module-names library))
          '())))

  ;; A library as the failing checks print it: its module and its file.
  (define (library-view library)
    (list (cr:schema_module-module library) (cr:schema_module-path library)))

  ;; Is this library the one its own file makes? The file is `M.chr` and
  ;; declares `M`, and its names are what module-schema gives its declarations
  ;; — F1's bug, as the check that catches it.
  (define (own-library? library)
    (let* ([path (cr:schema_module-path library)]
           [module (cr:schema_module-module library)])
      (and (string=? (base-name path) (string-append module ".chr"))
           (equal? (map cr:schema_name-name (cr:schema_module-names library))
                   (generated-names-of path)))))

  ;; Every library whose names are not its own file's, and every one whose list
  ;; and table disagree, as (module path): a name paired with a page that does
  ;; not hold its anchor is the first, and a spelling the library holds twice is
  ;; the second.
  (define (foreign-libraries libraries)
    (map library-view
         (filter (lambda (library)
                   (or (not (own-library? library))
                       (not (= (length (cr:schema_module-names library))
                               (hashtable-size (cr:schema_module-by_name library))))))
                 libraries)))

  ;; The names §6.4 generates for a path's declarations, and the constructors'
  ;; own names after them (D44), in file order: what a module's library must be
  ;; made of.
  (define (generated-names-of path)
    (let ([schema (module-schema (cr:chr_info-declarations (info-of-file path)))])
      (append (map cr:generated_name-name (schema-names schema))
              (map cr:generated_name-name (schema-ctor-names schema)))))

  ;; A file the schema lookup placed, as the checks compare it: its path and
  ;; why it is a guess, #f for the none of a run with no candidate.
  (define (placed-view placed)
    (if placed
        (list (chr-placed-path placed) (reason-view (chr-placed-guess placed)))
        #f))

  ;; Is name one of names?
  (define (member? names name)
    (some? (memp (lambda (other) (string=? other name)) names)))

  ;; The tracked paths, git's answer: the corpus pass sees the repo, not a list
  ;; a test kept (spec §12, D41).
  (define (tracked-paths!)
    (let ([status (system (string-append
                           "git -c core.quotePath=false ls-files > "
                           "build/explorer-chr-index-files.txt"))])
      (if (= 0 status)
          (filter (lambda (path) (> (string-length path) 0))
                  (split-lines
                   (read-file->string "build/explorer-chr-index-files.txt")))
          '())))

  ;; Does path name a YCHR file?
  (define (chr-path? path)
    (let ([len (string-length path)])
      (and (>= len 4) (string=? (substring path (- len 4) len) ".chr"))))

  ;;; The indexes the checks ask

  ;; 1. Step 1: the using file's own directory.
  (define chr-use-index
    (build-chr-index "." '("tests/unit/data/chr-use/base.chr"
                           "tests/unit/data/chr-use/useb.chr")))

  ;; 2. Step 2: `chr/` at the root, with a second file of the same module name
  ;; in the index and nowhere near the using file.
  (define scheme-index
    (build-chr-index "." '("chr/scheme.chr" "tests/unit/data/chr-dup/scheme.chr")))

  ;; 3. Step 3, one candidate.
  (define unify-index (build-chr-index "." '("checker/unify.chr")))

  ;; 4. Step 3, several candidates and a tie: fixtures, so the behaviour never
  ;; depends on spikes/h5-unify (T04's Note, risk 8).
  (define guess-index
    (build-chr-index "." '("tests/unit/data/chr-guess/other/hit.chr"
                           "tests/unit/data/chr-guess/sub/deep/hit.chr"
                           "tests/unit/data/chr-guess/tie1/dup.chr"
                           "tests/unit/data/chr-guess/tie2/dup.chr")))

  ;; 5. The name check: a file whose declared name is not its path's.
  (define name-index
    (build-chr-index "." '("tests/unit/data/chr-name/wrong.chr")))

  ;; 6. A `.chr` file that does not read: the fixture tree's two.
  (define fixture-paths
    (filter (lambda (line) (> (string-length line) 0))
            (split-lines (read-file->string "code-explorer/tests/fixtures/files.txt"))))

  (define fixture-index
    (build-chr-index "code-explorer/tests/fixtures/tree" fixture-paths))

  ;; 9-11. An import's list, the own module, and a name two imports provide.
  (define entries-index
    (build-chr-index "." '("tests/unit/data/chr-entries/mod.chr"
                           "tests/unit/data/chr-entries/mod2.chr")))

  ;; 8 and 12: the real index over the run's list.
  (define corpus-paths (filter chr-path? (tracked-paths!)))
  (define corpus-index (build-chr-index "." corpus-paths))

  ;; 13. The name check at its worst: `a/notright.chr` declares `right`, and
  ;; `b/right.chr` is the file `right` actually is. The two live under build/,
  ;; where no page picks them up (a tracked `.chr` file is a page, spec §12).
  (define probe-root "build/explorer-test/chr-name")

  ;; text written to a file of the probe, whose directory is made first.
  (define (spit! dir path text)
    (ensure-directory! (string-append probe-root "/" dir))
    (call-with-output-file (string-append probe-root "/" dir "/" path)
      (lambda (port) (put-string port text))
      'replace))

  (define probe-index
    (begin
      (spit! "a" "notright.chr"
             ":- module(right).\n:- chr_type wrong_t ---> wrong_t.\n")
      (spit! "b" "right.chr"
             ":- module(right).\n:- chr_type right_t ---> right_t.\n")
      (build-chr-index "." (list (string-append probe-root "/a/notright.chr")
                                 (string-append probe-root "/b/right.chr")))))

  ;; 14. A body name's arity, across files: a module that declares and exports
  ;; `c/2`, and a file that calls `c` with one argument and again with two. §6.3
  ;; asks a body name strictly, so only the second call lands; the loose rule an
  ;; entry and a type name get would give both the declaration (§6.3, Note [A
  ;; body's names] in (code-explorer chr-decl)). The two live in one directory,
  ;; so §6.3's first step finds the module and no guess is involved.
  (define arity-index
    (begin
      (spit! "arity" "base.chr"
             (string-append ":- module(base, [c/2]).\n"
                            ":- chr_constraint c(any, any).\n"))
      (spit! "arity" "caller.chr"
             (string-append ":- module(caller).\n"
                            ":- use_module(base).\n"
                            "p(X) <=> c(X), c(X, X).\n"))
      (build-chr-index "." (list (string-append probe-root "/arity/base.chr")
                                 (string-append probe-root "/arity/caller.chr")))))

  ;; A `type(T/N)` entry of an import list admits the type and not its
  ;; constructors (D45): the module exports the type, and through it the
  ;; constructor, but the caller's list names the type alone. So the type's
  ;; name links and a value of the constructor does not — while `use_module(base)`
  ;; with no list would admit both. This is §6.2's rule and no accident of the
  ;; lookup, pinned so that nobody takes the two for one bug. The constructor is
  ;; nullary, of the same name and arity as the entry, so `entry-lands?`'s arity
  ;; comparison cannot exclude it: only the namespace rule keeps it unplaced.
  (define admit-index
    (begin
      (spit! "admit" "base.chr"
             (string-append ":- module(base, [type(t/0)]).\n"
                            ":- chr_type t ---> t.\n"))
      (spit! "admit" "caller.chr"
             (string-append ":- module(caller).\n"
                            ":- use_module(base, [type(t/0)]).\n"
                            ":- chr_type u ---> u(x :: t).\n"
                            "p <=> X = t.\n"))
      (build-chr-index "." (list (string-append probe-root "/admit/base.chr")
                                 (string-append probe-root "/admit/caller.chr")))))

  ;; The rows are asked in turn and the import's question decides each: base
  ;; carries `t/1` as a function its export list does not name and as the
  ;; constructor of the type it does, so a value `t(1)` in the caller lands on
  ;; the constructor. Were the pair asked and the answer questioned once, the
  ;; unexported function would swallow the constructor the import does carry.
  (define shadow-index
    (begin
      (spit! "shadow" "base.chr"
             (string-append ":- module(base, [type(t/0)]).\n"
                            ":- chr_type t ---> t(x :: int).\n"
                            ":- function (t(int) -> int).\n"))
      (spit! "shadow" "caller.chr"
             (string-append ":- module(caller).\n"
                            ":- use_module(base).\n"
                            "p(X) <=> X = t(1).\n"))
      (build-chr-index "." (list (string-append probe-root "/shadow/base.chr")
                                 (string-append probe-root "/shadow/caller.chr")))))

  ;; 15. §6.3's first step, for a body name: a caller's goal `note(X, t(1))`
  ;; names a constraint and a constructor of a module beside it, so both links
  ;; are no guess — the constraint from the goal, the constructor from the
  ;; argument (Note [A body's names] in (code-explorer chr-decl)).
  (define beside-index
    (begin
      (spit! "beside" "base.chr"
             (string-append ":- module(base, [note/2, type(t/0)]).\n"
                            ":- chr_constraint note(any, any).\n"
                            ":- chr_type t ---> t(int).\n"))
      (spit! "beside" "caller.chr"
             (string-append ":- module(caller).\n"
                            ":- use_module(base).\n"
                            "p(X) <=> note(X, t(1)).\n"))
      (build-chr-index "." (list (string-append probe-root "/beside/base.chr")
                                 (string-append probe-root "/beside/caller.chr")))))

  ;; 16. Two files of one directory that both declare and export `c/1`, and a
  ;; caller whose goal says `c`: YCHR rejects such a file, so the first import in
  ;; file order is kept and the link says why it is a guess (§6.3, §4.7). Two
  ;; imports of *one* file are no guess; these are two.
  (define providers-index
    (begin
      (spit! "providers" "one.chr"
             (string-append ":- module(one, [c/1]).\n"
                            ":- chr_constraint c(any).\n"))
      (spit! "providers" "two.chr"
             (string-append ":- module(two, [c/1]).\n"
                            ":- chr_constraint c(any).\n"))
      (spit! "providers" "caller.chr"
             (string-append ":- module(caller).\n"
                            ":- use_module(one).\n"
                            ":- use_module(two).\n"
                            "p(X) <=> c(X).\n"))
      (build-chr-index "." (list (string-append probe-root "/providers/one.chr")
                                 (string-append probe-root "/providers/two.chr")
                                 (string-append probe-root
                                                "/providers/caller.chr")))))

  ;;; The corpus pass (spec §12, D41): §6.3 over every tracked .chr file

  ;; The step that found a file, by §6.3's own rule: the using file's own
  ;; directory, `chr/` at the root, or anywhere else.
  (define (step-of using path)
    (let* ([dir (dir-of using)]
           [own (if (string=? dir "") path (string-append dir "/"))]
           [own? (and (<= (string-length own) (string-length path))
                      (string=? (substring path 0 (string-length own)) own))]
           [root? (and (>= (string-length path) 4)
                       (string=? (substring path 0 4) "chr/"))])
      (cond
        [own? 1]
        [root? 2]
        [else 3])))

  ;; The directory part of a path, "" for a file at the root.
  (define (dir-of path)
    (let loop ([i (- (string-length path) 1)])
      (cond
        [(< i 0) ""]
        [(char=? (string-ref path i) #\/) (substring path 0 i)]
        [else (loop (- i 1))])))

  ;; The last component of path: its name, which is what the name check below
  ;; compares with the module.
  (define (base-name path)
    (let loop ([i (- (string-length path) 1)])
      (cond
        [(< i 0) path]
        [(char=? (string-ref path i) #\/) (substring path (+ i 1) (string-length path))]
        [else (loop (- i 1))])))

  ;; What the pass counts, one vector of four slots per row of `tally`, slot 0
  ;; never used since the steps are 1 to 3: a placed site, keyed by its kind and
  ;; counted in the slot of the step that placed it, and `builtin` for a body name
  ;; the language has, which no step places, so every count of one stands in slot
  ;; 1. And the guesses; and what the lookup left over.
  (define tally
    (list (cons 'type (make-vector 4 0))
          (cons 'body (make-vector 4 0))
          (cons 'builtin (make-vector 4 0))
          (cons 'entry (make-vector 4 0))
          (cons 'module (make-vector 4 0))))
  ;; One guess the pass found: the page it is on, the kind of site it was — a
  ;; module's name, a type's, a body's or an entry's — the name, and the file it
  ;; links to.
  (define-record-type guess
    (fields page kind name target)
    (sealed #t))

  (define corpus-guesses '())
  (define corpus-leftovers '())
  (define corpus-raises '())

  ;; The slots one kind of site counts in.
  (define (steps-of kind) (cdr (assq kind tally)))

  ;; One more site of kind placed at step, or one more builtin.
  (define (count! kind step)
    (let ([steps (steps-of kind)])
      (vector-set! steps step (+ 1 (vector-ref steps step)))))

  ;; How many sites of kind were placed at step.
  (define (counted kind step) (vector-ref (steps-of kind) step))

  ;; One file's contribution: every site classified, a raise kept as a value
  ;; with its path in it (D41).
  (define (tally-file! path)
    (guard (c [else (set! corpus-raises (cons path corpus-raises))])
      (let* ([text (read-file->string path)]
             [result (read-chr text)]
             [raw (chr-info text result path)]
             [placed (chr-place path raw corpus-index test-env)]
             [imports (cr:chr_info-imports raw)])
        (let loop ([before (cr:chr_info-sites raw)] [after (cr:chr_info-sites placed)])
          (unless (null? after)
            (let* ([b (car before)]
                   [a (car after)]
                   [was (cr:site-kind b)]
                   [entry? (import-entry-site? b imports)]
                   [body? (body-site? b)]
                   [kind (cond [entry? 'entry] [body? 'body] [else 'type])])
              (cond
                [(cr:module_site? was)
                 (when (cr:site-path a)
                   (count! 'module (step-of path (cr:site-path a))))
                 (when (cr:site-guess a)
                   (set! corpus-guesses
                         (cons (make-guess path 'module (cr:site-name a)
                                           (cr:site-path a))
                               corpus-guesses)))]
                [(and (cr:unplaced_site? was) (cr:use_site? (cr:site-kind a)))
                 (count! kind (step-of path (cr:site-path a)))
                 (when (cr:site-guess a)
                   (set! corpus-guesses
                         (cons (make-guess path kind (cr:site-name a)
                                           (cr:site-path a))
                               corpus-guesses)))]
                ;; A body name the language has is no gap: §6.3's miss rule
                ;; leaves it plain text, and the report's own list of gaps
                ;; counts it nowhere. This vector counts the page's plainness,
                ;; and a built-in is no step's answer (§4.7).
                [(and (cr:unplaced_site? was) body?
                      (builtin? (chr-index-builtins corpus-index) imports
                                (cr:site-name a) (cr:site-arity a)))
                 (count! 'builtin 1)]
                [(and (cr:unplaced_site? was) (not entry?))
                 (set! corpus-leftovers
                       (cons (list path (cr:site-name a) (cr:site-line a))
                             corpus-leftovers))]
                [else (void)])
              (loop (cdr before) (cdr after))))))))

  ;; The pass itself: the walk of the pass is an effect, so this define is
  ;; where the numbers above are filled in, and the checks below only read
  ;; them.
  (define corpus-count
    (begin
      (for-each (lambda (path) (tally-file! path)) corpus-paths)
      (length corpus-paths)))

  ;; The guesses of one page, as (module type).
  (define (guesses-of page)
    (let loop ([rest corpus-guesses] [module 0] [type 0])
      (cond
        [(null? rest) (list module type)]
        [(string=? (guess-page (car rest)) page)
         (if (eq? (guess-kind (car rest)) 'module)
             (loop (cdr rest) (+ module 1) type)
             (loop (cdr rest) module (+ type 1)))]
        [else (loop (cdr rest) module type)])))

  ;; The pages that hold a guess, in path order.
  (define guess-pages
    (list-sort string<?
               (let loop ([rest corpus-guesses] [done '()])
                 (cond
                   [(null? rest) done]
                   [(member? done (guess-page (car rest))) (loop (cdr rest) done)]
                   [else (loop (cdr rest) (cons (guess-page (car rest)) done))]))))

  ;;; The three leftovers the corpus must have (spec §4.7, G11)

  ;; The three names the lookup leaves unplaced, and the files they are in.
  ;;
  ;; The fixture tree's `nested/undeclared.chr` declares a field whose type
  ;; nothing declares and imports nothing, so `nowhere` is a gap by design: the
  ;; report's counted path for a `.chr` file, end to end.
  ;;
  ;; `deep.chr` declares no `size` and imports `scheme` only, so its equation's
  ;; head is a gap, and a page says so.
  ;;
  ;; `tests/unit/data/chr-warn/warn.chr`'s `foo` is a bare atom in an argument:
  ;; a value asks a function and then a constructor, no row answers either, and
  ;; the language has no `foo/0` — the one gap the first stage's second pair
  ;; adds (§6.3, and the file's own comment says YCHR warns about it).
  ;;
  ;; The line is no part of any of them: a fixture that gains a comment moves it,
  ;; as chr-read.ss says of its two broken files.
  (define expected-leftovers
    (list (list "code-explorer/tests/fixtures/tree/nested/undeclared.chr"
                "nowhere")
          (list "code-explorer/tests/fixtures/tree/nested/deep/deep.chr"
                "size")
          (list "tests/unit/data/chr-warn/warn.chr" "foo")))

  ;; A leftover as the list above holds it: the path and the name.
  (define (leftover-view leftover)
    (list (car leftover) (car (cdr leftover))))

  ;; The leftovers nothing expects: what the check at the end of the corpus
  ;; pass is about. The pass conses its leftovers as it walks, in reverse
  ;; `git ls-files` order.
  (define (unexpected-leftovers)
    (filter (lambda (leftover)
              (not (some? (memp (lambda (expected)
                                  (equal? expected (leftover-view leftover)))
                                expected-leftovers))))
            corpus-leftovers))

  ;;; §6.3, one rule at a time

  ;; The two filesystem pins first (§1.5), since an implementation that reads
  ;; the disk passes every other check below and fails only these.

  ;; The first pin: a `.chr` file on disk that the list does not name is no
  ;; module's file — base.chr is one directory from useb.chr in both indexes
  ;; below, which differ only in whether the list has it.
  ;; A citation of this file's own Note links to the anchor the Note minted, in
  ;; the citing file: the Note is this page's own, and the page draws a link to
  ;; its own anchor (§7), as a Scheme citation of the file's own Note does.
  (check-equal!
   "chr-index: a citation of this file's own Note is a link"
   (list (list "Here" "x/probe.chr" "def:Here" #f))
   (let ([env (citation-env
               (list (cons "x/probe.chr"
                           (list (note-at "Here" "x/probe.chr")))))])
     (citation-views
      (placed-in env citation-index "x/probe.chr"
                 ":- module(probe, []).\n\n% Note [Here]\n\n% See Note [Here].\n"))))

  ;; An `in name.chr` is that file's and no other's: a `.chr` file beside the
  ;; citing one is §6.3's first step, so the link is no guess (§6.3, §7).
  (check-equal!
   "chr-index: a citation of another .chr file's Note links to its page"
   (list (list "Far" "x/other.chr" "def:Far" #f))
   (let ([env (citation-env
               (list (cons "x/other.chr"
                           (list (note-at "Far" "x/other.chr")))))])
     (citation-views
      (placed-in env citation-index "x/probe.chr"
                 ":- module(probe, []).\n\n% See Note [Far] in other.chr.\n"))))

  ;; An `in (lib)` is the library's file's, which is a lookup of the env's
  ;; interfaces: a library's Note is no `.chr` file's (§5.4, §7).
  (check-equal!
   "chr-index: a citation of a library's Note links to the library's page"
   (list (list "Shared" "x/lib.sls" "def:Shared" #f))
   (let ([env (import-env-of
               (list (interface-with "x/lib.sls" '(lib)
                                     (list (note-at "Shared" "x/lib.sls")))))])
     (citation-views
      (placed-in env citation-index "x/probe.chr"
                 ":- module(probe, []).\n\n% See Note [Shared] in (lib).\n"))))

  ;; The one Note of a title in the repo is a guess, as it is on a Scheme page:
  ;; the writer named no file, so the link says the lookup could not be sure (§7,
  ;; D32).
  (check-equal!
   "chr-index: the repo's one Note is a guess on a .chr page too"
   (list (list "Far" "deep/other.chr" "def:Far" 'note-elsewhere))
   (let ([env (citation-env
               (list (cons "deep/other.chr"
                           (list (note-at "Far" "deep/other.chr")))))])
     (citation-views
      (placed-in env citation-index "x/probe.chr"
                 ":- module(probe, []).\n\n% See Note [Far].\n"))))

  ;; A citation that finds no Note is plain text and one row of the report's
  ;; third list, which the total does not count (§7, D47): the counted names of a
  ;; file are its unplaced ones, and a citation is no name nothing placed.
  (check-equal!
   "chr-index: a citation that finds no Note is a row of the third list"
   (list '() (list (list "Nowhere" 3)))
   (let* ([placed (placed-in (import-env-of '()) citation-index "x/probe.chr"
                             ":- module(probe, []).\n\n% See Note [Nowhere].\n")]
          [gaps (chr-file-gaps "x/probe.chr" placed citation-index)]
          [rows (map (lambda (row)
                       (list (cx:unresolved_name-name row)
                             (cx:unresolved_name-line row)))
                     (cx:file_gaps-citations gaps))])
     (list (map cx:unresolved_name-name (cx:file_gaps-names gaps)) rows)))


  ;;; A body's names, in the report (§6.3's miss rule)

  ;; The report asks the language before it counts a name a file's own rows left,
  ;; so a body name the prelude or an imported library holds is plain text and no
  ;; row (§4.7). The second probe is the same goal in a file that imports no
  ;; library: `length` is the prelude's, and `append` is not.
  (check-equal!
   "chr-index: a body name a builtin holds is no report row"
   (list (list (list "p" 3))
         (list (list "p" 3) (list "length" 3) (list "append" 3)))
   (list (gap-names (gaps-of citation-index "x/probe.chr"
                             (string-append ":- module(probe, []).\n"
                                            ":- use_module(library(lists)).\n"
                                            "p(X) <=> length(X), append(X, X).\n")))
         (gap-names (gaps-of citation-index "x/probe.chr"
                             (string-append ":- module(probe, []).\n"
                                            ":- use_module(scheme).\n"
                                            "p(X) <=> length(X), append(X, X).\n")))))

  ;; A body name nothing answers is one row, at the name's own line: the site is
  ;; the record, so no arity or occurrence count can add a second (§4.7).
  (check-equal! "chr-index: a body name nothing answers is one row"
                (list (list "q" 3))
                (gap-names (gaps-of citation-index "x/probe.chr"
                                    (string-append ":- module(probe, []).\n"
                                                   ":- chr_constraint p(any).\n"
                                                   "p(X) <=> q(X).\n"))))

  ;; The order §6.3 asks in, read from the report's side: a name the file's own
  ;; rows answer is no row (`note`), and neither is one the language has
  ;; (`length`). The two goals nothing answers are the rows.
  (check-equal!
   "chr-index: a placed body name and a builtin are no row"
   (list (list "p" 4) (list "q" 4))
   (gap-names (gaps-of citation-index "x/probe.chr"
                       (string-append ":- module(probe, []).\n"
                                      ":- use_module(library(lists)).\n"
                                      ":- chr_constraint note(any, any).\n"
                                      "p(X) <=> note(X, X), length(X), q(X).\n"))))

  (check-equal! "chr-index: a .chr on disk that the list does not name is no file"
                (list (list cr:module_site "base" 0 #f #f))
                (module-sites
                 (placed-text (build-chr-index "." '("tests/unit/data/chr-use/useb.chr"))
                              "tests/unit/data/chr-use/useb.chr"
                              (read-file->string "tests/unit/data/chr-use/useb.chr"))))

  (check-equal! "chr-index: naming it in the list is what makes it a file"
                (list (list cr:module_site "base" 0
                            "tests/unit/data/chr-use/base.chr" #f))
                (module-sites (placed-file chr-use-index
                                           "tests/unit/data/chr-use/useb.chr")))

  ;; The second pin: the index's paths are the list's `.chr` paths, in path
  ;; order. The check asks git for the list — the run's input, and the reason
  ;; the smoke test's count moves only when a file is added (spec §12, D41) —
  ;; and compares, so an index that walked the checkout instead would show up
  ;; as the difference it is: every untracked `.chr` on disk, which the main
  ;; checkout's `bench/` is full of and a worktree has none of, would be in it.
  ;; No count is written down here: the check is that the two lists are one.
  (check-equal! "chr-index: the index's paths are exactly the list's .chr paths"
                (list #t #t)
                (let ([paths (chr-index-paths corpus-index)]
                      [listed (filter chr-path? (tracked-paths!))])
                  (list (equal? paths listed)
                        (equal? paths (list-sort string<? paths)))))

  (check-equal! "chr-index: step 1 is the using file's own directory"
                (list (list cr:module_site "base" 0
                            "tests/unit/data/chr-use/base.chr" #f))
                (module-sites (placed-file chr-use-index
                                           "tests/unit/data/chr-use/useb.chr")))

  (check-equal! "chr-index: step 2 is chr/ at the root, and the duplicate never wins"
                (list (list cr:module_site "scheme" 0 "chr/scheme.chr" #f))
                (module-sites (placed-text scheme-index "checker/probe.chr"
                                           ":- use_module(scheme).\n")))

  (check-equal! "chr-index: two files declare scheme, and both are the module's"
                (list "chr/scheme.chr" "tests/unit/data/chr-dup/scheme.chr")
                (chr-index-modules-of scheme-index "scheme"))

  (check-equal! "chr-index: step 3 finds the only candidate, as a guess"
                (list (list cr:module_site "unify" 0 "checker/unify.chr"
                            (list 'third-step 1)))
                (module-sites (placed-text unify-index "spikes/probe/h5.chr"
                                           ":- use_module(unify).\n")))

  (check-equal! "chr-index: step 3 with several candidates is the nearest directory"
                (list (list cr:module_site "hit" 0
                            "tests/unit/data/chr-guess/sub/deep/hit.chr"
                            (list 'third-step 2)))
                (module-sites (placed-text guess-index
                                           "tests/unit/data/chr-guess/sub/probe.chr"
                                           ":- use_module(hit).\n")))

  (check-equal! "chr-index: a tie at step 3 is the first in path order"
                (list (list cr:module_site "dup" 0
                            "tests/unit/data/chr-guess/tie1/dup.chr"
                            (list 'third-step 2)))
                (module-sites (placed-text guess-index
                                           "tests/unit/data/chr-guess/x/probe.chr"
                                           ":- use_module(dup).\n")))

  (check-equal! "chr-index: a file that declares another name is no hit"
                (list (list cr:module_site "wrong" 0 #f #f))
                (module-sites (placed-text name-index
                                           "tests/unit/data/chr-name/probe.chr"
                                           ":- use_module(wrong).\n")))

  (check-equal! "chr-index: and no file of the run is named for the other module"
                (list (list cr:module_site "right" 0 #f #f))
                (module-sites (placed-text name-index
                                           "tests/unit/data/chr-name/probe.chr"
                                           ":- use_module(right).\n")))

  ;; The path knows the name; the name table does not, since §6.3 would not
  ;; take that file for `right` (Note [A module's file and a module's name]).
  (check-equal! "chr-index: the path knows the name wrong.chr declares, no name does"
                (list "right" '() '())
                (list (chr-index-module name-index "tests/unit/data/chr-name/wrong.chr")
                      (chr-index-modules-of name-index "right")
                      (chr-index-modules-of name-index "wrong")))

  (check-equal! "chr-index: a .chr file that does not read is still a module's file"
                (list (list cr:module_site "broken" 0 "nested/broken.chr" #f))
                (module-sites (placed-text fixture-index "nested/probe.chr"
                                           ":- use_module(broken).\n")))

  (check-equal! "chr-index: it has no declared name, and its import is no guess"
                (list #f #f)
                (let ([info (placed-text fixture-index "nested/probe.chr"
                                         ":- use_module(broken).\n")])
                  (list (chr-index-module fixture-index "nested/broken.chr")
                        (cr:site-guess (car (cr:chr_info-sites info))))))

  ;;; §6.4's names: one library per file, made when the index is built

  (check-equal! "chr-index: a file's library is what its declarations give"
                (list "shapes"
                      "tests/unit/chr/shapes.chr"
                      (generated-names-of "tests/unit/chr/shapes.chr"))
                (let ([library (schema-library-of corpus-index
                                                  "tests/unit/chr/shapes.chr")])
                  (if library
                      (list (cr:schema_module-module library)
                            (cr:schema_module-path library)
                            (schema-names-of-path corpus-index
                                                  "tests/unit/chr/shapes.chr"))
                      '())))

  ;; The library's two views are one list of names: the table by name holds
  ;; them all, and a name it holds carries the anchor its declaration minted.
  (check-equal! "chr-index: a file's names by lookup are the same names"
                (list #t #t #t)
                (let ([library (schema-library-of corpus-index
                                                  "tests/unit/chr/shapes.chr")])
                  (if library
                      (let ([by-name (cr:schema_module-by_name library)])
                        (list (= (length (cr:schema_module-names library))
                                 (hashtable-size by-name))
                              (some? (memp (lambda (entry)
                                             (string=? (cr:schema_name-name entry)
                                                       "make-point"))
                                           (cr:schema_module-names library)))
                              (let ([found (hashtable-lookup by-name "make-point")])
                                (if found
                                    (string=? (cr:schema_name-anchor found)
                                              "def:point:2")
                                    #f))))
                      (list #f #f #f))))

  ;; The invariant F1 broke, over the real corpus and over the probe below: a
  ;; library is made from the file its module names — `M.chr` that declares
  ;; `M` — and its names are that file's.
  (check-equal! "chr-index: every library is made from the file its module names"
                (list '() '())
                (list (foreign-libraries (chr-schema-modules corpus-index))
                      (foreign-libraries (chr-schema-modules probe-index))))

  ;; §6.3 asks a body name strictly, across files: the caller's `c(X)` has one
  ;; argument and the module's `c` two, so nothing answers it, while `c(X, X)`
  ;; lands on `def:c/2`. A loose lookup would land both, which the page may not
  ;; do: a body name stands for one arity (Note [A body's names] in
  ;; (code-explorer chr-decl)). The one that landed keeps no row to ask and the
  ;; one that did not keeps both, so the lookup asks them of the next file.
  (check-equal! "chr-index: a c/1 call does not land on a c/2 declaration"
                (list (list "c" 1 #f (some cr:dk_function))
                      (list "c" 2 "def:c/2" #f))
                (map (lambda (site)
                       (list (cr:site-name site) (cr:site-arity site)
                             (if (cr:site-anchor site) (cr:site-anchor site) #f)
                             (cr:site-fallback site)))
                     (filter (lambda (site) (string=? (cr:site-name site) "c"))
                             (cr:chr_info-sites
                              (placed-file arity-index
                                           (string-append probe-root
                                                          "/arity/caller.chr"))))))

  (check-equal! "chr-index: an unexported function does not hide a constructor"
                (list (list cr:use_site "def:t:2" "build/explorer-test/chr-name/shadow/base.chr"))
                (map (lambda (site)
                       (list (cr:site-kind site)
                             (if (cr:site-anchor site) (cr:site-anchor site) #f)
                             (if (cr:site-path site) (cr:site-path site) #f)))
                     (filter (lambda (site)
                               (and (string=? (cr:site-name site) "t")
                                    (>= (cr:site-line site) 3)))
                             (cr:chr_info-sites
                              (placed-file shadow-index
                                           (string-append probe-root
                                                          "/shadow/caller.chr"))))))

  ;; The rule `admit-index` was made for (D45).
  (check-equal! "chr-index: a type entry admits the type, not its constructor"
                (list (list cr:use_site "def:t")
                      (list cr:unplaced_site #f))
                (map (lambda (site)
                       (list (cr:site-kind site)
                             (if (cr:site-anchor site) (cr:site-anchor site) #f)))
                     (filter (lambda (site)
                               (and (string=? (cr:site-name site) "t")
                                    (>= (cr:site-line site) 3)))
                             (cr:chr_info-sites
                              (placed-file admit-index
                                           (string-append probe-root
                                                          "/admit/caller.chr"))))))

  (check-equal! "chr-index: a path with no file and a broken file have no library"
                (list #f #f)
                (list (some? (schema-library-of corpus-index "nowhere/x.chr"))
                      (some? (schema-library-of fixture-index
                                                "nested/broken.chr"))))

  (check-equal! "chr-index: two files of one module are two libraries"
                (list "chr/scheme.chr" "tests/unit/data/chr-dup/scheme.chr")
                (map cr:schema_module-path
                     (filter (lambda (library)
                               (string=? (cr:schema_module-module library)
                                         "scheme"))
                             (chr-schema-modules scheme-index))))

  ;;; The link that leaves the file: a body name another module declares (§6.3)

  ;; The goal `note(X, t(1))` is a constraint and a constructor of the file
  ;; beside it: both are uses of `base.chr`'s declarations, at their own anchors,
  ;; with no guess — the caller's own directory is §6.3's first step, which is no
  ;; step at all. The argument is the case the value position does not cover: a
  ;; constructor inside a group asks the value pair (§6.3).
  (check-equal! "chr-index: a goal names another module's constraint, no guess"
                (list cr:use_site "note" "build/explorer-test/chr-name/beside/base.chr"
                                  "def:note/2" #f)
                (target-of (placed-file beside-index
                                        (string-append probe-root "/beside/caller.chr"))
                           "note"))

  (check-equal! "chr-index: a constructor in an argument links, list-less import"
                (list cr:use_site "t" "build/explorer-test/chr-name/beside/base.chr"
                                  "def:t:2" #f)
                (target-of (placed-file beside-index
                                        (string-append probe-root "/beside/caller.chr"))
                           "t"))

  ;; Two files provide `c/1` and the caller's goal says `c`: the first import in
  ;; file order answers, and the link says why it is a guess (§6.3, §4.7).
  (check-equal! "chr-index: a body name two imports provide is the first, as a guess"
                (list cr:use_site "c" "build/explorer-test/chr-name/providers/one.chr"
                                  "def:c/1" 'ambiguous)
                (target-of
                 (placed-file providers-index
                              (string-append probe-root "/providers/caller.chr"))
                 "c"))

  ;; A function the import's list names with `fun f/1`: the body's `f` is a
  ;; value and the function is the row that answers it, listed by the import
  ;; (§6.2, §6.3). The entry's own site is the list's and `target-of` skips it.
  (check-equal! "chr-index: a function an import's list names with fun f/N links"
                (list cr:use_site "f" "tests/unit/data/chr-entries/mod.chr"
                                  "def:f/1" #f)
                (target-of (placed-text entries-index
                                        "tests/unit/data/chr-entries/probe.chr"
                                        (string-append ":- use_module(mod, [fun f/1]).\n"
                                                       "p(X) <=> Y = f(X).\n"))
                           "f"))

  ;; A module whose `.chr` the run has not is a library with no file: its names
  ;; link to nothing, the page marks them `tok unresolved` and the report lists
  ;; them in the section that is not counted, since the import is what makes the
  ;; file lean (§6.3, §4.7).
  (check-equal! "chr-index: a name of a module with no file is no link, not counted"
                (list (list cr:unplaced_site "ghost" #f #f #f)
                      (list (list "p" 2) (list "ghost" 2)))
                (let ([text (string-append ":- use_module(absent).\n"
                                           "p(X) <=> ghost(X).\n")])
                  (list (target-of (placed-text entries-index "x/probe.chr" text)
                                   "ghost")
                        (gap-names (gaps-of entries-index "x/probe.chr" text)))))

  ;; A body name placed in another file is a use of that file's declaration: the
  ;; `.chr` references page lists it against the target's own path and anchor,
  ;; with no guess, and the tooltip the page draws is §4.6's (§8, §6.3).
  (check-equal! "chr-index: a body name of another file is a use of its declaration"
                (list "build/explorer-test/chr-name/beside/caller.chr"
                      (list (list "build/explorer-test/chr-name/beside/base.chr"
                                  "def:note/2" 3 "p(X) <=> note(X, t(1))." #f)
                            (list "build/explorer-test/chr-name/beside/base.chr"
                                  "def:t:2" 3 "p(X) <=> note(X, t(1))." #f)))
                (uses-of-text beside-index
                              "build/explorer-test/chr-name/beside/caller.chr"
                              (string-append ":- module(caller).\n"
                                             ":- use_module(base).\n"
                                             "p(X) <=> note(X, t(1)).\n")))

  ;;; The file a Scheme file's schema import lands on (§6.3, §5.5)

  ;; A file under a test directory is a guess: the run is sure of a module's
  ;; file only when exactly one candidate is outside one.
  (check-equal! "chr-index: a schema file in test data is a guess"
                (list "tests/unit/chr/shapes.chr" (list 'third-step 1))
                (placed-view (chr-schema-file "tests/unit/x.ss"
                                              (list "tests/unit/chr/shapes.chr"))))

  (check-equal! "chr-index: a schema file outside test data is no guess"
                (list "vhc/chr/core.chr" #f)
                (placed-view (chr-schema-file "vhc/backend/lower.sls"
                                              (list "vhc/chr/core.chr"))))

  ;; Test data is a path with a component `tests` (G12), not a prefix:
  ;; `code-explorer/tests/...` is one and `code-explorer/chr/` is not, so the
  ;; explorer's own schema is the one outside test data and no guess is
  ;; attached. A string-prefix test would call both outside and guess.
  (check-equal! "chr-index: a tests component is test data wherever it stands"
                (list "code-explorer/chr/cx_page.chr" #f)
                (placed-view
                 (chr-schema-file "code-explorer/main.sls"
                                  (list "code-explorer/tests/fixtures/tree/nested/decl.chr"
                                        "code-explorer/chr/cx_page.chr"))))

  ;; Two candidates, both outside test data: §6.3's third step decides, by the
  ;; longest shared directory prefix with the importing file.
  (check-equal! "chr-index: two candidate files are step 3, the nearest one"
                (list "vhc/chr/core.chr" (list 'third-step 2))
                (placed-view (chr-schema-file "vhc/backend/lower.sls"
                                              (list "checker/ty.chr"
                                                    "vhc/chr/core.chr"))))

  (check-equal! "chr-index: a module with no file of the run is no file"
                (list #f)
                (list (chr-schema-file "tests/unit/x.ss" '())))

  (check-equal! "chr-index: a library import is no site"
                '()
                (module-sites (placed-text fixture-index "nested/probe.chr"
                                           ":- use_module(library(lists)).\n")))

  (check-equal! "chr-index: a library import is recorded, spelled library(L)"
                (list (list "library(lists)" #f '()))
                (imports-of ":- use_module(library(lists)).\n"))

  (check-equal! "chr-index: a file that imports a library leans on it"
                #t
                (cx:file_gaps-leans (gaps-of fixture-index "nested/probe.chr"
                                             ":- use_module(library(lists)).\n")))

  (check-equal! "chr-index: a module with no file of the run leans too"
                (list #t #f)
                (list (cx:file_gaps-leans (gaps-of fixture-index "nested/probe.chr"
                                                   ":- use_module(scheme).\n"))
                      (cx:file_gaps-leans (gaps-of fixture-index "nested/probe.chr"
                                                   ":- use_module(decl).\n"))))

  (check-equal! "chr-index: an entry list admits the type it names"
                (list (list cr:use_site "thing" "tests/unit/data/chr-entries/mod.chr"
                            "def:thing" #f))
                (list (target-of (placed-text entries-index
                                              "tests/unit/data/chr-entries/probe.chr"
                                              (string-append
                                               ":- use_module(mod, [type(thing/0)]).\n"
                                               ":- chr_type p ---> p(x :: thing).\n"))
                                 "thing")))

  (check-equal! "chr-index: and leaves out the type it does not"
                (list (list cr:unplaced_site "thing" #f #f #f))
                (list (target-of (placed-text entries-index
                                              "tests/unit/data/chr-entries/probe.chr"
                                              (string-append
                                               ":- use_module(mod, [type(other/0)]).\n"
                                               ":- chr_type p ---> p(x :: thing).\n"))
                                 "thing")))

  (check-equal! "chr-index: an empty list admits nothing"
                (list (list cr:unplaced_site "thing" #f #f #f))
                (list (target-of (placed-text entries-index
                                              "tests/unit/data/chr-entries/probe.chr"
                                              (string-append
                                               ":- use_module(mod, []).\n"
                                               ":- chr_type p ---> p(x :: thing).\n"))
                                 "thing")))

  (check-equal! "chr-index: a c/1 entry lands on the constraint, a fun f/1 on the fun"
                (list (list "mod" "tests/unit/data/chr-entries/mod.chr" "def:c/1")
                      (list "mod" "tests/unit/data/chr-entries/mod.chr" "def:f/1"))
                (list (entry-target entries-index ":- use_module(mod, [c/1]).\n"
                                    "c")
                      (entry-target entries-index ":- use_module(mod, [fun f/1]).\n"
                                    "f")))

  (check-equal! "chr-index: a type the file declares is its own, not the import's"
                (list (list cr:use_site "thing" #f "def:thing" #f))
                (list (target-of (placed-text entries-index
                                              "x/own.chr"
                                              (string-append
                                               ":- use_module(mod).\n"
                                               ":- opaque_type thing.\n"
                                               ":- chr_type p ---> p(x :: thing).\n"))
                                 "thing")))

  ;; The probe stands beside both files, so each import is §6.3's first step and
  ;; no path is a guess: what the check isolates is `several?`, which a second
  ;; record of the same module must not raise (a page would then say `use guess`
  ;; of a name the file plainly has).
  (check-equal! "chr-index: one module imported twice provides one answer, no guess"
                (list (list cr:use_site "thing" "tests/unit/data/chr-entries/mod.chr"
                            "def:thing" #f))
                (list (target-of (placed-text entries-index
                                              "tests/unit/data/chr-entries/probe.chr"
                                              (string-append
                                               ":- use_module(mod).\n"
                                               ":- use_module(mod).\n"
                                               ":- chr_type p ---> p(x :: thing).\n"))
                                 "thing")))

  ;; Two files that both provide it: that is the guess, the first import in
  ;; file order is the one kept, and the reason is the name's and not the
  ;; file's — the file itself is §6.3's first step, no guess at all.
  (check-equal! "chr-index: a name two imports provide is the first, as a guess"
                (list (list cr:use_site "thing" "tests/unit/data/chr-entries/mod2.chr"
                            "def:thing" 'ambiguous))
                (list (target-of (placed-text entries-index
                                              "tests/unit/data/chr-entries/probe.chr"
                                              (string-append
                                               ":- use_module(mod2, [type(thing/0)]).\n"
                                               ":- use_module(mod, [type(thing/0)]).\n"
                                               ":- chr_type probe ---> p(x :: thing).\n"))
                                 "thing")))

  ;; A name of ir.chr that core.chr declares, and one chr/scheme.chr does: the
  ;; acceptance rows §6.3 is written for.
  (check-equal! "chr-index: ir.chr's export is core.chr's, by path and anchor"
                (list (list cr:use_site "export" "vhc/chr/core.chr" "def:export" #f))
                (list (target-of (placed-file corpus-index "vhc/chr/ir.chr") "export")))

  (check-equal! "chr-index: ir.chr's rep and decl are core.chr's too"
                (list (list cr:use_site "rep" "vhc/chr/core.chr" "def:rep" #f)
                      (list cr:use_site "decl" "vhc/chr/core.chr" "def:decl" #f))
                (list (target-of (placed-file corpus-index "vhc/chr/ir.chr") "rep")
                      (target-of (placed-file corpus-index "vhc/chr/ir.chr") "decl")))

  (check-equal! "chr-index: ir.chr's bytevector is chr/scheme.chr's, at step 2"
                (list (list cr:use_site "bytevector" "chr/scheme.chr"
                            "def:bytevector" #f))
                (list (target-of (placed-file corpus-index "vhc/chr/ir.chr")
                                 "bytevector")))

  (check-equal! "chr-index: ir.chr and lower.chr leave no site unplaced"
                (list 0 0)
                (list (unplaced-count (placed-file corpus-index "vhc/chr/ir.chr"))
                      (unplaced-count (placed-file corpus-index "vhc/chr/lower.chr"))))

  ;; The corpus's own case of step 3, which the fixtures make a rule rather
  ;; than an accident: h5.chr's four modules live in checker/, and 17 of its
  ;; type names come from there. The fixture tree's `nested/deep/mod.chr`
  ;; imports `twin`, and two files in two other directories are its only
  ;; candidates, so that page holds the corpus's second guess (§6.3).
  (check-equal! "chr-index: h5.chr's four modules are guesses, and 17 of its types"
                (list 4 #t)
                (let ([guesses (guesses-of "spikes/h5-unify/h5.chr")])
                  (list (car guesses) (>= (car (cdr guesses)) 17))))

  (check-equal! "chr-index: every guess of the corpus is on h5.chr or the twin's import"
                (list "code-explorer/tests/fixtures/tree/nested/deep/mod.chr"
                      "spikes/h5-unify/h5.chr")
                guess-pages)

  ;; The tally, printed like the other corpus passes: a check that says how
  ;; much it read cannot pass on nothing. Its last number is the single
  ;; leftover below, the fixture's `nowhere`.
  (printf (string-append "chr-index: ~a files, ~a type names (step 1 ~a, 2 ~a,"
                         " 3 ~a), ~a body names (step 1 ~a, 2 ~a, 3 ~a), ~a"
                         " builtins, ~a entries, ~a module names, ~a guesses,"
                         " ~a left over\n")
          corpus-count
          (+ (counted 'type 1) (counted 'type 2) (counted 'type 3))
          (counted 'type 1) (counted 'type 2) (counted 'type 3)
          (+ (counted 'body 1) (counted 'body 2) (counted 'body 3))
          (counted 'body 1) (counted 'body 2) (counted 'body 3)
          (counted 'builtin 1)
          (+ (counted 'entry 1) (counted 'entry 2) (counted 'entry 3))
          (+ (counted 'module 1) (counted 'module 2) (counted 'module 3))
          (length corpus-guesses) (length corpus-leftovers))

  (check-equal! "chr-index: no tracked .chr file makes the lookup raise"
                '() (reverse corpus-raises))

  ;; Floors, not equalities: a new `.chr` file must not turn a green suite red.
  (check-equal! "chr-index: the corpus's three steps, at their floors"
                (list #t #t #t)
                (list (>= (counted 'type 1) 600) (>= (counted 'type 2) 150)
                      (>= (counted 'type 3) 10)))

  (check-equal! "chr-index: the corpus leaves only the fixture's one name unplaced"
                '() (unexpected-leftovers))

  (check-equal! "chr-index: and every entry of every import places too"
                (list #t #t)
                (list (>= (counted 'entry 1) 19)
                      (= 0 (+ (counted 'entry 2) (counted 'entry 3)))))
  ;; The two modules the file imports contribute no use: their names are no
  ;; declaration (§6.2).
  (check-equal! "chr-index: what a use is, as the references pages' data"
                (list "nested/deep/mod.chr"
                      (list
                       (list "nested/deep/mod.chr" "def:pt" 7
                             ":- module(mod, [type(pt/0), type(loc/0), c/1, fun size/1])."
                             #f)
                       (list "nested/deep/mod.chr" "def:loc" 7
                             ":- module(mod, [type(pt/0), type(loc/0), c/1, fun size/1])."
                             #f)
                       (list "nested/deep/mod.chr" "def:c/1" 7
                             ":- module(mod, [type(pt/0), type(loc/0), c/1, fun size/1])."
                             #f)
                       (list "nested/deep/mod.chr" "def:size/1" 7
                             ":- module(mod, [type(pt/0), type(loc/0), c/1, fun size/1])."
                             #f)
                       (list "nested/deep/deep.chr" "def:flag" 9
                             ":- use_module(deep, [type(flag/0)])." #f)
                       (list "nested/deep/mod.chr" "def:pt" 16
                             ":- chr_type loc ---> loc(at :: pt, on :: flag) ; unset."
                             #f)
                       (list "nested/deep/deep.chr" "def:flag" 16
                             ":- chr_type loc ---> loc(at :: pt, on :: flag) ; unset."
                             #f)
                       (list "nested/deep/mod.chr" "def:pt" 23
                             ":- chr_constraint c(pt)." #f)
                       (list "nested/deep/mod.chr" "def:pt" 24
                             ":- chr_constraint note(pt, string)." #f)
                       (list "nested/deep/mod.chr" "def:pt" 26
                             ":- function (size(list(pt)) -> int)." #f)
                       ;; The fixture's two rules and its equation: a head and a
                       ;; goal are uses of the file's own declarations (§6.3), and
                       ;; so is the argument of the `=` on line 31 — `def:pt:2` is
                       ;; the constructor, whose anchor is its own.
                       (list "nested/deep/mod.chr" "def:c/1" 31
                             "keep @ c(P) <=> P = pt(1, 2) | note(P, \"x\")." #f)
                       (list "nested/deep/mod.chr" "def:pt:2" 31
                             "keep @ c(P) <=> P = pt(1, 2) | note(P, \"x\")." #f)
                       (list "nested/deep/mod.chr" "def:note/2" 31
                             "keep @ c(P) <=> P = pt(1, 2) | note(P, \"x\")." #f)
                       (list "nested/deep/mod.chr" "def:note/2" 33
                             "note(P, Y) <=> Y = \"x\", c(P)." #f)
                       (list "nested/deep/mod.chr" "def:c/1" 33
                             "note(P, Y) <=> Y = \"x\", c(P)." #f)
                       (list "nested/deep/mod.chr" "def:size/1" 36
                             "size([]) -> 0." #f)))
                (fixture-uses "nested/deep/mod.chr"))

  ;; A name §6.3's third step placed is a use of the file that step picked, and
  ;; the record says the link is a guess (§4.4, D22).
  (check-equal! "chr-index: a guessed use is marked"
                (list "x/probe.chr"
                      (list (list "tests/unit/data/chr-guess/other/hit.chr"
                                  "def:flag" 3
                                  ":- chr_type t ---> t(f :: flag)." #t)))
                (uses-of-text guess-index "x/probe.chr"
                              (string-append ":- use_module(hit).\n\n"
                                             ":- chr_type t ---> t(f :: flag).\n")))

  ;; A fixture whose rows are all the kinds a references entry has (§8): a type
  ;; and its constructors, a labelled field and two positional ones, a constraint
  ;; by arity and one with arguments, three functions, and the Note its `%`
  ;; comment declares (§7, a row of its own). `paint` and the unnamed
  ;; rule after it are rules — no anchor, so no entry — and `loc`, the export the
  ;; header lists and the file does not declare, is the export row that is no
  ;; declaration either (§4.4, D32). The anchors are the declarations' own,
  ;; `def:` and the arity, and a positional field's is the one §6.4 makes for it
  ;; (`pt-1`, D35).
  (check-equal!
   "chr-index: a .chr file's declarations have entries, a rule and an export none"
   (list "nested/decl.chr"
         (list (list "def:color" "color" cx:rk_type 12)
               (list "def:red" "red" cx:rk_constructor 12)
               (list "def:green" "green" cx:rk_constructor 12)
               (list "def:blue" "blue" cx:rk_constructor 12)
               (list "def:mix" "mix" cx:rk_constructor 12)
               (list "def:mix-of" "mix-of" cx:rk_field 12)
               (list "def:pos" "pos" cx:rk_type 14)
               (list "def:pt" "pt" cx:rk_constructor 14)
               (list "def:pt-1" "pt-1" cx:rk_field 14)
               (list "def:pt-2" "pt-2" cx:rk_field 14)
               (list "def:opaque" "opaque" cx:rk_type 16)
               (list "def:c/1" "c" cx:rk_constraint 18)
               (list "def:note/2" "note" cx:rk_constraint 19)
               (list "def:size/1" "size" cx:rk_function 21)
               (list "def:mk/1" "mk" cx:rk_function 22)
               (list "def:shade/1" "shade" cx:rk_function 23)
               (list (string-append
                      "def:A%20%60.chr%60%20Note%20is%20a%20%60%25%60%20line"
                      "%20holding%20only%20the%20words")
                     "A `.chr` Note is a `%` line holding only the words"
                     cx:rk_note 31)))
   (fixture-entries "nested/decl.chr"))

  ;; A file with no declaration at all gets a record with no entries: an empty
  ;; list is an answer, and a header whose names are all the export list's, with a
  ;; rule under it, is a file with no entry (§8).
  (check-equal! "chr-index: a .chr file with no declaration has no entry"
                (list "x/probe.chr" '())
                (entries-view
                 (chr-file-entries
                  "x/probe.chr"
                  (placed-text fixture-index "x/probe.chr"
                               (string-append ":- module(probe, [type(loc/0)]).\n"
                                              "\n"
                                              "keep @ true <=> true.\n")))))

  (let ()

    ;;; §6.3's last bullet: a `host:` call (spec §6.3)

    ;; An index over nothing: a `host:` call asks the import env and no `.chr`
    ;; file at all.
    (define no-chr-index (build-chr-index "." '()))

    ;; The tracked Scheme files, git's answer: the `.sls` and `.ss` ones, since
    ;; a `.scm` is no Scheme file here (§3).
    (define scheme-paths
      (filter (lambda (path)
                (let ([n (string-length path)])
                  (or (and (>= n 4) (string=? (substring path (- n 4) n) ".sls"))
                      (and (>= n 3) (string=? (substring path (- n 3) n) ".ss")))))
              (tracked-paths!)))

    ;; The index over every tracked Scheme file and the env of its interfaces: a
    ;; `host:` call asks the repo itself (§10, §6.3).
    (define repo-index (build-index "." scheme-paths))
    (define repo-env (index-env repo-index))

    ;; The interface of a path this index has, which every path here is.
    (define (interface-of index path)
      (let ([iface (index-interface index path)])
        (if iface iface (error 'interface-of "no interface for " path))))

    ;; An interface a check builds by hand, its file defining these names at the
    ;; top level: what the env's seventh table is filled from (§6.3).
    (define (defining-interface path parts definitions)
      (cs:make-interface path (some (cs:make-library_name parts)) '()
                         definitions '()))

    ;; The env of one Scheme file that defines `pa` and `pb`: the two-call and
    ;; the gap checks below ask it, and nothing of the repo is in it.
    (define calls-env
      (import-env-of
       (list (defining-interface "x/calls.sls" (list "x" "calls")
                                 (list "pa" "pb")))))

    ;; The `host:` sites of a text at path, placed in env: the line, the name, the
    ;; file the lookup placed it in, that file's anchor, and the guess.
    (define (host-sites env path text)
      (map (lambda (site)
             (list (cr:site-line site) (cr:site-name site) (cr:site-path site)
                   (cr:site-anchor site) (cr:site-guess site)))
           (filter (lambda (site) (cr:host_site? (cr:site-kind site)))
                   (cr:chr_info-sites (placed-in env no-chr-index path text)))))

    ;; A call the lookup placed is no gap, and one it did not is, in the record's
    ;; own list for them (§4.7, G11): the probe's own text either way, and the
    ;; repo's one such call, which its fixture file leaves to the report.
    (define (host-gaps env path text)
      (map cx:unresolved_name-name
           (cx:file_gaps-hosts
            (chr-file-gaps path (placed-in env no-chr-index path text)
                           no-chr-index))))

    ;; The same rule over a real file: tests/checker/fail/syntax-define.sls
    ;; defines `f` twice, and the repo's table holds both under `f`, with the
    ;; counts `def-anchor` writes a repeat's anchor from (§4.4, D32).
    (define twice-defined "tests/checker/fail/syntax-define.sls")

    (define its-f
      (filter (lambda (def)
                (string=? (cs:top_level-path def) twice-defined))
              (hashtable-lookup (cs:import_env-top_level_definitions repo-env) "f")))

    ;;; The corpus's `host:` sites (§6.3's last bullet): three calls, in the
    ;;; repo's own answer

    ;; Every `host:` site of the tracked `.chr` files, placed against the run's
    ;; two indexes: path, line, name, the file it links to, anchor, guess, in path
    ;; order and site order.
    (define corpus-host-sites
      (fold-right
       append '()
       (map (lambda (path)
              (let ([placed (chr-place path (chr-index-info corpus-index path)
                                       corpus-index repo-env)])
                (fold-right
                 (lambda (site acc)
                   (if (cr:host_site? (cr:site-kind site))
                       (cons (list path (cr:site-line site) (cr:site-name site)
                                   (cr:site-path site) (cr:site-anchor site)
                                   (cr:site-guess site))
                             acc)
                       acc))
                 '()
                 (cr:chr_info-sites placed))))
            corpus-paths)))

    ;; checker/ty_print.chr's two calls, in the repo's own env: one definition
    ;; each, and a guess (§6.3).
    (check-equal!
     "chr-index: ty_print.chr's two host: calls are guesses on hosts.sls"
     (list (list 150 "vhc_symbol_text" "checker/hosts.sls" "def:vhc_symbol_text"
                 cr:guess_one_top_level)
           (list 151 "vhc_int_text" "checker/hosts.sls" "def:vhc_int_text"
                 cr:guess_one_top_level))
     (host-sites repo-env "checker/ty_print.chr"
                 (read-file->string "checker/ty_print.chr")))

    (check-equal!
     "chr-index: a host: call is a gap only when no Scheme file defines it"
     (list '() (list "vhc_test") (list "vhc_test"))
     (list (host-gaps calls-env "x/probe.chr" "p(X) <=> host:pa(X).\n")
           (host-gaps repo-env "x/probe.chr" "p(X) <=> host:vhc_test(X).\n")
           (host-gaps repo-env "x/chr_prog.chr"
                      (read-file->string
                       "tests/unit/data/chr_prog/chr_prog.chr"))))

    ;; Two Scheme files that define the name are no answer, and neither is a repo
    ;; that defines it nowhere: the site keeps no anchor and no file, so the page
    ;; marks it `tok unresolved` and the report counts it (§6.3).
    (check-equal!
     "chr-index: a host: name two Scheme files define, or none, is unresolved"
     (list (list (list 1 "twice" #f #f #f))
           (list (list 1 "nowhere" #f #f #f)))
     (list (host-sites (import-env-of
                        (list (defining-interface "x/one.sls" (list "x" "one")
                                                  (list "twice"))
                              (defining-interface "x/two.sls" (list "x" "two")
                                                  (list "twice"))))
                       "x/probe.chr" "p(X) <=> host:twice(X).\n")
           (host-sites repo-env "x/probe.chr" "p(X) <=> host:nowhere(X).\n")))

    ;; Two calls in one body are two links, and a call is no declaration of the
    ;; file it stands in: the rule is the file's one declaration (§6.3, §6.2).
    (check-equal!
     "chr-index: two host: calls in one body are two links, and no declaration"
     (list (list (list 1 "pa" "x/calls.sls" "def:pa" cr:guess_one_top_level)
                 (list 1 "pb" "x/calls.sls" "def:pb" cr:guess_one_top_level))
           1)
     (let* ([placed (placed-in calls-env no-chr-index "x/probe.chr"
                               "p @ true <=> host:pa(X), host:pb(X).\n")])
       (list (map (lambda (site)
                    (list (cr:site-line site) (cr:site-name site)
                          (cr:site-path site) (cr:site-anchor site)
                          (cr:site-guess site)))
                  (filter (lambda (site) (cr:host_site? (cr:site-kind site)))
                          (cr:chr_info-sites placed)))
             (length (cr:chr_info-declarations placed)))))

    ;; A name one file defines twice is two definitions of one name, so it is
    ;; several and no answer: the anchor would be a choice between `def:twice`
    ;; and `def:twice:2` (§4.4, D32, §6.3).
    (check-equal!
     "chr-index: a name one file defines twice is no answer either"
     (list (list 1 "twice" #f #f #f))
     (host-sites (import-env-of
                  (list (defining-interface "x/one.sls" (list "x" "one")
                                            (list "twice" "twice"))))
                 "x/probe.chr" "p(X) <=> host:twice(X).\n"))

    (check-equal!
     "chr-index: a real file's two definitions of `f` are entries of n 1 and 2"
     (list 2 #t #t)
     (list (length its-f)
           (some? (memp (lambda (def) (= 1 (cs:top_level-n def))) its-f))
           (some? (memp (lambda (def) (= 2 (cs:top_level-n def))) its-f))))

    (check-equal!
     "chr-index: and the real file's twice-defined name answers no call"
     (list (list 1 "f" #f #f #f))
     (host-sites (import-env-of (list (interface-of repo-index twice-defined)))
                 "x/probe.chr" "p(X) <=> host:f(X).\n"))

    ;; ty_print.chr's two calls are the repo's only placed ones, and
    ;; chr_prog.chr's the only one left: a wrong answer anywhere — an extra call
    ;; the walk invented, or a link a `.chr` declaration answered — is a row
    ;; that moves here (§6.3, §4.7).
    (check-equal!
     "chr-index: the corpus's three host: sites, two placed and one not"
     (list (list "checker/ty_print.chr" 150 "vhc_symbol_text"
                 "checker/hosts.sls" "def:vhc_symbol_text" cr:guess_one_top_level)
           (list "checker/ty_print.chr" 151 "vhc_int_text"
                 "checker/hosts.sls" "def:vhc_int_text" cr:guess_one_top_level)
           (list "tests/unit/data/chr_prog/chr_prog.chr" 4 "vhc_test" #f #f #f))
     corpus-host-sites)

    ;; And the report's side of it: one `.chr` file hands the report a `host:`
    ;; name, the fixture's, so the run's counted total carries one name from
    ;; these three sites and no more (§4.7, G11).
    (check-equal!
     "chr-index: the corpus's one host: gap is the fixture's vhc_test"
     (list (list "tests/unit/data/chr_prog/chr_prog.chr"
                 (list (list "vhc_test" 4))))
     (filter
      (lambda (row) (pair? (cadr row)))
      (map (lambda (path)
             (let* ([placed (chr-place path (chr-index-info corpus-index path)
                                       corpus-index repo-env)]
                    [gaps (chr-file-gaps path placed corpus-index)])
               (list path
                     (map (lambda (name)
                            (list (cx:unresolved_name-name name)
                                  (cx:unresolved_name-line name)))
                          (cx:file_gaps-hosts gaps)))))
           corpus-paths)))
)
)
