;;; §7's four lookups, and the two questions they are made of: which file a
;;; library or a file name means (spec §5.4, D17, §6.3), and which Note of a
;;; title that file holds (spec §7).
;;;
;;; They are one library because the halves meet here. A `.chr` citation names a
;;; Scheme file's Note and a Scheme citation names a `.chr` file's, and neither
;;; half's index may import the other (§10) — (code-explorer scheme-index) and
;;; (code-explorer chr-index) are kept apart on purpose. This file imports
;;; neither: it reads the run's environment, which is the one set of tables both
;;; halves' page passes are given, and that environment is the record an import
;;; is resolved in (cx_scheme's `import_env`).
;;;
;;; D17's walk up the directories is here rather than in (code-explorer
;;; scheme-import) because that library imports the chr index, and the chr index
;;; is one of this file's callers; scheme-import asks this file for the walk
;;; (library-interface), for the module a schema library names, and for the last
;;; component of a path. What a comment's words are is (code-explorer
;;; note-text)'s and not this file's: it sees the text, this sees the run.
;;;
;;; See Note [A citation is a use of a Note] in (ychr ground-types cx_scheme),
;;; which argues the rules the `cite-` functions apply.
(library (code-explorer note-lookup)
  (export
    ;; Which file a library means (§5.4, D17), the module a schema library
    ;; names (§5.5, §6.4), the directory a program is (§6.5), the file §6.3
    ;; picks for either, and that rule's third step, which the two indexes ask
    ;; beside a citation's file name
    library-interface schema-module-name program-name schema-file-of
    program-dir-of step-three
    ;; Which Note a title means (§7)
    cite-note cited_note-path cited_note-anchor cited_note-library
    cited_note-module cited_note-guess path-library
    ;; A library's name as a page writes it
    library->string
    ;; A path's pieces: the last component, which every `in name.sls` reads by,
    ;; and the two ways §6.3 and §6.5 put a path together
    base-name dir-of join
    ;; One file's Notes added to an env, which is how the run's whole table is
    ;; built (§7)
    add-file-notes!)
  (import (chezscheme) (vhc std) (vhc match)
          (code-explorer text) (code-explorer note-text)
          (prefix (ychr ground-types cx_scheme) cs:)
          (prefix (ychr ground-types cx_chr) cr:))

  ;;; Which file a name means

  ;; The file a library name names: its parts, joined, and `.sls` (§5.2). A
  ;; library's file is its name's path, which is why the index keeps paths and
  ;; two files claiming one name cannot tie (§5.5).
  (define (library-file library)
    (string-append (join-parts (cs:library_name-parts library)) ".sls"))

  ;; The parts of a path, joined with "/".
  (define (join-parts parts)
    (fold-left (lambda (acc part)
                 (if (string=? acc "") part (string-append acc "/" part)))
               ""
               parts))

  ;; The interface of the file at path, or none when the index has no such
  ;; file (§5.4). A path is a whole path from the repo root, so this is the one
  ;; lookup that needs no parent-directory walk: a citation of a Note asks it of
  ;; the file the Note is in (§7), since the Note's file is a fact the note
  ;; carries and not a name to find.
  (define (path-interface env path)
    (hashtable-lookup (cs:import_env-by_path env) path))

  ;; The interface of the file at rel, looked up from path's directory up to the
  ;; repo root, nearest first (D17). none when no directory on the way holds
  ;; it.
  (define (interface-at env path rel)
    (let loop ([dirs (parent-dirs path)])
      (cond
        [(null? dirs) none]
        [else
         (let ([iface (hashtable-lookup (cs:import_env-by_path env)
                                        (under (car dirs) rel))])
           (if (some? iface) iface (loop (cdr dirs))))])))

  ;; rel under dir: "vhc/std.sls" under "x" is "x/vhc/std.sls", and under the
  ;; repo root, which is "", it is what it is.
  (define (under dir rel)
    (if (string=? dir "") rel (string-append dir "/" rel)))

  ;; The directories of path, nearest first, the repo root last as "":
  ;; "x/vhc/std.sls" gives ("x/vhc" "x" "").
  (define (parent-dirs path)
    (let ([len (string-length path)])
      (let loop ([i len] [dirs '()])
        (cond
          [(= i 0) (reverse (cons "" dirs))]
          [(char=? (string-ref path (- i 1)) #\/)
           (loop (- i 1) (cons (substring path 0 (- i 1)) dirs))]
          [else (loop (- i 1) dirs)]))))

  ;; The directory part of path: what stands before its last slash, "" for a
  ;; file at the root.
  (define (dir-of path)
    (let loop ([i (- (string-length path) 1)])
      (cond
        [(< i 0) ""]
        [(char=? (string-ref path i) #\/) (substring path 0 i)]
        [else (loop (- i 1))])))

  ;; dir and name joined by the one slash between them: a file at the root has
  ;; no dir, and no path of the run starts with a slash.
  (define (join dir name)
    (if (string=? dir "") name (string-append dir "/" name)))

  ;; The last component of path: a file's own name, the key §6.3's steps and
  ;; §7's `in name.sls` read it by.
  (define (base-name path)
    (let loop ([i (- (string-length path) 1)])
      (cond
        [(< i 0) path]
        [(char=? (string-ref path i) #\/)
         (substring path (+ i 1) (string-length path))]
        [else (loop (- i 1))])))

  ;; The interface of a library that env has (§5.4), found the way a file name
  ;; is: none when no directory on the way holds its file, and then the library
  ;; has no file in the repo and its names are plain (§4.7).
  (define (library-interface env path library)
    (interface-at env path (library-file library)))

  ;; A library name as a page writes it (§4.6, G5): its parts, one space
  ;; between them, in parentheses — `(vhc backend lower)`. A page's tooltip says
  ;; the library a Note is in, and both languages' pages say it the same way.
  (define (library->string library)
    (call-with-string-output-port
     (lambda (port)
       (put-string port "(")
       (let loop ([parts (cs:library_name-parts library)] [first? #t])
         (unless (null? parts)
           (unless first? (put-string port " "))
           (put-string port (car parts))
           (loop (cdr parts) #f)))
       (put-string port ")"))))

  ;; entry consed onto what table holds under key, or the one entry for a key it
  ;; had not: a title's list only asks whether it holds one value or several
  ;; (§7), and a name's is sorted before it is read, so no order is kept.
  (define (add-named! table key entry)
    (let ([old (hashtable-lookup table key)])
      (hashtable-set! table key (cons entry (if old old '())))))

  ;; One file's Notes added to env's three tables (§7, decision 1 of T07): the
  ;; file under its own name, which §6.3's steps and an `in name.chr` read it by,
  ;; whether it has a Note or not; the Notes it has, under its path; and each of
  ;; them under its title, which `repo-note` reads it by. The tables are the
  ;; env's own, so a page pass that runs afterwards sees them — (code-explorer
  ;; main) is the caller, since it is the one file with both indexes (§10).
  (define (add-file-notes! env path notes)
    (add-named! (cs:import_env-by_name env) (base-name path) path)
    (when (pair? notes)
      (hashtable-set! (cs:import_env-file_notes env) path notes)
      (for-each (lambda (note)
                  (add-named! (cs:import_env-notes env)
                              (cs:note_ref-title note) note))
                notes)))

  ;;; §7's lookups

  ;; The Note a citation links to (§7): the file it is in, its anchor, the place
  ;; its tooltip names — the library its file declares, or, for a `.chr` file,
  ;; which declares a module, that module's name (§4.6, G5) — and why the link
  ;; is a guess, none for a lookup that stayed in the file the citation names.
  (define-record-type cited_note
    (fields path anchor library module guess)
    (sealed #t))

  ;; The Note of a title among a file's Notes, or none (§7): exactly one settles
  ;; it, since two of one title are two entries and a citation cannot say which.
  (define (note-ref-of title notes)
    (let ([found (filter (lambda (note) (string=? (cs:note_ref-title note) title))
                         notes)])
      (if (and (pair? found) (null? (cdr found))) (some (car found)) none)))

  ;; The Notes the file at path has, in file order, and none for a file of the
  ;; run with none (§7).
  (define (file-notes env path)
    (let ([notes (hashtable-lookup (cs:import_env-file_notes env) path)])
      (if notes notes '())))

  ;; The library the file at path declares, or none for a program and for a
  ;; `.chr` file (§5.2, §7): a `.chr` file's name is its module's, and its page's
  ;; tooltip says that instead (code-explorer chr-markup).
  (define (path-library env path)
    (let ([iface (path-interface env path)])
      (if iface (cs:interface-library iface) none)))

  ;; The paths of the run whose own name is name, and none for a name no file
  ;; has (§7). The table holds every path of the run, a `.chr` file's as well as
  ;; a Scheme one's, since `by_name` is what fills it (code-explorer main).
  (define (paths-named env name)
    (let ([found (hashtable-lookup (cs:import_env-by_name env) name)])
      (if found found '())))

  ;; Is path one of the run's files? The table of file names is the run's file
  ;; list, in both languages (§7).
  (define (run-file? env path)
    (let ([paths (paths-named env (base-name path))])
      (some? (memp (lambda (other) (string=? other path)) paths))))

  ;; The one file of the repo whose name is name, or none (§6.3's third step,
  ;; §7): two files of one name are no answer, as two Notes of one title are
  ;; none, since the resolver cannot say which the writer meant.
  (define (repo-file env name)
    (let ([paths (hashtable-lookup (cs:import_env-by_name env) name)])
      (if (and paths (null? (cdr paths)))
          (path-interface env (car paths))
          none)))

  ;; The Note a file's interface holds under a title, as the one a citation
  ;; links to, or none (§7): a file may define a title twice, and then a
  ;; citation of it is no link, which the third list says.
  (define (cite-in-file title iface guess)
    (if iface
        (let ([note (note-ref-of title (cs:interface-notes iface))])
          (if note
              (some (make-cited_note (cs:interface-path iface)
                                     (cs:note_ref-anchor note)
                                     (cs:interface-library iface) none guess))
              none))
        none))

  ;; The one Note of the repo whose title is title, as a guess (§7, D32), or
  ;; none: a title two files hold is no link, since the resolver cannot say
  ;; which one the writer meant.
  (define (repo-note env title)
    (let ([notes (hashtable-lookup (cs:import_env-notes env) title)])
      (cond
        [(not notes) none]
        [(pair? (cdr notes)) none]
        [else
         (let ([note (car notes)])
           (some (make-cited_note (cs:note_ref-path note) (cs:note_ref-anchor note)
                                  (path-library env (cs:note_ref-path note))
                                  (cs:note_ref-module note)
                                  (some cs:note_guess_elsewhere))))])))

  ;; The module a schema library names, or none for a library that is none
  ;; (§5.5): the last part of `(ychr ground-types M)`.
  (define (schema-module-name library)
    (let ([parts (cs:library_name-parts library)])
      (if (and (= 3 (length parts))
               (string=? (car parts) "ychr")
               (string=? (car (cdr parts)) "ground-types"))
          (some (car (cdr (cdr parts))))
          none)))

  ;; The program a generated library names, or none for a library that is none
  ;; (§6.5): the last part of `(ychr generated P)`. `(ychr generated)` alone
  ;; names no program, as `(ychr ground-types)` names no module.
  (define (program-name library)
    (let ([parts (cs:library_name-parts library)])
      (if (and (= 3 (length parts))
               (string=? (car parts) "ychr")
               (string=? (car (cdr parts)) "generated"))
          (some (car (cdr (cdr parts))))
          none)))

  ;; The index of the first `/` in str at or after start, or none.
  (define (search-slash str start len)
    (let loop ([i start])
      (cond
        [(>= i len) none]
        [(char=? (string-ref str i) #\/) (some i)]
        [else (loop (+ i 1))])))

  ;; The directories of dir, in order: none for "", and the parts a `/` stands
  ;; between.
  (define (dirs-of dir)
    (let loop ([start 0] [done '()])
      (let ([slash (search-slash dir start (string-length dir))])
        (if slash
            (loop (+ slash 1) (cons (substring dir start slash) done))
            (reverse (if (< start (string-length dir))
                         (cons (substring dir start (string-length dir)) done)
                         done))))))

  ;; The directory path is in, "" for a file at the repo root.
  (define (own-dir path)
    (car (parent-dirs path)))

  ;; How many leading directories two directories share: 2 for `a/b/c` and
  ;; `a/b/d`, 0 for `checker` and `spikes/h5-unify`. What §6.3's third step
  ;; compares.
  (define (shared-dirs one other)
    (let loop ([as (dirs-of one)] [bs (dirs-of other)] [n 0])
      (cond
        [(or (null? as) (null? bs)) n]
        [(string=? (car as) (car bs)) (loop (cdr as) (cdr bs) (+ n 1))]
        [else n])))

  ;; The file of paths whose directory shares the longest prefix with dir, the
  ;; first in path order when two share as much: paths is in path order, and the
  ;; fold keeps the earlier of two that share as much (`>` and not `>=`).
  (define (closest-dir dir paths)
    (fold-left (lambda (best candidate)
                 (if (> (shared-dirs dir (own-dir candidate))
                        (shared-dirs dir (own-dir best)))
                     candidate
                     best))
               (car paths)
               (cdr paths)))

  ;; The nearest of candidates to dir, none when there are none: §6.3's third
  ;; step, whose tie-break is the first in path order (Note [The three steps of
  ;; §6.3] in (code-explorer chr-index)).
  (define (step-three dir candidates)
    (cond
      [(null? candidates) none]
      [else (some (closest-dir dir candidates))]))

  ;; The first of dirs that shares the longest prefix with dir, the first in
  ;; path order when two share as much: `closest-dir` for directories, whose
  ;; candidate is the thing compared and not the file inside it.
  (define (closest-program-dir dir dirs)
    (fold-left (lambda (best candidate)
                 (if (> (shared-dirs dir candidate) (shared-dirs dir best))
                     candidate
                     best))
               (car dirs)
               (cdr dirs)))

  ;; Is path test data (G12)? A path with a component exactly `tests`, so
  ;; `code-explorer/tests/...` is one and `code-explorer/chr/` is not: a
  ;; module's file under a test directory is a guess for every Scheme file that
  ;; imports it, and the explorer's own schemas are none.
  (define (test-data-path? path)
    (some? (memp (lambda (part) (string=? part "tests")) (dirs-of path))))

  ;; §6.3's third step for a file name: the other file of that name whose
  ;; directory shares the longest prefix with path's, the first in path order
  ;; when two share as much, and a guess (Note [The three steps of §6.3] in
  ;; (code-explorer chr-index)). Gives the file and the guess, or two nones. One
  ;; reason for both ways a citation's file can be a guess — §4.6's one tail,
  ;; cx_scheme's `note_guess` — since a `.chr` file only the third step found is
  ;; as much "not this file's" as the one Note of the repo is.
  (define (nearest-run-file env path name)
    (let ([own (under (own-dir path) name)]
          [others (paths-named env (base-name name))])
      (let ([rest (filter (lambda (other) (not (string=? other own))) others)])
        (if (null? rest)
            (values none none)
            (let ([best (closest-dir (own-dir path) (list-sort string<? rest))])
              (values (some best) (some cs:note_guess_elsewhere)))))))

  ;; §6.3's three steps for a `.chr` file name (§7, Note [The three steps of
  ;; §6.3] in (code-explorer chr-index)): the file beside the citing one, the
  ;; repo's `chr/`, then the nearest other file of that name. The first two are
  ;; paths the build's `.chr` groups see, and no guess; the third is no rule of
  ;; the build's, and a guess (§4.4, D22). Gives the file and the guess, and two
  ;; nones when the run has no such file.
  (define (chr-file-of env path name)
    (let ([own (under (own-dir path) name)]
          [shared (under "chr" name)])
      (cond
        [(run-file? env own) (values (some own) none)]
        [(run-file? env shared) (values (some shared) none)]
        [else (nearest-run-file env path name)])))

  ;; The one of a module's `.chr` files a page links, and why it is a guess
  ;; (§5.5, §6.3, §7): one file outside a test data directory is the module's
  ;; file — the module's two `.chr` files make two libraries, and a name must
  ;; not leave the file it was made from — and several are §6.3's third step's
  ;; and a guess. Gives the path and the reason, or two nones. A Scheme file's
  ;; schema import asks this too, through (code-explorer chr-index)'s
  ;; `chr-schema-file`, so §6.3's last paragraph is written once.
  (define (schema-file-of importer candidates)
    (let ([outside (filter (lambda (path) (not (test-data-path? path)))
                           candidates)])
      (cond
        [(null? candidates) (values none none)]
        [(= 1 (length outside))
         (values (some (car outside)) none)]
        [else
         (let ([found (step-three (own-dir importer) candidates)])
           (if found
               (values (some found)
                       (some (cr:make-guess_third_step (length candidates))))
               (values none none)))])))

  ;; The one of a program's directories a Scheme file's import links, and why it
  ;; is a guess (§6.5, §6.3): one directory outside a test data directory is the
  ;; program's — the build names a program after its group's directory — and
  ;; several are §6.3's third step's and a guess. Gives the directory and the
  ;; reason, or two nones for a name no directory of the run holds. This is
  ;; `schema-file-of`'s rule over directories, which is why the two are here
  ;; beside each other: a module's candidates are files, and a program's are the
  ;; directories themselves.
  (define (program-dir-of importer candidates)
    (let ([outside (filter (lambda (dir) (not (test-data-path? dir))) candidates)])
      (cond
        [(null? candidates) (values none none)]
        [(= 1 (length outside))
         (values (some (car outside)) none)]
        [else
         (values (some (closest-program-dir (own-dir importer) candidates))
                 (some (cr:make-guess_third_step (length candidates))))])))

  ;; The file a schema module's library names for the citing file, and why it is
  ;; a guess (§5.5, §6.4, §7): the run's `.chr` files that declare M, chosen the
  ;; way (code-explorer chr-index) chooses one for the module's names. `(ychr
  ;; ground-types M)` is the one shape §5.5 gives, and M is its last part; any
  ;; other name is no schema module, and a library called `shapes` is not the
  ;; module of that name.
  (define (schema-file env path library)
    (let ([module (schema-module-name library)])
      (if module
          (let ([modules (hashtable-lookup (cs:import_env-schemas env) module)])
            (if modules
                (schema-file-of path (map cr:schema_module-path modules))
                (values none none)))
          (values none none))))

  ;; The file a search found next to nothing: one the run has no interface for is
  ;; a `.chr` file's path, and the title among the Notes it has is the answer —
  ;; a title two of them share is no link, as two Notes of one title in the repo
  ;; are none (§7). guess is why that file is not the one the writer named, and
  ;; it is a guess either way: §4.6 gives the two ways one tail, and a
  ;; citation's tooltip says it with `note-guess-tail`.
  (define (cite-in-path env title path guess)
    (let ([note (note-ref-of title (file-notes env path))])
      (if note
          (some (make-cited_note path (cs:note_ref-anchor note) none
                                 (cs:note_ref-module note)
                                 (if (some? guess)
                                     (some cs:note_guess_elsewhere)
                                     none)))
          none)))

  ;; The Note the `.chr` file a citation names holds under title, or none (§7,
  ;; §6.3): the file's three steps first (chr-file-of), then its Notes.
  (define (cite-chr-file env path title name)
    (let-values ([(file guess) (chr-file-of env path name)])
      (if file (cite-in-path env title file guess) none)))

  ;; The Note the file a library name names holds under title, or none (§5.4,
  ;; §5.5, §7): a `.sls` library's is the file its parts spell, and a schema
  ;; module's — `(ychr ground-types M)` — is a `.chr` file, which has no
  ;; interface and whose Notes are the run's `file_notes`.
  (define (cite-library-file env path title library)
    (let ([iface (library-interface env path library)])
      (if iface
          (cite-in-file title (some iface) none)
          (let-values ([(file guess) (schema-file env path library)])
            (if file (cite-in-path env title file guess) none)))))

  ;; The Note the file a citation's target names holds under title, or none
  ;; (§7, §8 item 5): a library's file, or a file by name — found beside the
  ;; citing one for Scheme (D17) and by §6.3's three steps for a `.chr` file —
  ;; and a link that had to guess says so.
  (define (cite-target env path title target)
    (let ([parts (note_target-parts target)]
          [file (note_target-file target)])
      (cond
        [(pair? parts)
         (cite-library-file env path title (cs:make-library_name parts))]
        [file
         (if (ends-with? file ".chr")
             (cite-chr-file env path title file)
             (let ([beside (interface-at env path file)])
               (if beside
                   (cite-in-file title (some beside) none)
                   (cite-in-file title (repo-file env file)
                                 (some cs:note_guess_elsewhere)))))]
        [else none])))

  ;; The Note a citation of title links to, or none (§7). An `in` is exclusive:
  ;; with a target the lookup is that file's and no other; with none it is this
  ;; file's Note of the title first, then the one Note of that title in the
  ;; repo, which is a guess — as a file only §6.3's third step found is (D32).
  ;; path is the citing file, notes are its own Notes, which are the ones a
  ;; citation without a target asks first, and target-text is the target its
  ;; words wrote, which `spelled-target` parses.
  (define (cite-note env path notes title target-text)
    (if target-text
        (cite-target env path title (spelled-target target-text))
        (let ([own (note-ref-of title notes)])
          (if own
              (some (make-cited_note path (cs:note_ref-anchor own) none
                                     (cs:note_ref-module own) none))
              (repo-note env title))))))
