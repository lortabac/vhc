;;; Tests for (code-explorer scheme-index): what one file says about itself,
;;; where a library's file is, how a re-export is followed (spec §5.2,
;;; §5.4), and the schema libraries the run adds to it (§5.5). A scratch root
;;; under build/explorer-index-test/ holds the fixture libraries, so a
;;; fixture's own copy wins over the repo's (D17). Data only: an interface
;;; compares as its library and its exports, never as a record.
(import (chezscheme) (code-explorer scheme-index) (code-explorer text)
        (code-explorer chr-index)
        (code-explorer tests harness) (vhc std) (vhc match)
        (prefix (ychr ground-types cx_scheme) cs:)
        (prefix (ychr ground-types cx_chr) cr:))

;;; Views

;; A library name as the checks compare it: its parts, or none.
(define (library-view iface)
  (let ([library (cs:interface-library iface)])
    (if library (cs:library_name-parts library) 'none)))

;; An interface's exports as the checks compare them: each name with the
;; file and the anchor a link to it goes to.
(define (exports-view iface)
  (map (lambda (export) (list (cs:export-name export)
                              (cs:export-anchor export)
                              (cs:export-path export)))
       (cs:interface-exports iface)))

;; An interface's Notes as the checks compare them (§7): each one's title, its
;; anchor and the file that holds it.
(define (notes-view iface)
  (map (lambda (note) (list (cs:note_ref-title note)
                            (cs:note_ref-anchor note)
                            (cs:note_ref-path note)))
       (cs:interface-notes iface)))

;; The files of a list of Notes, in order: the env's answer under one title.
(define (note-paths notes)
  (map (lambda (note) (cs:note_ref-path note)) notes))

;; The `pair` the file at path exports, as the checks compare it.
(define (pair-exports index path)
  (filter (lambda (export) (string=? (car export) "pair")) (exports-at index path)))

;; The exports of the file at path, or 'no-interface.
(define (exports-at index path)
  (let ([iface (index-interface index path)])
    (if iface (exports-view iface) 'no-interface)))

;;; A scratch root

(define root "build/explorer-index-test")

;; Deletes path, and everything under it when it is a dir.
(define (delete-tree! path)
  (cond
    [(not (file-exists? path)) (void)]
    [(file-directory? path)
     (for-each (lambda (child) (delete-tree! (string-append path "/" child)))
               (directory-list path))
     (delete-directory path)]
    [else (delete-file path)]))

;; Writes text to path under the root, making its directories.
(define (spit! path text)
  (let ([full (string-append root "/" path)])
    (let loop ([end (string-length full)])
      (cond
        [(= end 0) (void)]
        [(char=? (string-ref full (- end 1)) #\/)
         (ensure-directory! (substring full 0 (- end 1)))]
        [else (loop (- end 1))]))
    (call-with-output-file full (lambda (port) (put-string port text)) 'replace)))

(delete-tree! root)

;; The repo's own `(vhc std)`, and the fixture's copy of the same library
;; under x/, which is nearer to a file in x/ (D17).
(spit! "vhc/std.sls" (string-append "(library (vhc std)\n"
                                    "  (export pair)\n"
                                    "  (import (chezscheme))\n"
                                    "  (define (pair a b) a))\n"))
(spit! "x/vhc/std.sls" (string-append "(library (vhc std)\n"
                                      "  (export xpair pair)\n"
                                      "  (import (chezscheme))\n"
                                      "  (define (xpair a) a)\n"
                                      "  (define (pair a b) a))\n"))
;; A library that re-exports a name it does not define, and a program that
;; imports a library from further up.
(spit! "x/reexport.sls" (string-append "(library (x reexport)\n"
                                       "  (export pair ghost own)\n"
                                       "  (import (vhc std))\n"
                                       "  (define (own) 1))\n"))
(spit! "y/reexport.sls" (string-append "(library (y reexport)\n"
                                       "  (export pair)\n"
                                       "  (import (vhc std)))\n"))
(spit! "x/user.ss" (string-append "(import (vhc std))\n"
                                  "(define (go) (xpair 1))\n"))
;; A file that does not read, and a .scm, which is never indexed (G10).
(spit! "x/bad.sls" "(define (oops\n")
(spit! "x/notes.scm" "(define (scm-only) 1)\n")
;; Two files of Notes (§7): one repeats a title, so its interface holds the :2 a
;; second definition of a name takes, and both hold `Shared`, so the env's table
;; answers that title with two paths.
(spit! "x/notes.sls" (string-append "(library (x notes)\n"
                                    "  (export nothing)\n"
                                    "  (import (chezscheme)))\n"
                                    "#| Note [A] |#\n"
                                    "#| Note [A again] |#\n"
                                    "#| Note [A] |#\n"
                                    "#| Note [Shared] |#\n"))
(spit! "y/notes.sls" (string-append "(library (y notes)\n"
                                    "  (export nothing)\n"
                                    "  (import (chezscheme)))\n"
                                    "#| Note [Shared] |#\n"))

(define paths '("x/bad.sls" "x/notes.scm" "x/notes.sls" "x/reexport.sls"
                "x/user.ss" "y/notes.sls" "y/reexport.sls" "vhc/std.sls"
                "x/vhc/std.sls"))
(define index (build-index root paths))

;;; What each file says about itself

(check-equal! "scheme-index: a library's name and export"
              (list '("x" "reexport")
                    (list (list "pair" "def:pair" "x/vhc/std.sls")
                          (list "ghost" "exp:ghost" "x/reexport.sls")
                          (list "own" "def:own" "x/reexport.sls")))
              (let ([iface (index-interface index "x/reexport.sls")])
                (if iface
                    (list (library-view iface) (exports-view iface))
                    'no-interface)))

;; A program has no library name and no export list, and the names it
;; defines are its definitions like any other.
(check-equal! "scheme-index: a program has no library"
              (list 'none '() (list "go"))
              (let ([iface (index-interface index "x/user.ss")])
                (if iface
                    (list (library-view iface)
                          (exports-view iface)
                          (cs:interface-definitions iface))
                    'no-interface)))

;; A library the index has no file for is an interface with nothing in it:
;; the repo has the file and it exports nothing (§5.4).
(check-equal! "scheme-index: a file that does not read is present with no exports"
              (list 'none '())
              (let ([iface (index-interface index "x/bad.sls")])
                (if iface
                    (list (library-view iface) (exports-view iface))
                    'no-interface)))

;; A .scm is no Scheme file with links, so it is no library either (G10).
(check! "scheme-index: a .scm is never indexed"
        (eq? (index-interface index "x/notes.scm") #f))

;;; A file's Notes (spec §7)

;; A file's Notes are its interface's, in file order, and a title the file
;; defines twice takes the :2 a second definition of a name takes (§4.4, §7).
(check-equal! "scheme-index: an interface carries its Notes in file order"
              (list (list "A" "def:A" "x/notes.sls")
                    (list "A again" "def:A%20again" "x/notes.sls")
                    (list "A" "def:A:2" "x/notes.sls")
                    (list "Shared" "def:Shared" "x/notes.sls"))
              (let ([iface (index-interface index "x/notes.sls")])
                (if iface (notes-view iface) 'no-interface)))

;; The env's fourth table is every Note of the index under its title, and a title
;; two files hold answers with both: a citation that finds one of them cannot say
;; which, and is no link (§7, §8 item 8). The answer's order is the index's and no
;; page reads it, so the check sorts both sides.
(check-equal! "scheme-index: the env knows every Note by its title"
              (list (list "x/notes.sls" "y/notes.sls")
                    (list "x/notes.sls" "x/notes.sls"))
              (let ([env (index-env index)])
                (list (list-sort string<?
                                 (note-paths (hashtable-lookup
                                              (cs:import_env-notes env) "Shared")))
                      (list-sort string<?
                                 (note-paths (hashtable-lookup
                                              (cs:import_env-notes env) "A"))))))

;;; Following a re-export one step

;; Two libraries that export a name they do not define, one in x/ and one in
;; y/: the same import goes to two files, because the nearest `(vhc std)` is
;; the fixture's own for the first and the repo's for the second (D17).
(check-equal! "scheme-index: a re-export follows its import to the nearest library"
              (list (list (list "pair" "def:pair" "x/vhc/std.sls"))
                    (list (list "pair" "def:pair" "vhc/std.sls")))
              (list (pair-exports index "x/reexport.sls")
                    (pair-exports index "y/reexport.sls")))

;; A name no import of the file brings in keeps the export list's anchor:
;; one step is all the index takes.
(check-equal! "scheme-index: an export nothing brings in keeps exp:"
              (list (list "ghost" "exp:ghost" "x/reexport.sls"))
              (filter (lambda (export) (string=? (car export) "ghost"))
                      (exports-at index "x/reexport.sls")))

;; The env the pages resolve against holds the *finished* interfaces, not
;; stage 1's: a page's use of a re-exported name already reaches the file
;; that defines it (spec §10).
(define (env-exports env path)
  (let ([iface (hashtable-lookup (cs:import_env-by_path env) path)])
    (if iface (exports-view iface) 'no-interface)))

(check-equal! "scheme-index: the import environment holds the finished interfaces"
              (list (list "pair" "def:pair" "x/vhc/std.sls")
                    (list "ghost" "exp:ghost" "x/reexport.sls")
                    (list "own" "def:own" "x/reexport.sls"))
              (env-exports (index-env index) "x/reexport.sls"))

;;; The schema libraries the run adds (spec §5.5, §6.4)

;; The names of the first n schema names, in order.
(define (take-schema-names names n)
  (let loop ([rest names] [left n] [done '()])
    (cond
      [(or (= left 0) (null? rest)) (reverse done)]
      [else (loop (cdr rest) (- left 1)
                  (cons (cr:schema_name-name (car rest)) done))])))

;; `build-index` alone makes no schema library — it reads Scheme headers and
;; nothing else — and the run's own pass fills the table, one list per module
;; in path order. Then an `(ychr ground-types M)` import is a lookup of M.
(check-equal! "scheme-index: the schema table is the run's pass to fill"
              (list 0
                    (list 1 "tests/unit/chr/shapes.chr")
                    (list "color-type?" "red" "red?"))
              (let* ([empty-index (build-index "." '("vhc/std.sls"))]
                     [index (build-index "." '("vhc/std.sls"))]
                     [chr-index (build-chr-index "."
                                                 '("tests/unit/chr/shapes.chr"))])
                (index-add-schema-modules! index (chr-schema-modules chr-index))
                (let* ([libraries (hashtable-lookup
                                   (cs:import_env-schemas (index-env index))
                                   "shapes")]
                       [library (if libraries (car libraries) #f)])
                  (list (hashtable-size (cs:import_env-schemas (index-env empty-index)))
                        (list (length libraries)
                              (cr:schema_module-path library))
                        (take-schema-names (cr:schema_module-names library) 3)))))

;;; The names the index knows

(check-equal! "scheme-index: a name a file defines is a top-level name"
              (list #t #f)
              (list (index-top-level-name? index "own")
                    (index-top-level-name? index "nope")))

;; The env is keyed by the path a file is at, which is the only way a page
;; reaches the interface of a library (spec §5.4): one entry per file, and a
;; path the index has not got is `none`.
(check-equal! "scheme-index: the import environment is keyed by path"
              (list #t #f 8)
              (let ([env (index-env index)])
                (list (some? (hashtable-lookup (cs:import_env-by_path env)
                                               "x/reexport.sls"))
                      (some? (hashtable-lookup (cs:import_env-by_path env)
                                               "x/nope.sls"))
                      (hashtable-size (cs:import_env-by_path env)))))

;;; The real tree

;; `lower.sls` says it is `(vhc backend lower)`, and it exports exactly the
;; two names it defines: the shape the whole index is a bigger version of.
(check-equal! "scheme-index: lower.sls's library and its exports"
              (list '("vhc" "backend" "lower")
                    (list (list "lower-vcore" "def:lower-vcore" "vhc/backend/lower.sls")
                          (list "try-lower-vcore" "def:try-lower-vcore"
                                "vhc/backend/lower.sls")))
              (let* ([index (build-index "." '("vhc/backend/lower.sls"))]
                     [iface (index-interface index "vhc/backend/lower.sls")])
                (if iface
                    (list (library-view iface) (exports-view iface))
                    'no-interface)))

;;; The programs of the run's `.chr` groups (spec §6.5)

;; How many names a program's modules offer, one name per exported constraint.
(define (program-names-count program)
  (fold-left (lambda (n module) (+ n (length (cr:schema_module-names module))))
             0
             (cr:program-modules program)))

;; `build-index` alone makes no program — it reads Scheme headers and nothing
;; else — and the run's own pass fills the table, one list per name in path
;; order. Then a `(ychr generated P)` import is one lookup of P, which is what
;; an env built from the index answers. The pass keeps only the programs an
;; import of the run names: `checker/` is one because the file below imports it.
(check-equal! "scheme-index: the programs table is the run's pass to fill"
              (list 0
                    (list 1 "checker" "checker" 14)
                    (list 34 "checker"))
              (let* ([empty-index (build-index "." '("vhc/std.sls"))]
                     [index (build-index "." '("checker/session.sls"))]
                     [chr-index (build-chr-index "."
                                                 '("checker/check_diag.chr"
                                                   "checker/checker.chr"
                                                   "checker/check_schema.chr"
                                                   "checker/cli.chr"
                                                   "checker/infer.chr"
                                                   "checker/scope.chr"
                                                   "checker/sigs.chr"
                                                   "checker/sx.chr"
                                                   "checker/syn.chr"
                                                   "checker/ty.chr"
                                                   "checker/ty_print.chr"
                                                   "checker/unify.chr"
                                                   "checker/xpat.chr"
                                                   "chr/scheme.chr"))])
                (index-add-programs! index (chr-programs chr-index)
                                     (index-imported-programs index))
                (let* ([programs (hashtable-lookup
                                  (cs:import_env-programs (index-env index))
                                  "checker")]
                       [program (if programs (car programs) #f)])
                  (list (hashtable-size
                         (cs:import_env-programs (index-env empty-index)))
                        (list (length programs) (cr:program-name program)
                              (cr:program-dir program)
                              (length (cr:program-modules program)))
                        (list (program-names-count program)
                              (cr:program-name program))))))

;; A directory no import of the run names is no program: §6.5's job is to
;; answer an import, so `chr/` — which no build makes a `(ychr generated chr)`
;; of — is not one, and the report does not judge that library (§4.7, D29).
;; The names are the pass's third argument, and the index's own list is
;; `checker` because `checker/session.sls` imports it and nothing else imports
;; a program.
(check-equal! "scheme-index: a directory no import names is no program"
              (list '("checker") #f '("checker"))
              (let* ([index (build-index "." '("checker/session.sls"))]
                     [chr-index (build-chr-index "."
                                                 '("checker/checker.chr"
                                                   "chr/scheme.chr"))]
                     [kept (build-index "." '("checker/session.sls"))])
                (index-add-programs! kept (chr-programs chr-index)
                                     (index-imported-programs kept))
                (list (index-imported-programs index)
                      (hashtable-lookup
                       (cs:import_env-programs (index-env kept))
                       "chr")
                      (map cr:program-name
                           (hashtable-lookup
                            (cs:import_env-programs (index-env kept))
                            "checker")))))

;; The table's list is in path order, so two directories of one name are two
;; programs in the order the run reads them (§6.3's third step breaks a tie by
;; the first of them).
(check-equal! "scheme-index: a name's programs keep path order"
              (list "code-explorer/tests/unit/data/prog-guess/deep/prog2/prog2.chr"
                    "code-explorer/tests/unit/data/prog-guess/prog2/prog2.chr")
              (let* ([index (build-index "." '("vhc/std.sls"))]
                     [chr-index
                      (build-chr-index "."
                                       '("code-explorer/tests/unit/data/prog-guess/prog2/prog2.chr"
                                         "code-explorer/tests/unit/data/prog-guess/deep/prog2/prog2.chr"))])
                (index-add-programs! index (chr-programs chr-index) '("prog2"))
                (map cr:program-path
                     (hashtable-lookup (cs:import_env-programs (index-env index))
                                       "prog2"))))
