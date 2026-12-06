;;; The index (spec §5.2, §5.4, §10): one interface per Scheme file of the
;;; repo, so that an import is a lookup and a re-export can be followed one
;;; step. Two stages, and one read per file: the first reads each file and
;;; keeps what its header says and the specs of its imports; the second
;;; applies those specs against the interfaces the first stage made, and
;;; finishes the re-exports, with no file read again (G12).
;;;
;;; The index keeps only strings: no token, no read result, and no cache
;;; (D12). The pages read every file again and resolve against it.
(library (code-explorer scheme-index)
  (export
    ;; Building it
    build-index
    ;; Asking it
    index-interface index-env index-top-level-name?
    index-builtin-library? index-judged-library? index-imported-programs
    ;; Adding the names another language's files declare, its schema
    ;; libraries, its programs, and its Notes
    index-add-top-level-names! index-add-schema-modules! index-add-programs!
    index-add-notes!)
  (import (chezscheme) (vhc std) (vhc match)
          (code-explorer text) (code-explorer file-kind)
          (code-explorer scheme-read) (code-explorer scheme-import)
          (code-explorer scheme-resolve) (code-explorer note-lookup)
          (prefix (ychr ground-types cx_page) cx:)
          (prefix (ychr ground-types cx_scheme) cs:)
          (prefix (ychr ground-types cx_chr) cr:))

  ;;; The index

  ;; What the run knows about the repo's Scheme files (spec §5.2, §5.4): an
  ;; interface per path, those interfaces as the resolver's import_env, the
  ;; names any file defines at the top level, the schema libraries of the
  ;; repo's `.chr` files, each under the module it declares (§5.5), the
  ;; programs of its `.chr` groups, each under the program's name (§6.5), and
  ;; the names of the programs its Scheme files import, which is what says which
  ;; of those directories is a program at all. The interfaces are the finished
  ;; ones, the ones the pages resolve against.
  (define-record-type index
    (fields interfaces import-env builtin builtin-lists names schemas programs
            imported-programs)
    (sealed #t))

  ;; The resolver's env of the index: its finished interfaces, the names
  ;; `(chezscheme)` and `(rnrs)` export, which no file of the repo defines
  ;; (§4.7, D30), and every Note of the repo under its title (§7). main
  ;; resolves every page against this one.
  (define (index-env index)
    ;; The env's tables first, one call each: the checker cannot see a
    ;; prefixed accessor inside a prefixed constructor's arguments.
    (let* ([env (index-import-env index)]
           [by-path (cs:import_env-by_path env)]
           [notes (cs:import_env-notes env)]
           [by-name (cs:import_env-by_name env)]
           [file-notes (cs:import_env-file_notes env)]
           [top-level (cs:import_env-top_level_definitions env)])
      (cs:make-import_env by-path
                          (index-builtin index)
                          (index-builtin-lists index)
                          (index-schemas index)
                          notes by-name file-notes top-level
                          (index-programs index))))

  ;; The run's `.chr` half added to the env every page resolves against (§7,
  ;; Note [A citation is a use of a Note] in (ychr ground-types cx_scheme)):
  ;; notes is the path of each `.chr` file of the run and the Notes it defines,
  ;; in path order. The three tables are the env's own, so a page pass that runs
  ;; afterwards sees them, and (code-explorer main) is the caller — the one file
  ;; that has both indexes (§10). This library never asks the chr index
  ;; anything: what it is given has been joined already.
  (define (index-add-notes! index notes)
    (let ([env (index-import-env index)])
      (for-each (lambda (entry)
                  (add-file-notes! env (fst entry) (snd entry)))
                notes)))

  ;; Is library one of the two the report has a list of names for (§4.7,
  ;; D30)? A name of a library the explorer has a list of is no name it cannot
  ;; judge, while a name of a library with neither a file nor a list is. The
  ;; key is the one the two tables are built under, so this and the resolver
  ;; cannot disagree. The report asks index-judged-library?, which is this and
  ;; the run's programs together.
  (define (index-builtin-library? index library)
    (hashtable-contains? (index-builtin-lists index) (builtin-key library)))

  ;; The interface of the file at path, or none when the index has no such
  ;; file: a library with no file in the repo has plain names (§4.7).
  (define (index-interface index path)
    (hashtable-lookup (index-interfaces index) path))

  ;; Does a file of the repo define name at the top level? The unresolved
  ;; report asks it (§4.7, D29), and so will §8's name index. A `.chr` file's
  ;; declarations are in the table too: a definition is a definition, in
  ;; either language (§6.2, and index-add-top-level-names! is where a pass
  ;; that read them puts them).
  (define (index-top-level-name? index name)
    (hashtable-contains? (index-names index) name))

  ;; The names other files of the repo define at the top level, added to the
  ;; table: a `.chr` declaration is one as much as a Scheme define (§6.2), and
  ;; D29's rule asks whether the repo defines a name, not one language's files.
  ;; The table is a set of strings, and a name of the two is one entry.
  (define (index-add-top-level-names! index names)
    (for-each (lambda (name) (hashtable-set! (index-names index) name #t))
              names))

  ;; The run's schema libraries added to the index's table (§5.5, §6.4): one
  ;; per readable `.chr` file, each under the module it declares, so an
  ;; `(ychr ground-types M)` import is one lookup of M. The list arrives in
  ;; path order and is walked backwards, so a module's own list comes out in
  ;; path order too — §6.3's third step breaks a tie by the first of them, and
  ;; a reversed list would pick the other file without a word.
  (define (index-add-schema-modules! index libraries)
    (let ([table (index-schemas index)])
      (for-each
       (lambda (library)
         (let* ([module (cr:schema_module-module library)]
                [old (hashtable-lookup table module)])
           (hashtable-set! table module (cons library (if old old '())))))
       (reverse libraries))))

  ;; The run's programs added to the index's table (§6.5): one per directory of
  ;; a program's name, under that name, in path order — the importing file
  ;; decides which of them it gets (§6.3, Note [A program is a directory] in
  ;; (ychr ground-types cx_chr)). Only the programs an import of the run names
  ;; are kept: a directory nothing imports is no program, and the table would
  ;; otherwise judge a library no build makes (§4.7, D29). The list arrives in
  ;; path order and is walked backwards, so that a list built by consing comes
  ;; out in path order too.
  (define (index-add-programs! index programs imported)
    (let ([table (index-programs index)])
      (for-each
       (lambda (program)
         (let* ([name (cr:program-name program)]
                [old (hashtable-lookup table name)])
           (when (imported-program? imported name)
             (hashtable-set! table name (cons program (if old old '()))))))
       (reverse programs))))

  ;; Is name a program some Scheme file of the run imports?
  (define (imported-program? imported name)
    (some? (memp (lambda (other) (string=? other name)) imported)))

  ;; Is library one the explorer can judge every name of (§4.7)? The report's
  ;; uncounted section asks it: a name of a library the explorer has a list of
  ;; is no name it cannot judge, and so is a name of a program of the run —
  ;; `(ychr generated checker)` exports what `checker/` declares, and a name
  ;; that is none of them is a typo as much as a `.sls` library's. A library
  ;; with neither a file, a list, nor a program is the one it cannot judge.
  (define (index-judged-library? index library)
    (or (index-builtin-library? index library)
        (let ([name (program-name library)])
          (if name (hashtable-contains? (index-programs index) name) #f))))

  ;;; Building it

  ;; The index of the Scheme files among paths, read from root: one read per
  ;; file. A file the reader gives up on is present with no library and no
  ;; exports, not absent (§5.4): the repo has it, and it exports nothing.
  (define (build-index root paths)
    (let* ([files (fold-left (lambda (acc path) (read-file root path acc)) '() paths)]
           [files (reverse files)]
           ;; Stage 1 reads no definition, so its env has none (§13).
           [read-env (import-env-tables (map raw-file-interface files))]
           [finished (map (lambda (file) (finish-interface read-env file)) files)]
           [interfaces (make-hashtable string-hash string=?)]
           ;; The schema libraries the run's own pass adds (F9): an index built
           ;; alone has none, and index-add-schema-modules! fills this table.
           [schemas (make-hashtable string-hash string=?)]
           ;; And the programs are the same: an index built alone has none, and
           ;; index-add-programs! fills this one (§6.5).
           [programs (make-hashtable string-hash string=?)])
      (for-each (lambda (iface)
                  (hashtable-set! interfaces (cs:interface-path iface) iface))
                finished)
      ;; Nothing iterates the env: a page looks one interface up by path, so
      ;; a hashtable's order cannot reach the output (§13).
      (let-values ([(builtin builtin-lists) (builtin-names root)])
        (make-index interfaces (import-env-of finished) builtin builtin-lists
                    (top-level-names finished) schemas programs
                    (imported-program-names files)))))

  ;;; The programs the run's imports name

  ;; The `P` of every `(ychr generated P)` the run's Scheme files import, each
  ;; once, in path order of the file that imports it (spec §6.5). A program
  ;; answers an import, so this is the list a program must be in: the run's
  ;; `.chr` directories are candidates, and one no file imports is no program
  ;; (Note [A program is a directory] in (ychr ground-types cx_chr)).
  (define (imported-program-names files)
    (let loop ([rest files] [done '()])
      (cond
        [(null? rest) (reverse done)]
        [else
         (loop (cdr rest)
               (fold-left (lambda (acc spec)
                            (let ([name (generated-program
                                         (spec-library spec))])
                              (if (and name (not (imported-program? acc name)))
                                  (cons name acc)
                                  acc)))
                          done
                          (raw-file-imports (car rest))))])))

  ;; The library one import spec names, through the sets wrapped around it: a
  ;; `(prefix (ychr generated P) p:)` is an import of P as much as a whole one.
  (define (spec-library spec)
    (match spec
      [(cs:whole library) library]
      [(cs:only_set inner _) (spec-library inner)]
      [(cs:except_set inner _) (spec-library inner)]
      [(cs:prefixed inner _) (spec-library inner)]
      [(cs:renamed inner _) (spec-library inner)]))

  ;; The program `(ychr generated P)` names, or none for any other library: the
  ;; third part after the two the build spells, which is a group's directory
  ;; name (§6.5).
  (define (generated-program library)
    (let ([parts (cs:library_name-parts library)])
      (if (and (= 3 (length parts))
               (string=? (car parts) "ychr")
               (string=? (cadr parts) "generated"))
          (some (car (cdr (cdr parts))))
          none)))

  ;;; The names `(chezscheme)` and `(rnrs)` export

  ;; Where the two lists are, under the root the driver is given, and the
  ;; library each is a list of (spec §4.7, D30).
  (define builtin-files
    (list (pair "chezscheme-names.txt" "chezscheme")
          (pair "rnrs-names.txt" "rnrs")))

  ;; The names of `(chezscheme)` and `(rnrs)` in two tables: each name under
  ;; the library it came from — `(chezscheme)` first, so a name both export
  ;; is its (§4.7, D30) — and each library under a key, its whole list. A name
  ;; an import's set takes away is not one of them: that is the resolver's
  ;; call, with the file's own imports in hand (D34).
  (define (builtin-names root)
    (let ([table (make-hashtable string-hash string=?)]
          [lists (make-hashtable string-hash string=?)])
      (for-each
       (lambda (entry)
         (let* ([library (cs:make-library_name (list (snd entry)))]
                [names (name-list (string-append root "/" data-dir "/"
                                                 (fst entry)))])
           (hashtable-set! lists (builtin-key library) names)
           (for-each (lambda (name)
                       (unless (hashtable-contains? table name)
                         (hashtable-set! table name library)))
                     names)))
       builtin-files)
      (values table lists)))

  ;; A library name as the two tables key it: its parts, joined. Both sides
  ;; of both tables go through here, so a lookup cannot miss by spelling.
  (define (builtin-key library)
    (let loop ([parts (cs:library_name-parts library)] [key ""])
      (cond
        [(null? parts) key]
        [(= 0 (string-length key)) (loop (cdr parts) (car parts))]
        [else (loop (cdr parts) (string-append key "/" (car parts)))])))

  ;; The dir of the two lists, under the root.
  (define data-dir "code-explorer/data")

  ;; The names a list file holds, one per line: its `;` comment line dropped,
  ;; as a blank line is. A file that is not there holds none, so a fixture
  ;; root without the lists still builds an index.
  (define (name-list path)
    (if (file-exists? path)
        (filter (lambda (line)
                  (and (> (string-length line) 0)
                       (not (char=? (string-ref line 0) #\;))))
                (split-lines (read-file->string path)))
        '()))

  ;; The names any of these files defines at the top level, in one table.
  (define (top-level-names interfaces)
    (let ([names (make-hashtable string-hash string=?)])
      (for-each
       (lambda (iface)
         (for-each (lambda (name)
                     (unless (hashtable-contains? names name)
                       (hashtable-set! names name #t)))
                   (cs:interface-definitions iface)))
       interfaces)
      names))

  ;;; Stage 1: one file

  ;; One file as the first stage leaves it: its path, the interface of its
  ;; header, and the specs of its imports, which the second stage applies
  ;; once every interface exists (no token, §13).
  (define-record-type raw-file
    (fields path interface imports)
    (sealed #t))

  ;; path, read, added to the files the index has so far. A file that is no
  ;; Scheme file adds nothing: it has no page with links (spec §3, G10).
  (define (read-file root path acc)
    (let ([text (scheme-text root path)])
      (if text (cons (read->raw-file path (read-scheme text)) acc) acc)))

  ;; The raw file of one read of path. A file the reader gave up on is an
  ;; interface with no library, no exports and no Notes, not none (§5.4): the
  ;; repo has the file, and it exports nothing.
  (define (read->raw-file path result)
    (let ([iface (file-interface path result)])
      (make-raw-file path
                     (if iface iface (cs:make-interface path none '() '() '()))
                     (file-imports result))))

  ;; The text of path when the file is Scheme code (spec §3), or none. The
  ;; extension decides, and only a file with no extension at all costs a
  ;; read to find out, because its shebang is its whole test. A .scm is no
  ;; Scheme file here: no page of it has a link (G10).
  (define (scheme-text root path)
    (cond
      [(or (ends-with? path ".sls") (ends-with? path ".ss"))
       (text-of (file->content (string-append root "/" path)))]
      [(has-extension? path) none]
      [else
       (let ([text (text-of (file->content (string-append root "/" path)))])
         (cond
           [(not text) none]
           [else
            (match (file-kind path text)
              [(cx:scheme_code) (some text)]
              [else none])]))]))

  ;; The text of a file's content, or none for a file that is no text.
  (define (text-of content)
    (match content
      [(cx:text_content text) (some text)]
      [(cx:stub_content _ _) none]))

  ;; Does the last part of path hold a dot? A dot in a directory name is no
  ;; extension (spec §3).
  (define (has-extension? path)
    (let loop ([i (string-length path)])
      (cond
        [(= i 0) #f]
        [(char=? (string-ref path (- i 1)) #\/) #f]
        [(char=? (string-ref path (- i 1)) #\.) #t]
        [else (loop (- i 1))])))

  ;;; Stage 2: the imports and the re-exports

  ;; One file's finished interface (spec §5.4): the names it exports, each a
  ;; re-export followed one step through the names its imports bring in, the
  ;; names it defines, and its Notes, which no import touches (§7). The
  ;; interfaces read-env has are stage 1's, so a chain of re-exports stops at
  ;; the first library that exports the name.
  (define (finish-interface read-env file)
    (let* ([iface (raw-file-interface file)]
           [path (raw-file-path file)]
           [definitions (cs:interface-definitions iface)]
           [imports (apply-imports read-env path (raw-file-imports file))])
      (cs:make-interface path
                         (cs:interface-library iface)
                         (map (lambda (export)
                                (cond
                                  [(defined-in? definitions (cs:export-name export)) export]
                                  [else (followed-export read-env path imports export)]))
                              (cs:interface-exports iface))
                         definitions
                         (cs:interface-notes iface))))

  ;; Does a file define name at the top level?
  (define (defined-in? definitions name)
    (some? (memp (lambda (d) (string=? d name)) definitions)))

  ;; The export a re-export goes to, or the export list's own when none of
  ;; the file's imports brings the name in (§5.4).
  (define (followed-export read-env path imports export)
    (let ([found (imported-definition read-env path imports (cs:export-name export))])
      (if found found export))))
