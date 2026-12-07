;;; The run's `.chr` files, indexed by path and by declared module name (spec
;;; §6.3): the one lookup that turns a `use_module(M)` into the file `M.chr`
;;; names, and a type name no declaration of its own file settles into a link
;;; to the module that has it. Data of the page pass, holding no page: a
;;; declaration is a thing the language has, whether or not anything draws it
;;; (§10).
;;;
;;; No step of §6.3 opens a `.chr` file on disk: each is a lookup in the
;;; tables the run's file list builds (Note [The index holds the run's list]).
;;; One table is keyed by path, which is what a step looks a candidate up with
;;; and what the third step folds over; the other is keyed by the module name
;;; a file declares, which answers one question of its own and supplies no
;;; candidate (Note [A module's file and a module's name]).
;;;
;;; The same build makes each module's schema library — the names §6.4 gives
;;; it and the constructors' own names after them (D44), with the anchor and
;;; the words a page shows (§5.5, code-explorer chr-schema) — the run's
;;; programs, each a directory of `.chr` files (§6.5, code-explorer
;;; chr-program), answers which of a module's files a Scheme file's import
;;; lands on (Note [The three steps of §6.3]), and reads YCHR's built-in lists
;;; for §6.3's miss rule.
(library (code-explorer chr-index)
  (export
    ;; Building it
    build-chr-index
    ;; Asking it
    chr-index-paths chr-index-info chr-index-module chr-index-modules-of
    chr-index-names chr-index-builtins
    ;; What §6.3 places, what the report gets, and what the references pages get
    chr-place chr-file-gaps chr-file-uses chr-file-entries
    ;; The declaration another file's anchor names: the owner §4.6's constructor
    ;; and field words name (code-explorer chr-markup)
    chr-index-declaration-at
    ;; The `.chr` half of §7's Notes, for the run's one table of them
    chr-index-notes
    ;; Whether a site is a body name the language has, and so no gap: the page
    ;; asks it too, so that the page and the report agree
    builtin-body-name?
    ;; Which rows those entries are: the rule a page asks, so it links a name only
    ;; to a row §8 lists
    entry-kind-of
    ;; What a Scheme file's schema import gets (§5.5), and what a program import
    ;; gets (§6.5)
    chr-schema-modules chr-schema-file chr-placed-path chr-placed-guess
    chr-programs)
  (import (chezscheme) (vhc std) (vhc match)
          (code-explorer text) (code-explorer chr-read) (code-explorer chr-decl)
          (code-explorer chr-schema) (code-explorer chr-program)
          (code-explorer chr-builtins)
          (code-explorer note-lookup) (code-explorer anchor)
          (prefix (ychr ground-types cx_page) cx:)
          (prefix (ychr ground-types cx_chr) cr:)
          (prefix (ychr ground-types cx_scheme) cs:))

  #| Note [The index holds the run's list]

  §6.3's three steps are a table lookup each: the using file's own directory,
  the repo's `chr/`, then a fold over every other file that declares the
  name. So the `.chr` tables are built from the run's file list and from
  nothing else — no `file-exists?`, no `directory-list`, no candidate path
  built in order to test it — and a `.chr` file on disk that the list does not
  name is no module's file at all.

  One thing the build does read from the disk: YCHR's three built-in lists,
  by path, under the root the driver is given (code-explorer chr-builtins).
  They are names of the language, no `.chr` file's. (code-explorer
  scheme-index) reads `(chezscheme)`'s and `(rnrs)`'s the same way, from
  `code-explorer/data/` under the same root.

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
  in (ychr ground-types cx_chr)). So its text is still read twice and no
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
  whether it is there (Note [The index holds the run's list]).
  |#

  ;;; The index

  ;; The run's `.chr` files (Note [A module's file and a module's name]): the
  ;; paths in path order, the record of the file at each path, the module names,
  ;; each with the paths that can be its file, in path order, one schema library
  ;; per file that is its module's (Note [A schema in a Scheme page] in (ychr
  ;; ground-types cx_chr)), and the run's programs, each under the name the
  ;; build gives it (§6.5, Note [A program is a directory] in (ychr ground-types
  ;; cx_chr)). The built-in names a body term may be are the last field (§6.3's
  ;; miss rule, Note [Why the lists are a copy] in (code-explorer
  ;; chr-builtins)).
  (define-record-type chr-index
    (fields paths by-path by-module schema-modules programs builtins)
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
  ;; in (ychr ground-types cx_chr)). The same list every time, and what the run
  ;; hands the Scheme index next (code-explorer main).
  (define (chr-schema-modules index)
    (chr-index-schema-modules index))

  ;; The program candidates of the run, in path order: one per directory of its
  ;; `.chr` files, under the name the build gives it (§6.5). A directory of one
  ;; name and a directory of another are one list, and the table the Scheme
  ;; index builds keys them; `main` keeps the candidates the run's Scheme files
  ;; import, and hands that table over the same way it hands the schema
  ;; libraries (code-explorer main).
  (define (chr-programs index)
    (chr-index-programs index))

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

  ;; Every Note the run's `.chr` files define, in path order and then file
  ;; order (§7): the path of each file and the Notes it defines, as the records
  ;; (code-explorer scheme-index)'s table holds — each with the module its file
  ;; declares, which is what a `.chr` Note's tooltip names (§4.6, G5).
  ;; (code-explorer main) is what joins the two halves' lists and hands them the
  ;; page passes, since it is the one file that imports both (§10, Note [A
  ;; citation is a use of a Note] in (ychr ground-types cx_scheme)). A file with
  ;; no Note is in the list with
  ;; none: its path is a file of the run all the same, and a citation's `in
  ;; name.chr` may name it.
  (define (chr-index-notes index)
    (map (lambda (path)
           (let ([info (chr-index-info index path)])
             (pair path
                   (if info
                       (let loop ([rest (cr:chr_info-declarations info)]
                                  [found '()])
                         (cond
                           [(null? rest) (reverse found)]
                           [else
                            (let ([decl (car rest)])
                              (loop (cdr rest)
                                    (if (cr:dk_note? (cr:declaration-kind decl))
                                        (cons (cs:make-note_ref
                                               (cr:declaration-name decl) path
                                               (note-anchor decl)
                                               (cr:chr_info-module info))
                                              found)
                                        found)))]))
                       '()))))
         (chr-index-paths index)))

  ;;; Building it

  ;; The `.chr` files among paths, read from root: one read per file, and the
  ;; modules' libraries once every file is read (Note [The index holds the
  ;; run's list]). The built-in names come from the same root, read once for
  ;; the whole run (§6.3's miss rule, Note [Why the lists are a copy] in
  ;; (code-explorer chr-builtins)).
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
      ;; known from its own read. The programs are the same pass's, since a
      ;; program's names are its modules' declarations (code-explorer
      ;; chr-program).
      (make-chr-index chr-paths by-path by-module
                      (schema-modules-of chr-paths by-path)
                      (build-programs chr-paths by-path)
                      (build-builtins root))))

  ;; One schema library per readable `.chr` file of the run, in path order: a
  ;; file's names stay with the file, since two files may spell one module and
  ;; a name must not leave the page that holds its anchor (Note [A schema in a
  ;; Scheme page] in (ychr ground-types cx_chr)).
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
      [(cx:stub_content _ _) (cr:make-chr_info none '() '() '() '() '())]))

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
      [(cr:dk_export) #f]
      [(cr:dk_note) #f]))

  ;;; §6.3's lookup

  ;; The file a module's name names, and why it is a guess when it is one
  ;; (§6.3, Note [The three steps of §6.3]). A Scheme file's schema import
  ;; gets one too (chr-schema-file), so the two readers of §6.3 here share the
  ;; record that carries its answer.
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
  ;; for the tooltip to say (Note [The three steps of §6.3]). The step itself is
  ;; (code-explorer note-lookup)'s `step-three`, since a citation asks it too,
  ;; and the note writes the tie-break once.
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

  ;;; Paths

  ;; The file a module called name has (§6.3): `M.chr`. `dir-of` and `join` are
  ;; (code-explorer note-lookup)'s, which holds the other two path pieces:
  ;; one copy of them for the three files that need them.
  (define (file-name name)
    (string-append name ".chr"))

  ;;; The file a Scheme file's schema import lands on

  ;; §6.3's last paragraph, for a Scheme file (§5.5, §6.4), in the shape an
  ;; import's entry takes: the rule is (code-explorer note-lookup)'s
  ;; `schema-file-of`, since a citation of `(ychr ground-types M)`'s Note asks
  ;; it too, and this adds only the record the resolver reads.
  (define (chr-schema-file importer candidates)
    (let-values ([(path guess) (schema-file-of importer candidates)])
      (if path (some (make-chr-placed path guess)) none)))

  ;;; What §6.3 places

  ;; info with every name site placed (spec §6.3): a `use_module`'s module
  ;; name to the file it names, and a name its own file's declarations left
  ;; unplaced to a declaration of a module the file uses. The sites are walked
  ;; once, and each import is looked up once for the file (Note [One lookup per
  ;; import]).
  (define (chr-place path info index env)
    (let* ([imports (cr:chr_info-imports info)]
           [hits (import-hits path imports index)]
           [notes (own-notes path info)])
      (cr:chr_info-with-sites
       info
       (map (lambda (site)
              (place-across-files path site hits imports index env notes))
            (cr:chr_info-sites info)))))

  ;; The Notes this file defines, in file order, as §7's lookup wants them (§7,
  ;; Note [A citation is a use of a Note] in (ychr ground-types cx_scheme)): the
  ;; same records the index keeps, off the file's own declarations — path is the
  ;; file's, and the module it declares is the one `chr-index-notes` gives.
  (define (own-notes path info)
    (let loop ([rest (cr:chr_info-declarations info)] [found '()])
      (cond
        [(null? rest) (reverse found)]
        [else
         (let ([decl (car rest)])
           (loop (cdr rest)
                 (if (cr:dk_note? (cr:declaration-kind decl))
                     (cons (cs:make-note_ref (cr:declaration-name decl) path
                                             (note-anchor decl)
                                             (cr:chr_info-module info))
                           found)
                     found)))])))

  ;; The anchor a Note's declaration minted: a Note is always anchored, since a
  ;; title with no anchor is no definition (cx_chr's `definition`), so a none
  ;; here is a bug and the run stops.
  (define (note-anchor decl)
    (let ([anchor (cr:declaration-anchor decl)])
      (if anchor
          anchor
          (error 'note-anchor "a Note's declaration has no anchor" decl))))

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
  ;; (chr-decl's own place-site is the other half: the file's declarations). A
  ;; Note is this file's and settled too; a citation is §7's fourth lookup,
  ;; which is the run's and not this file's (Note [A citation is a use of a
  ;; Note] in (ychr ground-types cx_scheme)).
  (define (place-across-files path site hits imports index env notes)
    (match (cr:site-kind site)
      [(cr:module_site) (place-module site hits)]
      [(cr:unplaced_site)
       (if (import-entry-site? site imports)
           (place-entry site hits index)
           (place-use site hits index))]
      [(cr:host_site) (place-host site env)]
      [(cr:def_site) site]
      [(cr:use_site) site]
      [(cr:note_site) site]
      [(cr:citation_site) (place-citation path notes site env)]))

  ;; A `host:` call's procedure (§6.3): a guess link to the repo's one top-level
  ;; Scheme definition of that name, at the anchor `def-anchor` writes for the
  ;; definition's place in its file. Several definitions or none is no link: the
  ;; site stays as the walk minted it, and the page and the report say so (§4.7).
  (define (place-host site env)
    (let ([found (one-top-level-definition env (cr:site-name site))])
      (if found
          (let* ([linked (cr:site-with-anchor
                          site
                          (some (def-anchor (cr:site-name site)
                                            (cs:top_level-n found))))]
                 [pathed (cr:site-with-path linked
                                            (some (cs:top_level-path found)))])
            (cr:site-with-guess pathed (some cr:guess_one_top_level)))
          site)))

  ;; The repo's one top-level Scheme definition of name, or none when the repo
  ;; has none or several (§6.3).
  (define (one-top-level-definition env name)
    (let ([found (hashtable-lookup (cs:import_env-top_level_definitions env) name)])
      (if (and found (null? (cdr found)))
          (some (car found))
          none)))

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

  ;; A citation placed (§7): the Note it names, when the run has one Note of that
  ;; title where the citation's words point — as a link, whose file, anchor and
  ;; guess are the lookup's — and otherwise the site as it stands, which the
  ;; page draws as plain text and the report's third list holds (D47). notes are
  ;; this file's own Notes, which a citation that names no target asks first.
  (define (place-citation path notes site env)
    (let ([found (cite-note env path notes (cr:site-name site)
                            (cr:site-target_text site))])
      (if found
          (let ([anchored (cr:site-with-anchor site
                                               (some (cited_note-anchor found)))])
            (cr:site-with-path
             (cr:site-with-guess anchored
                                 (if (cited_note-guess found)
                                     (some cr:guess_note_elsewhere)
                                     none))
             (some (cited_note-path found))))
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
  ;; carries a list (§6.2: only the listed entries come in). The site is one of
  ;; this import's entries when it was placed by `place-entry`; otherwise it is
  ;; a name this file's declarations left, and the rows it waits on say which
  ;; rule reads it: a body name's pairs, in their order and with their strictness
  ;; (chr-decl's `find-body-declaration`, the one copy of the rule), or a type
  ;; name's (Note [A body's names] in (code-explorer chr-decl)).
  ;;
  ;; A body name asks its rows in turn, and the import's question is part of
  ;; the answer to each: a function of the name this import may not carry is no
  ;; answer, and the constructor row is still asked (D45). A row with one
  ;; declaration has no second, so there its answer stands or falls alone.
  (define (find-target index import path site)
    (let ([info (chr-index-info index path)]
          [kind (cr:site-target site)])
      (cond
        [(not info) none]
        [(not kind) none]
        [else
         (let ([decls (cr:chr_info-declarations info)]
               [name (cr:site-name site)]
               [arity (cr:site-arity site)])
           (cond
             [(entry-at? site (cr:chr_import-entries import))
              (admitted-declaration
               import (find-target-declaration decls kind name arity))]
             [(body-site? site)
              (find-body-declaration
               decls site (lambda (decl) (admitted? import decl)))]
             [else
              (admitted-declaration
               import (find-declaration decls kind name arity))]))])))

  ;; Is decl one this import admits: exported, and listed by its list when it
  ;; carries one (§6.2)?
  (define (admitted? import decl)
    (and (cr:declaration-exported decl) (listed-by? import decl)))

  ;; decl if this import admits it, or none: one row's answer, which no other
  ;; row's declaration may stand in for.
  (define (admitted-declaration import decl)
    (if decl
        (if (admitted? import decl) (some decl) none)
        none))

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

  ;; The declaration of the file at path whose anchor is this one, or none. A
  ;; site says the row it lands on and the anchor but not the row's owner (§6.4),
  ;; so the owner §4.6's words name is read from the target file's own record,
  ;; where the anchor is one its own walk minted. A miss is a path the run's list
  ;; has not, or an anchor no declaration wrote.
  (define (chr-index-declaration-at index path anchor)
    (let ([info (chr-index-info index path)])
      (if info
          (find (lambda (decl)
                  (let ([own (cr:declaration-anchor decl)])
                    (and own (string=? own anchor))))
                (cr:chr_info-declarations info))
          none)))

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
  ;; other file, its anchor, the row it lands on and no row left to ask, and
  ;; why the run guessed when it did. A declaration with no anchor is no link:
  ;; a page has nowhere to send it (§4.7).
  (define (linked-site site decl module several?)
    (let ([anchor (cr:declaration-anchor decl)])
      (if anchor
          (let* ([linked (cr:site-with-kind site cr:use_site)]
                 [anchored (cr:site-with-anchor linked (some anchor))]
                 [targeted (cr:site-with-target anchored
                                                (some (cr:declaration-kind decl)))]
                 [asked (cr:site-with-fallback targeted none)]
                 [pathed (cr:site-with-path asked (some (chr-placed-path module)))])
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
  ;; something whose names nobody here has (chr-leans?), the citations that
  ;; found no Note, and the `host:` calls that found no Scheme definition —
  ;; both of the last two apart from the names, since the report counts every
  ;; one of them (§7, §6.3's last bullet). info is the file's record as
  ;; chr-place left it.
  (define (chr-file-gaps path info index)
    (cx:make-file_gaps path (gap-names info index) (chr-leans? path info index)
                       (citation-misses info) (host-gaps info)))

  ;; The `host:` calls this file makes that the lookup placed nowhere, in line
  ;; order (§6.3's last bullet): a placed one carries its anchor, and the page
  ;; draws the link instead. Its line is the procedure name's.
  (define (host-gaps info)
    (let loop ([rest (cr:chr_info-sites info)] [found '()])
      (cond
        [(null? rest) (reverse found)]
        [else
         (let ([site (car rest)])
           (loop (cdr rest)
                 (if (and (cr:host_site? (cr:site-kind site))
                          (not (cr:site-anchor site)))
                     (cons (cx:make-unresolved_name (cr:site-name site)
                                                    (cr:site-line site))
                           found)
                     found)))])))

  ;; The citations this file writes that found no Note, in line order (§7, D47):
  ;; the report's third list, which the total does not count. A citation's site
  ;; carries an anchor when §7's lookup found one, so a site of the kind with
  ;; none is the miss. Its line is the comment's, like the use's.
  (define (citation-misses info)
    (let loop ([rest (cr:chr_info-sites info)] [found '()])
      (cond
        [(null? rest) (reverse found)]
        [else
         (let ([site (car rest)])
           (loop (cdr rest)
                 (if (and (cr:citation_site? (cr:site-kind site))
                          (not (cr:site-anchor site)))
                     (cons (cx:make-unresolved_name (cr:site-name site)
                                                    (cr:site-line site))
                           found)
                     found)))])))

  ;; The names a `.chr` file leaves unresolved: its unplaced sites, but for
  ;; the entries of its imports and for a body name the language has (§6.3's
  ;; miss rule). An entry names another module's declaration, and one the lookup
  ;; finds nothing for stays plain text (§4.7); a type name nothing places is a
  ;; gap, like a Scheme file's.
  (define (gap-names info index)
    (let ([imports (cr:chr_info-imports info)])
      (let loop ([rest (cr:chr_info-sites info)] [done '()])
        (cond
          [(null? rest) (reverse done)]
          [else
           (let ([site (car rest)])
             (if (and (cr:unplaced_site? (cr:site-kind site))
                      (not (import-entry-site? site imports))
                      (not (builtin-body-name? site imports index)))
                 (loop (cdr rest)
                       (cons (cx:make-unresolved_name (cr:site-name site)
                                                      (cr:site-line site))
                             done))
                 (loop (cdr rest) done)))]))))

  ;; Is this site a body name the language has (§6.3's miss rule): a name the
  ;; file's own two rows left, which a reserved name, the prelude, or a library
  ;; one of the imports names answers. The page asks this of the same site and
  ;; calls this, so the two cannot disagree (Note [The page and the report agree
  ;; on what is no gap] in (code-explorer chr-markup)).
  (define (builtin-body-name? site imports index)
    (and (body-site? site)
         (builtin? (chr-index-builtins index) imports
                   (cr:site-name site) (cr:site-arity site))))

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
      [(cr:dk_export) none]
      [(cr:dk_note) (some cx:rk_note)]))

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
  ;; no use either (§4.4). A `host:` call is a use of the definition it links to,
  ;; as a citation is a use of its Note (§7).
  (define (site->use path site line text)
    (match (cr:site-kind site)
      [(cr:def_site) none]
      [(cr:use_site) (site-use path site line text)]
      [(cr:host_site) (site-use path site line text)]
      [(cr:citation_site) (site-use path site line text)]
      [(cr:note_site) none]
      [(cr:unplaced_site) none]
      [(cr:module_site) none]))

  ;; A site that links to a declaration of another file or of this one, as the
  ;; references pages' record: a citation is a use of the Note it names (§7),
  ;; and its line is the comment's (chr-file-uses gave it the words of that
  ;; line).
  (define (site-use path site line text)
    (let ([anchor (cr:site-anchor site)] [target (cr:site-path site)])
      (if anchor
          (some (cx:make-use (if target target path) anchor line text
                             (some? (cr:site-guess site))))
          none))))
