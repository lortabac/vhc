;;; Tests for (code-explorer unresolved): the split of the run's unresolved
;;; names into the counted ones and the ones Q1 will not count, the page's
;;; shape, and the two data lists (spec §4.7, §2, D29, D30).
;;; Data only: the split compares as (path (name line) ...) and the page as
;;; the strings it holds, never as a whole document.
;;;
;;; Everything is local to the let, and to the lets inside it: run.ss loads
;;; every test file into one process, so a top-level define here would shadow
;;; another file's, and a definition may not follow an expression in a body.
(import (chezscheme) (code-explorer text) (code-explorer unresolved)
        (code-explorer scheme-read) (code-explorer scheme-resolve)
        (code-explorer scheme-import)
        (code-explorer scheme-index) (code-explorer chr-index) (code-explorer link)
        (code-explorer tests harness)
        (vhc std) (vhc match) (prefix (ychr ground-types cx_page) cx:)
        (prefix (ychr ground-types cx_scheme) cs:))

(let ()

  ;;; Small helpers

  ;; Does str hold sub? (spec §12: a page compares as the strings it has.)
  (define (contains? str sub)
    (let ([len (string-length str)] [m (string-length sub)])
      (let loop ([i 0])
        (cond
          [(> (+ i m) len) #f]
          [(string=? (substring str i (+ i m)) sub) #t]
          [else (loop (+ i 1))]))))

  ;; How many times sub is in str.
  (define (count-of str sub)
    (let ([len (string-length str)] [m (string-length sub)])
      (let loop ([i 0] [n 0])
        (cond
          [(> (+ i m) len) n]
          [(string=? (substring str i (+ i m)) sub) (loop (+ i 1) (+ n 1))]
          [else (loop (+ i 1) n)]))))

  ;; The text of the section of page with that class: from its opening tag to
  ;; the next `</section>`.
  (define (section-of page class)
    (let* ([open (string-append "<section class=\"" class "\">")]
           [start (let loop ([i 0])
                    (cond
                      [(> (+ i (string-length open)) (string-length page)) 0]
                      [(string=? (substring page i (+ i (string-length open))) open)
                       (+ i (string-length open))]
                      [else (loop (+ i 1))]))]
           [end (let loop ([i start])
                  (cond
                    [(> (+ i 10) (string-length page)) (string-length page)]
                    [(string=? (substring page i (+ i 10)) "</section>") i]
                    [else (loop (+ i 1))]))])
      (substring page start end)))

  ;; Is name one of names?
  (define (member? names name)
    (some? (memp (lambda (other) (string=? other name)) names)))

  ;; xs without its repeats, in order.
  (define (unique xs)
    (let loop ([rest xs] [seen '()])
      (cond
        [(null? rest) (reverse seen)]
        [(member? seen (car rest)) (loop (cdr rest) seen)]
        [else (loop (cdr rest) (cons (car rest) seen))])))

  ;;; A run's gaps, made by hand

  ;; One name of the report: what the source spells and its line.
  (define (name-of text line) (cx:make-unresolved_name text line))

  ;; One file's record, as a page pass gives it (G11): its path, its names,
  ;; whether it leans on a library whose names nobody here has, its citations
  ;; that found no Note (§7), and its `host:` calls that found no Scheme
  ;; definition (§6.3's last bullet).
  (define (file-gaps path names leans)
    (cx:make-file_gaps path names leans '() '()))
  (define (cited-file-gaps path misses leans)
    (cx:make-file_gaps path '() leans misses '()))
  (define (host-file-gaps path hosts leans)
    (cx:make-file_gaps path '() leans '() hosts))
  (define (miss-of title line) (cx:make-unresolved_name title line))

  ;; The report's records as the checks compare them: (path (name line) ...).
  (define (files-view files)
    (map (lambda (file)
           (cons (cx:unresolved_file-path file)
                 (map (lambda (name)
                        (list (cx:unresolved_name-name name)
                              (cx:unresolved_name-line name)))
                      (cx:unresolved_file-names file))))
         files))

  ;; The names a gap holds come from (code-explorer unresolved)'s
  ;; unresolved-names, the one the page pass calls too: a test that
  ;; re-implemented it could not fail.

  ;;; The split

  ;; The index of the fixture tree: `nested/base.sls` defines `twice` at the
  ;; top level, which is Q1's test for the uncounted section. It has no data
  ;; files of its own, so no name in it is a `(chezscheme)` one.
  (define fixture-index
    (build-index "code-explorer/tests/fixtures/tree" '("nested/base.sls")))

  (check! "unresolved: the fixture index knows a top-level name"
          (index-top-level-name? fixture-index "twice"))

  ;; A file that imports a sourceless library: its `twice` is a top-level name
  ;; of the repo, so it is counted; its `fixme` is nobody's, so the section Q1
  ;; makes exists for it.
  (let-values ([(counted uncounted)
                (split-unresolved
                 fixture-index
                 (list (file-gaps "x/leans.sls"
                                  (list (name-of "twice" 4) (name-of "fixme" 6))
                                  #t)))])
    (check-equal! "unresolved: a top-level name of the repo is still counted"
                  (list (list "x/leans.sls" (list "twice" 4)))
                  (files-view counted))
    (check-equal! "unresolved: a name nobody defines is not counted, beside a sourceless library"
                  (list (list "x/leans.sls" (list "fixme" 6)))
                  (files-view uncounted)))

  ;; A file that leans on nothing has no such second section: every name it
  ;; cannot place is a gap (Q1's first half).
  (let-values ([(counted uncounted)
                (split-unresolved fixture-index
                                  (list (file-gaps "x/plain.sls"
                                                   (list (name-of "fixme" 3)) #f)))])
    (check-equal! "unresolved: a file with no import counts every name it cannot place"
                  (list (list "x/plain.sls" (list "fixme" 3)))
                  (files-view counted))
    (check-equal! "unresolved: a file with no import has no uncounted section"
                  '() (files-view uncounted)))

  ;; A `host:` call's name is counted whatever the file leans on (§6.3's last
  ;; bullet): its only possible answer is a Scheme definition, and the leaning
  ;; question would leave it to a library that cannot hold it. `twice` here is a
  ;; top-level name of the repo and counted; `ghost` is nobody's.
  (let-values ([(counted uncounted)
                (split-unresolved
                 fixture-index
                 (list (host-file-gaps "x/hosts.chr"
                                       (list (name-of "twice" 5)
                                             (name-of "ghost" 7))
                                       #t)))])
    (check-equal! "unresolved: a host: name is counted in a leaning file"
                  (list (cons "x/hosts.chr"
                              (list (list "twice" 5) (list "ghost" 7))))
                  (files-view counted))
    (check-equal! "unresolved: and it is no part of the uncounted section"
                  '() (files-view uncounted)))

  ;; A file with both kinds, in one line order: its unplaced names and its
  ;; `host:` calls are merged and not appended (§4.7).
  (let-values ([(counted uncounted)
                (split-unresolved
                 fixture-index
                 (list (cx:make-file_gaps "x/both.chr"
                                          (list (name-of "fixme" 6))
                                          #f '()
                                          (list (name-of "twice" 4)))))])
    (check-equal! "unresolved: a host: name keeps the file's line order"
                  (list (list (cons "x/both.chr"
                                    (list (list "twice" 4) (list "fixme" 6))))
                        '())
                  (list (files-view counted) (files-view uncounted))))

  ;; No unresolved name, no file in either section.
  (let-values ([(counted uncounted)
                (split-unresolved fixture-index
                                  (list (file-gaps "x/ok.sls" '() #f)))])
    (check-equal! "unresolved: a file with no unresolved name is in no section"
                  (list '() '())
                  (list (files-view counted) (files-view uncounted))))

  ;; A gap's citations are no names: the third section is the report's, and the
  ;; split reads the two other fields alone (§4.7, D14).
  (let-values ([(counted uncounted)
                (split-unresolved fixture-index
                                  (list (cited-file-gaps
                                         "x/cites.sls"
                                         (list (miss-of "No such note" 3)) #f)))])
    (check-equal! "unresolved: the split leaves a gap's citations alone"
                  (list '() '())
                  (list (files-view counted) (files-view uncounted))))

  ;; The run hands the report its records in descending path order, since each
  ;; page's are prepended to the ones already written; the report's files come
  ;; out ascending, and each file's names in line order (D29).
  (let-values ([(counted uncounted)
                (split-unresolved
                 fixture-index
                 (list (file-gaps "x/e.sls"
                                  (list (name-of "nobody" 4)) #t)
                       (file-gaps "x/c.sls"
                                  (list (name-of "second" 7) (name-of "third" 9)) #f)
                       (file-gaps "x/d.sls"
                                  (list (name-of "nameless" 3)) #t)
                       (file-gaps "x/b.sls" (list (name-of "first" 1)) #f)))])
    (check-equal! "unresolved: the report's files come in ascending path order"
                  (list (list "x/b.sls" (list "first" 1))
                        (list "x/c.sls" (list "second" 7) (list "third" 9)))
                  (files-view counted))
    (check-equal! "unresolved: the uncounted section's files come in ascending path order"
                  (list (list "x/d.sls" (list "nameless" 3))
                        (list "x/e.sls" (list "nobody" 4)))
                  (files-view uncounted)))

  ;;; A `.chr` file's record is the same record (G11)

  ;; The record says nothing about a language: a `.chr` file's names take the
  ;; same two sections, and the partition asks the same whole-repo question.
  (let-values ([(counted uncounted)
                (split-unresolved fixture-index
                                  (list (file-gaps "nested/decl.chr"
                                                   (list (name-of "twice" 3)
                                                         (name-of "nosuch" 5))
                                                   #t)))])
    (check-equal! "unresolved: a .chr gap reaches the counted section"
                  (list (list "nested/decl.chr" (list "twice" 3)))
                  (files-view counted))
    (check-equal! "unresolved: a leaning .chr file's names split by the index"
                  (list (list "nested/decl.chr" (list "nosuch" 5)))
                  (files-view uncounted)))

  ;; A `.chr` declaration is a top-level definition of the repo too (§6.2): the
  ;; table an index holds is where the pass that read them puts them, and D29's
  ;; question is about the repo, not one language's files.
  (let ([index (build-index "code-explorer/tests/fixtures/tree"
                            '("nested/base.sls"))])
    (index-add-top-level-names! index
                                (list "decl-type" "color" "paint"))
    (check-equal! "unresolved: a .chr declaration is a top-level name of the index"
                  (list #t #t #t)
                  (list (index-top-level-name? index "decl-type")
                        (index-top-level-name? index "color")
                        (index-top-level-name? index "paint")))
    (check-equal! "unresolved: and the Scheme names are still there"
                  (list #t #f)
                  (list (index-top-level-name? index "twice")
                        (index-top-level-name? index "no_such_name"))))

  ;;; The two lists (Q2, D30)

  (let ()
    ;; The names of a list file, its comment line dropped.
    (define (list-names path)
      (filter (lambda (line) (not (char=? (string-ref line 0) #\;)))
              (split-lines (read-file->string path))))

    ;; The comment line of a list file: the one that names the Chez version.
    (define (list-comment path) (car (split-lines (read-file->string path))))

    (define chezscheme-names (list-names "code-explorer/data/chezscheme-names.txt"))
    (define rnrs-names (list-names "code-explorer/data/rnrs-names.txt"))

    (check! "unresolved: the chezscheme list is sorted, unique and not empty"
            (and (pair? chezscheme-names)
                 (equal? chezscheme-names (list-sort string<? chezscheme-names))
                 (= (length chezscheme-names) (length (unique chezscheme-names)))))

    (check! "unresolved: the rnrs list is sorted, unique and not empty"
            (and (pair? rnrs-names)
                 (equal? rnrs-names (list-sort string<? rnrs-names))
                 (= (length rnrs-names) (length (unique rnrs-names)))))

    ;; The spot check: the lists are Chez's, not a reminder of the standard.
    (check! "unresolved: the lists hold car and display"
            (and (member? chezscheme-names "car")
                 (member? chezscheme-names "display")
                 (member? rnrs-names "car")
                 (member? rnrs-names "display")))

    ;; Q2's two lists overlap: `(rnrs)` re-exports names `(chezscheme)` has,
    ;; and this Chez has no name `(rnrs)` alone. D30 says `(chezscheme)`
    ;; claims a name both hold, which is what §5.2's "a file with no import is
    ;; read as if it imported `(chezscheme)`" wants, so the rnrs list decides
    ;; only a name `(chezscheme)` lacks — none today. Both files stay: a Chez
    ;; bump or a real rnrs-only name is what would need the second one.
    (check! "unresolved: the rnrs list is a subset of the chezscheme list today"
            (let loop ([rest rnrs-names])
              (cond
                [(null? rest) #t]
                [(member? chezscheme-names (car rest)) (loop (cdr rest))]
                [else #f])))

    ;; A list ages only with a Chez bump: its first line says which one it is.
    (check! "unresolved: each list names its Chez version"
            (and (contains? (list-comment "code-explorer/data/chezscheme-names.txt")
                            "Chez Scheme 10.4.1")
                 (contains? (list-comment "code-explorer/data/rnrs-names.txt")
                            "Chez Scheme 10.4.1"))))

  ;;; A name of `(chezscheme)` or `(rnrs)` is never counted (Q2, §4.7)

  (let ()
    ;; The real index, lists and all: a file with no import at all.
    (define real-index (build-index "." '("vhc/std.sls")))
    (define real-env (index-env real-index))

    ;; The sites of a text resolved against it, as (name line role).
    (define (sites-of text)
      (map (lambda (occ)
             (list (cs:token-text (cs:occurrence-token occ))
                   (cs:token-line (cs:occurrence-token occ))
                   (match (cs:occurrence-role occ)
                     [(cs:keyword) 'keyword]
                     [(cs:definition_name def)
                      (list 'define (cs:definition-name def))]
                     [(cs:binder b) (list 'binder (cs:token-line (cs:binding-token b)))]
                     [(cs:top def) (list 'top (cs:definition-anchor def))]
                     [(cs:local b) (list 'local (cs:token-line (cs:binding-token b)))]
                     [(cs:imported library path anchor) (list 'imported path anchor)]
                     [(cs:external library)
                      (list 'external (cs:library_name-parts library))]
                     [(cs:library_ref library path) 'library]
                     [(cs:citation path anchor library module guess run)
                      (list 'note-link path anchor)]
                     [(cs:citation_miss title run) (list 'note-miss title)]
                     [(cs:unresolved) 'unresolved])))
           (cs:resolved-occurrences
            (resolve-file real-env "x/nothing.ss" (read-scheme text)))))

    (check-equal! "unresolved: a (chezscheme) name in a file with no import is no gap"
                  (list (list "display" 1 (list 'external (list "chezscheme")))
                        (list "car" 1 (list 'external (list "chezscheme")))
                        (list "x" 1 'unresolved))
                  (sites-of "(display (car x))\n"))

    ;; An `except` set takes the name away, and Q2's list does not put it
    ;; back: the file said what it wants (D34).
    (check-equal! "unresolved: an excepted builtin stays a gap"
                  (list (list "car" 2 'unresolved))
                  (filter (lambda (s) (= (car (cdr s)) 2))
                          (sites-of "(import (except (chezscheme) car))\n(car 1)\n")))

    ;; `only` over a library whose names the explorer has is the same: the
    ;; names the set leaves out are nobody's, and the ones it lists are its
    ;; (D30, §4.7). Without the list, `cdr` would still be placed.
    (check-equal! "unresolved: an only set over (chezscheme) takes the rest away"
                  (list (list "car" 1 (list 'external (list "chezscheme")))
                        (list "car" 2 (list 'external (list "chezscheme")))
                        (list "cdr" 2 'unresolved))
                  (filter (lambda (s) (or (string=? (car s) "car")
                                          (string=? (car s) "cdr")))
                          (sites-of (string-append
                                     "(import (only (chezscheme) car))\n"
                                     "(car 1) (cdr 1)\n"))))

    (check-equal! "unresolved: an only set of two still leaves list a gap"
                  (list (list "list" 2 'unresolved))
                  (filter (lambda (s) (string=? (car s) "list"))
                          (sites-of (string-append
                                     "(import (only (chezscheme) car cdr))\n"
                                     "(list (car 1) (cdr 1))\n"))))

    ;; A file that imports the library whole places every name of its list.
    (check-equal! "unresolved: a whole (chezscheme) import places the list"
                  (list (list "list" 2 (list 'external (list "chezscheme")))
                        (list "car" 2 (list 'external (list "chezscheme"))))
                  (filter (lambda (s) (or (string=? (car s) "list")
                                          (string=? (car s) "car")))
                          (sites-of (string-append "(import (chezscheme))\n"
                                                   "(list (car 1))\n"))))

    (check-equal! "unresolved: an only set over (rnrs) takes the rest away"
                  (list (list "car" 1 (list 'external (list "rnrs")))
                        (list "car" 2 (list 'external (list "rnrs")))
                        (list "cdr" 2 'unresolved))
                  (filter (lambda (s) (or (string=? (car s) "car")
                                          (string=? (car s) "cdr")))
                          (sites-of (string-append "(import (only (rnrs) car))\n"
                                                   "(car 1) (cdr 1)\n"))))

    ;; The split, through the real resolver: a file with no import that calls
    ;; `car` leans on no library whose names nobody has, so its typo is
    ;; counted (D29, defect 1 of T07's review). The hand-made cases above
    ;; could not see that, since they say themselves what leans; here the
    ;; resolver is asked, as the page pass asks it.
    (let* ([text (string-append "(define (f x) (car x) frobnicate)\n")]
           [resolved (resolve-file real-env "x/no-import.ss" (read-scheme text))]
           [leans (leans-outside? real-index resolved)]
           [gaps (list (cx:make-file_gaps "x/no-import.ss"
                                          (unresolved-names resolved) leans '()
                                          '()))])
      (check-equal! "unresolved: a builtin external is no sourceless library"
                    #f leans)
      (let-values ([(counted uncounted) (split-unresolved real-index gaps)])
        (check-equal! "unresolved: its typo is counted, through the resolver"
                      (list (list "x/no-import.ss" (list "frobnicate" 1)))
                      (files-view counted))
        (check-equal! "unresolved: a builtin external puts nothing in the other section"
                      '() (files-view uncounted)))))

  ;;; Q1(a)'s membership: a schema import with a source is no lean

  (let ()
    ;; A run over shapes.chr: a name §6.4 generates lands on its declaration
    ;; (§5.5), so a file that imports the module leans on no library the repo
    ;; has no source for — and one that imports `(ychr runtime)` still does.
    (define schema-index
      (let* ([chr-index (build-chr-index "." '("tests/unit/chr/shapes.chr"))]
             [index (build-index "." '("vhc/std.sls"))])
        (index-add-schema-modules! index (chr-schema-modules chr-index))
        index))

    ;; The gaps of a text of tests/unit/match.ss, as the page pass builds them.
    (define (gaps-of text)
      (let ([resolved (resolve-file (index-env schema-index)
                                    "tests/unit/match.ss"
                                    (read-scheme text))])
        (list (cx:make-file_gaps "tests/unit/match.ss"
                                 (unresolved-names resolved)
                                 (leans-outside? schema-index resolved)
                                 (citation-misses resolved) '()))))

    ;; One generated name and one name nothing places: the file leans on
    ;; nothing, so its gap is counted (§4.7, Q1(a)).
    (let* ([gaps (gaps-of (string-append
                           "(import (prefix (ychr ground-types shapes) sh:))\n"
                           "(sh:make-point 1 2) frobnicate\n"))])
      (check-equal! "unresolved: a schema name no longer makes its file lean"
                    (list #f
                          (list (cons "tests/unit/match.ss"
                                      (list (list "frobnicate" 2))))
                          '())
                    (let-values ([(counted uncounted) (split-unresolved schema-index gaps)])
                      (list (cx:file_gaps-leans (car gaps))
                            (files-view counted)
                            (files-view uncounted)))))

    ;; The same file beside `(ychr runtime)`, a library no file of the repo
    ;; answers: it leans, so the name it cannot judge is in the other section
    ;; (§4.7, D29).
    (let* ([gaps (gaps-of (string-append
                           "(import (prefix (ychr runtime) rt:))\n"
                           "(rt:x 1) frobnicate\n"))])
      (check-equal! "unresolved: (ychr runtime) still keeps a file's gap out of the count"
                    (list #t
                          '()
                          (list (cons "tests/unit/match.ss"
                                      (list (list "frobnicate" 2)))))
                    (let-values ([(counted uncounted) (split-unresolved schema-index gaps)])
                      (list (cx:file_gaps-leans (car gaps))
                            (files-view counted)
                            (files-view uncounted))))))

  ;;; A root's own lists, and the order they are asked in (D30)

  (let ()
    ;; Two roots under build/: one with its own lists, one with none, and the
    ;; same text resolved against each. The fake lists are enough: the index
    ;; only reads them.
    (define with-lists "build/unresolved-test-root")
    (define without "build/unresolved-test-empty")

    (define (write-list! root file comment names)
      (ensure-directory! (string-append root "/code-explorer/data"))
      (write-utf8-file! (string-append root "/code-explorer/data/" file)
                        (apply string-append
                               (map (lambda (line) (string-append line "\n"))
                                    (cons comment names)))))

    ;; The roles of a text in a root, as (name role).
    (define (roles-in root text)
      (let ([env (index-env (build-index root '()))])
        (map (lambda (occ)
               (list (cs:token-text (cs:occurrence-token occ))
                     (match (cs:occurrence-role occ)
                       [(cs:external library)
                        (list 'external (cs:library_name-parts library))]
                       [(cs:unresolved) 'unresolved]
                       [else 'other])))
             (cs:resolved-occurrences
              (resolve-file env "x/t.ss" (read-scheme text))))))

    (ensure-directory! without)
    (write-list! with-lists "chezscheme-names.txt" "; fake list"
                 (list "both" "chez-only"))
    (write-list! with-lists "rnrs-names.txt" "; fake list"
                 (list "both" "rnrs-only"))

    (check-equal! "unresolved: a name in both lists is (chezscheme)'s"
                  (list (list "both" (list 'external (list "chezscheme")))
                        (list "chez-only" (list 'external (list "chezscheme")))
                        (list "rnrs-only" (list 'external (list "rnrs")))
                        (list "nope" 'unresolved))
                  (roles-in with-lists "(both chez-only rnrs-only nope)\n"))

    (check-equal! "unresolved: a root with no lists places no name"
                  (list (list "both" 'unresolved))
                  (roles-in without "(both)\n"))

    ;; The report's test for a library whose names nobody has reads the same
    ;; index: the two lists' libraries are known, another is not (D29).
    (check! "unresolved: the index knows the two lists' libraries, and no other"
            (let ([index (build-index with-lists '())])
              (and (index-builtin-library?
                    index (cs:make-library_name (list "chezscheme")))
                   (index-builtin-library? index (cs:make-library_name (list "rnrs")))
                   (not (index-builtin-library?
                         index (cs:make-library_name (list "ychr" "runtime"))))))))

  ;;; The page

  (let ()
    ;; Two files in the counted section and one in the other, as the page
    ;; writer takes them.
    (define counted-files
      (list (cx:make-unresolved_file
             "x/a.sls" (list (cx:make-unresolved_name "alpha" 3)
                             (cx:make-unresolved_name "beta" 9)))
            (cx:make-unresolved_file
             "y/b.sls" (list (cx:make-unresolved_name "gamma" 12)))))

    (define uncounted-files
      (list (cx:make-unresolved_file
             "z/c.sls" (list (cx:make-unresolved_name "delta" 5)))))

    ;; The third section's files: one a section of its own, and one the counted
    ;; section holds too — a file's citations and its names are two lists.
    (define miss-files
      (list (cx:make-unresolved_file
             "w/d.sls" (list (miss-of "GHC's Note" 7)))
            (cx:make-unresolved_file
             "x/a.sls" (list (miss-of "A title elsewhere" 4)))))

    (define-values (page page-hrefs)
      (unresolved-page counted-files uncounted-files miss-files))

    (check! "unresolved: the page's total"
            (contains? page (string-append "<p class=\"total\">4 unresolved names: "
                                           "3 counted, 1 not counted.</p>")))

    (check! "unresolved: the page's three headings"
            (and (contains? page "<h2>Counted: 3</h2>")
                 (contains? page "<h2>Not counted: 1</h2>")
                 (contains? page "<h2>Citations that find no Note: 2</h2>")))

    ;; The third section's rows are the misses' titles, linked to the line of the
    ;; comment they are cited on, under the file's own heading (§7, §8 item 2).
    (check! "unresolved: the third section lists the misses"
            (let ([section (section-of page "citations")])
              (and (contains? section
                              (string-append "<h3><a class=\"file\" href=\""
                                             "src/w/d.sls.html\">w/d.sls</a></h3>"))
                   (contains? section
                              "<li><a href=\"src/w/d.sls.html#L7\">GHC's Note</a></li>")
                   (contains? section "GHC's and the plugin's are cited too"))))

    ;; A miss is no name: the total counts the two counted sections alone, so the
    ;; page holds four names and two more rows below them (§4.7, D14).
    (check! "unresolved: a citation's miss is outside the total"
            (and (contains? page (string-append
                                  "<p class=\"total\">4 unresolved names: "
                                  "3 counted, 1 not counted.</p>"))
                 (= 2 (count-of (section-of page "citations") "<li>"))))

    ;; The sections are per list: the file the counted section holds and the
    ;; third does not is in the third nowhere (§8 item 3).
    (check! "unresolved: a file with no miss is in no third section"
            (and (contains? (section-of page "counted") "y/b.sls")
                 (contains? (section-of page "citations") "x/a.sls")
                 (not (contains? (section-of page "citations") "y/b.sls"))))

    (check! "unresolved: a counted name links its file and line"
            (and (contains? page
                            (string-append "<h3><a class=\"file\" href=\"src/x/a.sls.html\">"
                                           "x/a.sls</a></h3>"))
                 (contains? page "<li><a href=\"src/x/a.sls.html#L3\">alpha</a></li>")
                 (contains? page "<li><a href=\"src/y/b.sls.html#L12\">gamma</a></li>")))

    (check! "unresolved: the uncounted section holds its file and its sentence"
            (and (contains? page "<li><a href=\"src/z/c.sls.html#L5\">delta</a></li>")
                 (contains? page "a typo in such a file is invisible")))

    ;; The count the page keeps is the sum over its counted section: the
    ;; heading says it, and the lists hold that many names — three there,
    ;; one in the other section, so the page's four items split 3 and 1.
    (check-equal! "unresolved: the counted heading is the counted names' length"
                  (list 3 1)
                  (list (count-of (section-of page "counted") "<li>")
                        (count-of (section-of page "uncounted") "<li>")))

    ;; The hrefs are the style sheet's, the entry page's and then every file
    ;; and line, in order: the self-check resolves each one (spec §10).
    (check-equal! "unresolved: the page's hrefs, in order"
                  (list "assets/style.css" "index.html"
                        "src/x/a.sls.html" "src/x/a.sls.html#L3" "src/x/a.sls.html#L9"
                        "src/y/b.sls.html" "src/y/b.sls.html#L12"
                        "src/z/c.sls.html" "src/z/c.sls.html#L5"
                        "src/w/d.sls.html" "src/w/d.sls.html#L7"
                        "src/x/a.sls.html" "src/x/a.sls.html#L4")
                  page-hrefs))

  ;; An empty report is a sentence, not a page of nothing.
  (let-values ([(page hrefs) (unresolved-page '() '() '())])
    (check! "unresolved: an empty report says so"
            (and (contains? page (string-append "<p class=\"total\">0 unresolved names: "
                                                "0 counted, 0 not counted.</p>"))
                 (contains? page "every name of every file resolves")
                 (contains? page "No uncounted name")
                 (not (contains? page "<li>"))))
    ;; The third section is written at 0 too, and the page is a page: a run with
    ;; no miss still writes it (§8 item 3).
    (check! "unresolved: an empty third section says so and the page is written"
            (and (contains? page "<section class=\"citations\">")
                 (contains? page "No citation is missing its Note.")
                 (contains? page "</html>")))
    (check-equal! "unresolved: an empty report links the style sheet and home"
                  (list "assets/style.css" "index.html") hrefs))

  ;;; Q1(a)'s membership: a program import with a source is no lean (§6.5)

  (let ()
    ;; A run over the checker's group and the repo's `chr/`: the program
    ;; `checker` and the two names §6.5 gives it. Nothing else is in the index, so
    ;; `(ychr runtime)` is the library no file of the repo answers (D29).
    (define program-index
      (let* ([chr-index
              (build-chr-index "."
                               (list "checker/check_diag.chr" "checker/checker.chr"
                                     "checker/check_schema.chr" "checker/cli.chr"
                                     "checker/infer.chr" "checker/scope.chr"
                                     "checker/sigs.chr" "checker/sx.chr"
                                     "checker/syn.chr" "checker/ty.chr"
                                     "checker/ty_print.chr" "checker/unify.chr"
                                     "checker/xpat.chr" "chr/scheme.chr"))]
             [index (build-index "." '("vhc/std.sls"))])
        (index-add-programs! index (chr-programs chr-index) '("checker"))
        index))

    ;; The gaps of a text of the checker's group, as the page pass builds them.
    (define (gaps-of text)
      (let ([resolved (resolve-file (index-env program-index)
                                    "checker/probe.ss"
                                    (read-scheme text))])
        (list (cx:make-file_gaps "checker/probe.ss"
                                 (unresolved-names resolved)
                                 (leans-outside? program-index resolved)
                                 (citation-misses resolved) '()))))

    ;; A program's name is a source: the file does not lean on a library whose
    ;; names nobody has, so the typo beside it is counted (§4.7).
    (let* ([gaps (gaps-of (string-append
                           "(import (only (ychr generated checker) checker))\n"
                           "(checker) frobnicate\n"))])
      (check-equal! "unresolved: a program's name no longer makes its file lean"
                    (list #f
                          (list (cons "checker/probe.ss" (list (list "frobnicate" 2))))
                          '())
                    (let-values ([(counted uncounted)
                                  (split-unresolved program-index gaps)])
                      (list (cx:file_gaps-leans (car gaps))
                            (files-view counted)
                            (files-view uncounted)))))

    ;; The same with a short name, which the program offers as a plain name: a
    ;; library the run has a program for is judged, so the file still counts its
    ;; typo (§6.5, §4.7).
    (let* ([gaps (gaps-of (string-append
                           "(import (ychr generated checker))\n"
                           "(checker) check_library/4 frobnicate\n"))])
      (check-equal! "unresolved: a short name puts its file in no other section"
                    (list #f
                          (list (cons "checker/probe.ss" (list (list "frobnicate" 2))))
                          '())
                    (let-values ([(counted uncounted)
                                  (split-unresolved program-index gaps)])
                      (list (cx:file_gaps-leans (car gaps))
                            (files-view counted)
                            (files-view uncounted)))))

    ;; And the library no file of the repo answers still leans: one import of a
    ;; program does not judge the rest of the file's libraries (the plan's risk
    ;; 2).
    (let* ([gaps (gaps-of (string-append
                           "(import (only (ychr generated checker) checker)\n"
                           "        (prefix (ychr runtime) rt:))\n"
                           "(rt:make-var) frobnicate\n"))])
      (check-equal! "unresolved: (ychr runtime) still keeps a name out of the count"
                    (list #t '() (list (cons "checker/probe.ss" (list (list "frobnicate" 3)))))
                    (let-values ([(counted uncounted)
                                  (split-unresolved program-index gaps)])
                      (list (cx:file_gaps-leans (car gaps))
                            (files-view counted)
                            (files-view uncounted)))))

    ;; The report's one question, with a program among the libraries it can
    ;; judge: a program's name and the two lists' names are judged, and a library
    ;; with neither is not (D30, §6.5).
    (check-equal! "unresolved: a program is a judged library and (ychr runtime) is not"
                  (list #t #t #f)
                  (list (index-judged-library?
                         program-index
                         (cs:make-library_name (list "ychr" "generated" "checker")))
                        (index-judged-library?
                         program-index (cs:make-library_name (list "chezscheme")))
                        (index-judged-library?
                         program-index
                         (cs:make-library_name (list "ychr" "runtime")))))))
