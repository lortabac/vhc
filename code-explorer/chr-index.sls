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
(library (code-explorer chr-index)
  (export
    ;; Building it
    build-chr-index
    ;; Asking it
    chr-index-paths chr-index-info chr-index-module chr-index-modules-of
    chr-index-names chr-index-schema
    ;; What §6.3 places, and what the report gets
    chr-place chr-file-gaps)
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
  `chr-page-body` takes that record from the index (`chr-index-info`) rather
  than walking the same text a second time. The names §6.4 generates for a
  file are made in the same step, where its declarations are already in hand
  (`chr-index-schema`), so its text is still read twice and no more.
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
  the case it exists for, and the task that asks is T06's (a schema import's
  candidates). A caller that wants a file's declared name, mismatch and all,
  asks `chr-index-module`: that is the path's answer, and not the name's.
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
  ;; names, each with the paths that can be its file, in path order, and the
  ;; names §6.4 generates for each file that reads.
  (define-record-type chr-index
    (fields paths by-path by-module schemas)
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

  ;; The names §6.4 generates for the file at path (code-explorer chr-schema),
  ;; none when the run has no such file or the file does not read: a file the
  ;; reader gave up on declares nothing, so it generates no name.
  (define (chr-index-schema index path)
    (hashtable-lookup (chr-index-schemas index) path))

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

  ;; The `.chr` files among paths, read from root: one read per file (Note
  ;; [The index holds the run's list and nothing else]).
  (define (build-chr-index root paths)
    (let* ([chr-paths (list-sort string<? (filter chr-path? paths))]
           [by-path (make-hashtable string-hash string=?)]
           [by-module (make-hashtable string-hash string=?)]
           [schemas (make-hashtable string-hash string=?)])
      (for-each
       (lambda (path)
         (let ([info (file-info root path)])
           (hashtable-set! by-path path info)
           (let ([module (cr:chr_info-module info)])
             ;; A file declares its own name: the table holds the files whose
             ;; name and declaration agree, as §6.3's steps require.
             (when (and module (string=? (base-name path) (file-name module)))
               (add-module! by-module module path))
             ;; §6.4's names, made here from the declarations this read
             ;; already gave: a file with no module is one the reader gave up
             ;; on, and it has none (chr-decl).
             (when module
               (hashtable-set! schemas path
                               (module-schema (cr:chr_info-declarations info)))))))
       chr-paths)
      (make-chr-index chr-paths by-path by-module schemas)))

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
  ;; the file does not declare (§4.4, D32, T05's names come next).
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
  ;; (§6.3, Note [The three steps of §6.3]).
  (define-record-type placed
    (fields path guess)
    (sealed #t))

  ;; The file module names from path, none when the run has none.
  (define (find-module path name index)
    (let ([own (find-in (join (dir-of path) (file-name name)) name index)])
      (if own
          (some (make-placed own none))
          (let ([shared (find-in (join "chr" (file-name name)) name index)])
            (if shared
                (some (make-placed shared none))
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
    (let ([dir (dir-of path)])
      (let loop ([rest (chr-index-paths index)] [best none])
        (cond
          [(null? rest)
           (if best
               (some (make-placed best
                                  (some (cr:make-guess_third_step
                                         (length (chr-index-modules-of index name))))))
               none)]
          [else
           (let ([candidate (car rest)])
             (if (and (string=? (base-name candidate) (file-name name))
                      (some? (find-in candidate name index))
                      (or (not best) (closer? dir candidate best)))
                 (loop (cdr rest) (some candidate))
                 (loop (cdr rest) best)))]))))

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

  ;; Is candidate's directory nearer to dir than best's is? The first of two
  ;; that share as much stays the answer (§6.3's third step breaks the tie by
  ;; path order, and the fold reads the paths in that order).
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
                 (cr:site-with-path site (some (placed-path module)))
                 (placed-guess module))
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
                                           (placed-path module) site)])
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
                                         (placed-path module) site)])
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
    (string=? (placed-path one) (placed-path other)))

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
                 [pathed (cr:site-with-path targeted (some (placed-path module)))])
            (cr:site-with-guess pathed (guess-of module several?)))
          site)))

  ;; Why a name's link is a guess, none when it is none (§6.3): two imports of
  ;; different files both providing the name is the name's own trouble, and
  ;; the reason says so rather than the file's; otherwise the file's own
  ;; reason, §6.3's third step. Both can hold — a third-step module imported
  ;; twice by name — and then the name's trouble is the one a reader needs.
  (define (guess-of module several?)
    (if several? (some cr:guess_ambiguous) (placed-guess module)))

  ;;; What the report gets

  ;; What this file gives the unresolved report (spec §4.7, G11): its path,
  ;; the names its lookup placed nowhere, in line order, and whether it leans
  ;; on something whose names nobody here has (chr-leans?). info is the file's
  ;; record as chr-place left it.
  (define (chr-file-gaps path info index)
    (cx:make-file_gaps path (gap-names info) (chr-leans? path info index)))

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
    (starts-with? name "library(")))
