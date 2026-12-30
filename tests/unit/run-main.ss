;;; The programs of tests/run/main and tests/run/ghc, the GHC side
;;; only: their files are well formed, main's README names each of
;;; main's programs, ghc's SOURCES.tsv has a row for each of ghc's, and
;;; each exports at each of its levels with the installed GHC and the
;;; plugin (no boot store). The markers (.ignore-stdout, .levels,
;;; .ghc-opts) and
;;; the dir rules are checked on fake dirs. Three
;;; shapes in the Core: derived Eq on a sum with fields calls patError
;;; (spec §14 item 29), at -O1 rules give build (item 30), and in
;;; Heads a case-headed app is an arg of another (D255). Then an export
;;; into a path with a space; trunk-units, stamp-problem,
;;; native-libs, main-stubs and build-main-stubs! (with cc) on a fake
;;; store; and tools/trunk-check.ss exits 2 on a problem before any
;;; work.
(import (chezscheme) (tests harness) (tests unit-util)
        (only (tests core-util) read-bytes)
        (only (vhc core read) read-core-file)
        (only (vhc backend imports) name-text)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types core_file) cf:)
        (only (tests trunk) current-key-common package-key-input make-key-input
              key-input-root key-input-runtime key-input-backend key-input-deps
              key-input-errors key-text stamp-path output-lines file-output-lines
              seed-key library-key c-compiler)
        (tests run-main))

(define work "build/test-run-main")

(system (string-append "rm -rf " work " && mkdir -p " work))

;;; parse-exit and parse-args

(check-equal! "exit: 3" 3 (parse-exit "3\n"))
(check-equal! "exit: no newline" 0 (parse-exit "0"))
(check-equal! "exit: 255" 255 (parse-exit "255\n"))
(check-equal! "exit: 256" #f (parse-exit "256\n"))
(check-equal! "exit: empty" #f (parse-exit ""))
(check-equal! "exit: sign" #f (parse-exit "-1\n"))
(check-equal! "exit: space" #f (parse-exit " 1\n"))
(check-equal! "args: none" '() (parse-args (bytevector)))
(check-equal! "args: lines" '("a" "b c" "" "é")
              (parse-args (string->utf8 "a\nb c\n\né\n")))
(check-equal! "args: no last newline" #f (parse-args (string->utf8 "a\nb")))
(check-equal! "args: not UTF-8" #f (parse-args (bytevector 97 255 10)))
(check-equal! "args: NUL" #f (parse-args (bytevector 97 0 10)))

;;; parse-levels and program-name?

(check-equal! "levels: O1" '(("O1" "-O1")) (parse-levels (string->utf8 "O1\n")))
(check-equal! "levels: both" main-levels (parse-levels (string->utf8 "O0\nO1\n")))
(check-equal! "levels: both, O1 first" main-levels
              (parse-levels (string->utf8 "O1\nO0\n")))
(check-equal! "levels: empty" #f (parse-levels (bytevector)))
(check-equal! "levels: O2" #f (parse-levels (string->utf8 "O2\n")))
(check-equal! "levels: no newline" #f (parse-levels (string->utf8 "O1")))
(check-equal! "levels: twice" #f (parse-levels (string->utf8 "O1\nO1\n")))
(check-equal! "levels: an empty line" #f (parse-levels (string->utf8 "O1\n\n")))

(check-equal! "ghc-opts: two" '("-fno-omit-yields" "-dcore-lint")
              (parse-ghc-opts (string->utf8 "-fno-omit-yields\n-dcore-lint\n")))
(check-equal! "ghc-opts: empty" #f (parse-ghc-opts (bytevector)))
(check-equal! "ghc-opts: an empty line" #f (parse-ghc-opts (string->utf8 "-a\n\n")))
(check-equal! "ghc-opts: no newline" #f (parse-ghc-opts (string->utf8 "-a")))
(check-equal! "program names: good" '(#t #t #t #t #t)
              (map program-name? '("Hello" "conc001" "a-b9" "threadstatus-9333"
                                   "T367_letnoescape")))
(check-equal! "program names: bad" '(#f #f #f #f #f #f)
              (map program-name? '("" "9x" "-a" "_a" "a.b" "\x3bb;x")))

;;; The dirs and the markers, on fake dirs

(define fake-main (string-append work "/fake-main"))
(define fake-ghc (string-append work "/fake-ghc"))

(define (write-file! path text)
  (call-with-output-file path (lambda (p) (display text p)) 'replace))

;; Good in fake-main; in fake-ghc conc001, a-b9 (stdout not compared)
;; and levels1 (O1 only, a GHC flag), with the files a dir may have.
(system (string-append "mkdir -p " fake-main " " fake-ghc))
(for-each (lambda (f) (write-file! (car f) (cdr f)))
          `((,(string-append fake-main "/Good.hs") . "")
            (,(string-append fake-main "/Good.stdout") . "")
            (,(string-append fake-main "/README.md") . "")
            (,(string-append fake-ghc "/conc001.hs") . "")
            (,(string-append fake-ghc "/conc001.stdout") . "ok\n")
            (,(string-append fake-ghc "/a-b9.hs") . "")
            (,(string-append fake-ghc "/a-b9.ignore-stdout") . "")
            (,(string-append fake-ghc "/levels1.hs") . "")
            (,(string-append fake-ghc "/levels1.stdout") . "")
            (,(string-append fake-ghc "/levels1.levels") . "O1\n")
            (,(string-append fake-ghc "/levels1.ghc-opts") . "-fno-omit-yields\n")
            (,(string-append fake-ghc "/README.md") . "")
            (,(string-append fake-ghc "/LICENSE") . "")
            (,(string-append fake-ghc "/SOURCES.tsv") . "")))

;; thunk's value, with the fake dirs as the program dirs.
(define (with-fake-dirs thunk)
  (parameterize ([program-dirs (list fake-main fake-ghc)]) (thunk)))

;; program-problems on the fake dirs after changes. A change is
;; (path . text) to write a file, or (path . #f) to delete it. The
;; files are put back after.
(define (problems-with changes)
  (let ([saved (map (lambda (c)
                      (cons (car c)
                            (and (file-exists? (car c))
                                 (utf8->string (read-bytes (car c))))))
                    changes)])
    (define (apply! cs)
      (for-each (lambda (c)
                  (if (cdr c)
                      (write-file! (car c) (cdr c))
                      (when (file-exists? (car c)) (delete-file (car c)))))
                cs))
    (apply! changes)
    (let ([problems (with-fake-dirs program-problems)])
      (apply! saved)
      problems)))

(define (in-ghc f) (string-append fake-ghc "/" f))

(with-fake-dirs
  (lambda ()
    (check-equal! "fake: the programs, main's first"
                  '("Good" "a-b9" "conc001" "levels1")
                  (main-programs))
    (check-equal! "fake: no problem (README.md, LICENSE, SOURCES.tsv are fine)" '()
                  (program-problems))
    (check-equal! "fake: program-dir" (list fake-main fake-ghc)
                  (map program-dir '("Good" "conc001")))
    (check-equal! "fake: program-levels" (list main-levels '(("O1" "-O1")))
                  (map program-levels '("conc001" "levels1")))
    (check-equal! "fake: program-ghc-opts" '(() ("-fno-omit-yields"))
                  (map program-ghc-opts '("conc001" "levels1")))
    (check-equal! "fake: ignore-stdout?" '(#t #f)
                  (map ignore-stdout? '("a-b9" "conc001")))))

(check-equal! "fake: an unknown file"
              (list (string-append (in-ghc "notes.txt") ": unknown file"))
              (problems-with (list (cons (in-ghc "notes.txt") ""))))
(check-equal! "fake: .stdout and .ignore-stdout"
              (list (string-append (in-ghc "conc001")
                                   ": both .stdout and .ignore-stdout"))
              (problems-with (list (cons (in-ghc "conc001.ignore-stdout") ""))))
(check-equal! "fake: a .ignore-stdout not empty"
              (list (string-append (in-ghc "a-b9") ".ignore-stdout: not empty"))
              (problems-with (list (cons (in-ghc "a-b9.ignore-stdout") "x"))))
(check-equal! "fake: neither"
              (list (string-append (in-ghc "conc001") ": no .stdout"))
              (problems-with (list (cons (in-ghc "conc001.stdout") #f))))
(check-equal! "fake: a bad .levels"
              (list (string-append (in-ghc "levels1") ".levels: not O0 or O1 lines,"
                                   " each once, each with a newline"))
              (problems-with (list (cons (in-ghc "levels1.levels") "O2\n"))))
(check-equal! "fake: a .levels with no program"
              (list (string-append (in-ghc "x.levels") ": no x.hs"))
              (problems-with (list (cons (in-ghc "x.levels") "O1\n"))))
(check-equal! "fake: a bad .ghc-opts"
              (list (string-append (in-ghc "levels1") ".ghc-opts: not UTF-8 lines, each a"
                                   " flag with a newline"))
              (problems-with (list (cons (in-ghc "levels1.ghc-opts") "-a\n\n"))))
(check-equal! "fake: a .ghc-opts with no program"
              (list (string-append (in-ghc "x.ghc-opts") ": no x.hs"))
              (problems-with (list (cons (in-ghc "x.ghc-opts") "-a\n"))))
(check-equal! "fake: not a program name"
              (list (string-append (in-ghc "9x.hs") ": not a program name"))
              (problems-with (list (cons (in-ghc "9x.hs") ""))))
(check-equal! "fake: a name in both dirs"
              (list (string-append (in-ghc "conc001") ": named like a program of "
                                   fake-main))
              (problems-with
               (list (cons (string-append fake-main "/conc001.hs") "")
                     (cons (string-append fake-main "/conc001.stdout") ""))))

;; run-problems on a run written by hand into out.
(define fake-out (string-append work "/fake-out"))
(system (string-append "mkdir -p " fake-out))

(define (fake-run-problems p status stdout stderr)
  (write-file! (string-append fake-out "/stdout") stdout)
  (write-file! (string-append fake-out "/stderr") stderr)
  (with-fake-dirs (lambda () (run-problems p status fake-out))))

(check-equal! "fake run: .ignore-stdout, another stdout" '()
              (fake-run-problems "a-b9" 0 "anything\n" ""))
(check-equal! "fake run: .ignore-stdout, a bad status" '("exit status 1, not 0")
              (fake-run-problems "a-b9" 1 "anything\n" ""))
(check-equal! "fake run: .ignore-stdout, stderr" '("stderr differs: boom")
              (fake-run-problems "a-b9" 0 "" "boom\n"))
(check-equal! "fake run: stdout as .stdout" '() (fake-run-problems "conc001" 0 "ok\n" ""))
(check-equal! "fake run: another stdout"
              (list (string-append "stdout differs from " (in-ghc "conc001.stdout")))
              (fake-run-problems "conc001" 0 "no\n" ""))

;;; The set of programs

(define programs (main-programs))
(define main-only (dir-programs main-dir))
(define ghc-only (dir-programs ghc-dir))

(check-equal! "main's programs, then ghc's" programs (append main-only ghc-only))
(check! "at least 20 programs in main" (>= (length main-only) 20))
(check! "at least 62 programs in ghc (batches 1 and 2)" (>= (length ghc-only) 62))
(check-equal! "no problem with the files" '() (program-problems))
(check! "Show and Lists are programs"
        (and (member "Show" programs) (member "Lists" programs) #t))

;; The words of a README table row's last cell (the Program column),
;; split on commas and spaces. The header row gives "Program" and the
;; --- row "---": neither is a program.
(define (row-programs row)
  (let ([cells (filter (lambda (c) (not (string=? (trim c) "")))
                       (split-on #\| row))])
    (if (null? cells)
        '()
        (let ([last (car (last-pair cells))])
          (filter (lambda (w) (not (string=? w "")))
                  (apply append (map (lambda (c) (split-on #\space c))
                                     (split-on #\, last))))))))

;; s split at each c.
(define (split-on c s)
  (let loop ([cs (string->list s)] [cur '()] [acc '()])
    (cond
      [(null? cs) (reverse (cons (list->string (reverse cur)) acc))]
      [(char=? (car cs) c) (loop (cdr cs) '() (cons (list->string (reverse cur)) acc))]
      [else (loop (cdr cs) (cons (car cs) cur) acc)])))

;; s without spaces at either end.
(define (trim s)
  (let loop ([i 0] [j (string-length s)])
    (cond
      [(and (< i j) (char=? (string-ref s i) #\space)) (loop (+ i 1) j)]
      [(and (< i j) (char=? (string-ref s (- j 1)) #\space)) (loop i (- j 1))]
      [else (substring s i j)])))

;; The programs of main no row of the README's table names.
(define (readme-missing text)
  (let* ([rows (filter (lambda (l) (starts-with? l "|")) (split-lines text))]
         [named (apply append (map row-programs rows))])
    (filter (lambda (p) (not (member p named))) main-only)))

(check-equal! "row: last cell" '("ST") (row-programs "| `runST`, ST and IORef | ST |"))
(check-equal! "row: two programs" '("Arith" "Lists")
              (row-programs "| x | Arith, Lists |"))
(check-equal! "row: header" '("Program") (row-programs "| Feature | Program |"))
(check-equal! "readme: named only in a feature cell" '("Hello")
              (filter (lambda (p) (string=? p "Hello"))
                      (readme-missing "| `putStrLn` like Hello | Args |\n")))

(let ([readme (string-append main-dir "/README.md")])
  (check! "README is there" (file-exists? readme))
  (when (file-exists? readme)
    (let ([text (slurp readme)])
      (check-equal! "README's table names every program" '() (readme-missing text))
      ;; Without the Integer row, Integer is missing.
      (check-equal! "README check sees a missing row" '("Integer")
                    (readme-missing
                     (apply string-append
                            (map (lambda (l) (string-append l "\n"))
                                 (filter (lambda (l) (not (ends-with? l "| Integer |")))
                                         (split-lines text)))))))))

;;; tests/run/ghc: its files and SOURCES.tsv

(define sources-header "program\tfiles\tall.T\tentry\tchanges")

;; What is wrong with dir's SOURCES.tsv, as lines (none: '()): the
;; header line, a row for each program of dir in order, 5 fields that
;; are not empty, and files naming the program's .hs.
(define (sources-problems dir)
  (let ([path (string-append dir "/SOURCES.tsv")])
    (if (not (file-exists? path))
        (list (string-append "no " path))
        (let* ([lines (split-lines (slurp path))]
               [rows (if (pair? lines) (map split-tabs (cdr lines)) '())]
               [ps (dir-programs dir)])
          (define (row-problems row)
            (let ([p (car row)])
              (append
               (if (and (= (length row) 5)
                        (for-all (lambda (f) (not (string=? f ""))) row))
                   '()
                   (list (string-append p ": not 5 fields that are not empty")))
               (if (and (>= (length row) 2)
                        (exists (lambda (f) (ends-with? f (string-append "/" p ".hs")))
                                (split-on #\, (cadr row))))
                   '()
                   (list (string-append p ": files has no " p ".hs"))))))
          (append
           (if (and (pair? lines) (string=? (car lines) sources-header))
               '()
               (list "not the header line"))
           (if (equal? (map car rows) ps)
               '()
               (list (string-append "rows " (join-with (map car rows) " ") ", not "
                                    (join-with ps " "))))
           (apply append (map row-problems rows)))))))

(for-each (lambda (f)
            (check! (string-append ghc-dir "/" f " is there")
                    (file-exists? (string-append ghc-dir "/" f))))
          '("README.md" "LICENSE" "SOURCES.tsv"))
(check-equal! "SOURCES.tsv: a row for each program" '() (sources-problems ghc-dir))

(define (fake-sources text)
  (write-file! (in-ghc "SOURCES.tsv") text)
  (with-fake-dirs (lambda () (sources-problems fake-ghc))))

(define (fake-row p files)
  (string-append p "\t" files "\tall.T:1\ttest()\tnone\n"))

(define good-rows
  (string-append (fake-row "a-b9" "t/a-b9.hs") (fake-row "conc001" "t/conc001.hs,t/x")
                 (fake-row "levels1" "t/levels1.hs")))

(check-equal! "fake SOURCES.tsv: good" '()
              (fake-sources (string-append sources-header "\n" good-rows)))
(check-equal! "fake SOURCES.tsv: no header" '("not the header line")
              (fake-sources (string-append "program\tfiles\n" good-rows)))
(check-equal! "fake SOURCES.tsv: a row missing"
              '("rows a-b9 conc001, not a-b9 conc001 levels1")
              (fake-sources (string-append sources-header "\n"
                                           (fake-row "a-b9" "t/a-b9.hs")
                                           (fake-row "conc001" "t/conc001.hs"))))
(check-equal! "fake SOURCES.tsv: an empty field"
              '("a-b9: not 5 fields that are not empty")
              (fake-sources (string-append sources-header "\n"
                                           "a-b9\tt/a-b9.hs\t\ttest()\tnone\n"
                                           (fake-row "conc001" "t/conc001.hs")
                                           (fake-row "levels1" "t/levels1.hs"))))
(check-equal! "fake SOURCES.tsv: files without the .hs"
              '("conc001: files has no conc001.hs")
              (fake-sources (string-append sources-header "\n"
                                           (fake-row "a-b9" "t/a-b9.hs")
                                           (fake-row "conc001" "t/conc001.stdout")
                                           (fake-row "levels1" "t/levels1.hs"))))

;;; Each program, at each of its levels

;; The unit and module of the .vcore at path, as a pair, or #f if
;; it doesn't read.
(define (vcore-unit-module path)
  (let-values ([(v diags) (read-core-file path)])
    (and v
         (let ([h (cf:vcore-header v)])
           (cons (core:header-unit h) (core:header-module h))))))

;; The names the .vcore at path refers to (its extids), as
;; unit:Module.occ.
(define (extid-names path)
  (let-values ([(v diags) (read-core-file path)])
    (if v
        (map (lambda (x) (name-text (core:extid-name x))) (cf:vcore-extids v))
        '())))

;; The modules p must export: Main, and the .hs files of its dir.
(define (wanted-modules p)
  (let ([own (string-append (program-dir p) "/" p)])
    (list-sort string<?
               (cons "Main"
                     (if (file-directory? own)
                         (map path-root
                              (filter (lambda (f) (string=? (path-extension f) "hs"))
                                      (directory-list own)))
                         '())))))

(define pat-error-name "ghc-internal:GHC.Internal.Control.Exception.Base.patError")

(define build-name "ghc-internal:GHC.Internal.Base.build")

;; Is e an app whose head (through apps) is a case?
(define (case-headed? e)
  (and (core:app? e)
       (let ([fn (core:app-fn e)])
         (or (core:case? fn) (case-headed? fn)))))

;; The args of the app e, through apps.
(define (spine-args e)
  (if (core:app? e)
      (append (spine-args (core:app-fn e)) (core:app-args e))
      '()))

;; Is e Heads' shape (D255): a case-headed app with a case-headed app
;; among its args? The inner app is then in an unknown slot.
(define (heads-shape? e)
  (and (case-headed? e) (exists case-headed? (spine-args e))))

;; Does e have Heads' shape somewhere?
(define (has-heads-shape? e)
  (cond
    [(core:app? e)
     (or (heads-shape? e)
         (has-heads-shape? (core:app-fn e))
         (exists has-heads-shape? (core:app-args e)))]
    [(core:lam? e) (has-heads-shape? (core:lam-body e))]
    [(core:let? e)
     (or (exists has-heads-shape? (bind-rhss (core:let-bind e)))
         (has-heads-shape? (core:let-body e)))]
    [(core:case? e)
     (or (has-heads-shape? (core:case-scrut e))
         (exists (lambda (a) (has-heads-shape? (core:alt-rhs a))) (core:case-alts e)))]
    [(core:cast? e) (has-heads-shape? (core:cast-expr e))]
    [else #f]))

(define (bind-rhss b)
  (if (core:nonrec? b)
      (list (core:nonrec-rhs b))
      (map core:def-rhs (core:rec-defs b))))

;; The occs of the nonrec tops of the .vcore at path with Heads'
;; shape, sorted.
(define (heads-shape-tops path)
  (let-values ([(v diags) (read-core-file path)])
    (if v
        (list-sort string<?
                   (map (lambda (b) (core:e-occ (core:id-name (core:nonrec-bndr b))))
                        (filter (lambda (b)
                                  (and (core:nonrec? b)
                                       (has-heads-shape? (core:nonrec-rhs b))))
                                (cf:vcore-binds v))))
        '())))

;; Exports p at level and checks what comes out.
(define (check-export! p level)
  (let ([label (string-append p " at " (car level))]
        [out (string-append work "/" (car level) "/" p "/out/main")])
    (let-values ([(st e paths cmd) (export-main! p level work #f 300 #f)])
      (check-equal! (string-append label ": export") 0 st)
      (unless (= st 0) (printf "~a\n~a" cmd e))
      (for-each (lambda (o)
                  (check! (string-append label ": GHC gets " o) (contains? cmd o)))
                (program-ghc-opts p))
      (let ([ums (map vcore-unit-module paths)]
            [main (string-append out "/Main.vcore")])
        (check! (string-append label ": Main.vcore") (file-exists? main))
        (check-equal! (string-append label ": every .vcore reads, in unit main")
                      (map (lambda (x) "main") paths)
                      (map (lambda (um) (if um (car um) "does not read")) ums))
        (check-equal! (string-append label ": the modules")
                      (wanted-modules p)
                      (list-sort string<? (map (lambda (um) (if um (cdr um) "")) ums)))
        (check-equal! (string-append label ": no .error") '()
                      (filter (lambda (f) (string=? (path-extension f) "error"))
                              (if (file-directory? out) (directory-list out) '())))
        (when (string=? p "Show")
          (check! (string-append label ": derived Eq calls patError")
                  (and (member pat-error-name (extid-names main)) #t)))
        (when (string=? p "Heads")
          (check-equal! (string-append label ": a case-headed app as an arg of one")
                        '("bump" "render") (heads-shape-tops main)))
        (when (and (string=? p "Lists") (string=? (car level) "O1"))
          (check! (string-append label ": rules give build")
                  (and (member build-name (extid-names main)) #t)))))))

(for-each (lambda (level)
            (for-each (lambda (p) (check-export! p level))
                      (filter (lambda (p) (member level (program-levels p))) programs)))
          main-levels)

;;; A work path with a space: the export quotes its paths.

(let-values ([(st e paths cmd)
              (export-main! "Hello" (car main-levels) (string-append work "/a b")
                            #f 300 #f)])
  (check-equal! "a work path with a space: export" 0 st)
  (check-equal! "a work path with a space: Main.vcore"
                (list (string-append work "/a b/O0/Hello/out/main/Main.vcore"))
                paths))

;;; The boot objects on a fake store: trunk-units, stamp-problem and
;;; native-libs

(define boot (string-append work "/boot"))
(define core (string-append boot "/core"))
(define obj (string-append work "/obj"))
(define ov (string-append work "/overlay"))

;; rts has no modules. ghc-internal's unit dir is its name; the others
;; use their id. gi-1 waits for rts-1, so prim-1 goes first: it is
;; ready and has the smallest id. base-1 waits for gi-1.
(system (string-append "mkdir -p " boot "/db " core "/ghc-internal " core "/base-1 "
                       core "/prim-1 " obj "/ghc-internal " obj "/base-1 " obj "/prim-1"))
(write-file! (string-append boot "/db/rts.conf") "name: rts\nid: rts-1\n")
(write-file! (string-append boot "/db/gi.conf")
             "name: ghc-internal\nid: gi-1\nexposed-modules: A\ndepends: rts-1\n")
(write-file! (string-append boot "/db/base.conf")
             "name: base\nid: base-1\nexposed-modules: B\ndepends: gi-1\n")
(write-file! (string-append boot "/db/prim.conf")
             "name: prim\nid: prim-1\nexposed-modules: P\n")

;; Each unit: its module, a .vcore in the store, a .so and .vbi in obj.
(define unit-modules '(("prim-1" . "P") ("ghc-internal" . "A") ("base-1" . "B")))
(for-each (lambda (um)
            (write-file! (string-append core "/" (car um) "/" (cdr um) ".vcore") (cdr um))
            (write-file! (string-append obj "/" (car um) "/" (cdr um) ".so") "so")
            (write-file! (string-append obj "/" (car um) "/" (cdr um) ".vbi") "vbi"))
          unit-modules)

(define (units-or-problem core)
  (let-values ([(units problem) (trunk-units core)]) (or problem units)))

(define (libs-or-problem)
  (let-values ([(libs problem) (native-libs core obj work)]) (or problem libs)))

(check-equal! "trunk-units: deps first, no rts" '("prim-1" "ghc-internal" "base-1")
              (units-or-problem core))
(check! "trunk-units: no db"
        (starts-with? (units-or-problem work) "no package db: "))

;; The stamps trunk-build writes, deps first. overlay: (module sha
;; plugin) for an overlay of base-1's B, or #f.
(define (write-stamps! overlay)
  (let ([common (current-key-common work)])
    (for-each
     (lambda (um)
       (let* ([u (car um)]
              [m (cdr um)]
              [ov? (and overlay (string=? u "base-1"))]
              [ki (package-key-input
                   work common obj
                   (list (list m (if ov? "overlay" "store")
                               (if ov? #f (string-append core "/" u "/" m ".vcore"))))
                   '()
                   (cond [(string=? u "base-1") '("ghc-internal")] [else '()])
                   #f)]
              [ki (if ov?
                      (make-key-input (key-input-root ki) (key-input-runtime ki)
                                      (key-input-backend ki) (caddr overlay)
                                      (key-input-deps ki)
                                      (list (list m "overlay" (cadr overlay)))
                                      (key-input-errors ki))
                      ki)])
         (write-file! (stamp-path obj u)
                      (string-append (key-text ki) (output-lines obj u (list m))))))
     unit-modules)))

;; No overlays, whatever the repo's overlay/ holds. The overlay block
;; below sets its own dir.
(putenv "VHC_OVERLAY_DIR" "")
(check! "stamps: none"
        (contains? (stamp-problem core obj work)
                   "prim-1/trunk-build.stamp: run make trunk-build"))
(write-stamps! #f)
(check-equal! "stamps: current" #f (stamp-problem core obj work))
(write-file! (string-append core "/base-1/B.vcore") "B, changed")
(check! "stamps: a .vcore changed"
        (contains? (stamp-problem core obj work) "base-1/trunk-build.stamp is stale"))
(write-file! (string-append core "/base-1/B.vcore") "B")
(write-file! (string-append obj "/prim-1/P.so") "another so")
(check! "stamps: an output changed"
        (contains? (stamp-problem core obj work) "prim-1/trunk-build.stamp is stale"))
(write-stamps! #f)
(check-equal! "stamps: current again" #f (stamp-problem core obj work))

;; A failed export: trunk-build can't fix it, so the problem says so
;; (not "run make trunk-build"). ghc-internal goes before base-1.
(define a2-error (string-append core "/ghc-internal/A2.error"))
(write-file! a2-error "failed")
(check-equal! "stamps: a .error"
              (string-append "ghc-internal has export errors (" a2-error
                             "): fix the export or add an overlay")
              (stamp-problem core obj work))
(write-file! (string-append core "/ghc-internal/A3.error") "failed")
(check! "stamps: two .error"
        (contains? (stamp-problem core obj work) "/A2.error and 1 more): fix"))
(delete-file (string-append core "/ghc-internal/A3.error"))
(system (string-append "mkdir -p " ov "/ghc-internal"))
(write-file! (string-append ov "/ghc-internal/A2.hs") "")
(putenv "VHC_OVERLAY_DIR" ov)
(check! "stamps: a .error with an overlay is no export error"
        (contains? (stamp-problem core obj work)
                   "ghc-internal/trunk-build.stamp is stale"))
(putenv "VHC_OVERLAY_DIR" "")
(system (string-append "rm -rf " ov "/ghc-internal"))
(delete-file a2-error)
(write-file! (string-append boot "/db/gi.conf")
             "name: ghc-internal\nid: gi-1\nexposed-modules: A A4\ndepends: rts-1\n")
(check-equal! "stamps: a module of the conf with no file"
              (string-append "ghc-internal: A4 is in the conf, but the store has no"
                             " .vcore or .error for it: fix the export")
              (stamp-problem core obj work))
(write-file! (string-append boot "/db/gi.conf")
             "name: ghc-internal\nid: gi-1\nexposed-modules: A\ndepends: rts-1\n")
(check-equal! "stamps: current after the export problems" #f (stamp-problem core obj work))

;; An overlay: its line and the plugin line come from the stamp.
(system (string-append "mkdir -p " ov "/base"))
(write-file! (string-append ov "/base/B.hs") "")
(putenv "VHC_OVERLAY_DIR" ov)
(check! "stamps: a new overlay"
        (contains? (stamp-problem core obj work) "base-1/trunk-build.stamp is stale"))
(write-stamps! '("B" "0123" "4567"))
(check-equal! "stamps: an overlay's sha is the stamp's" #f (stamp-problem core obj work))
(putenv "VHC_OVERLAY_DIR" "")
(check! "stamps: an overlay gone"
        (contains? (stamp-problem core obj work) "base-1/trunk-build.stamp is stale"))
(write-stamps! #f)

;; The C libraries.
(define seed (string-append obj "/libvhcrts.so"))
(define prim-lib (string-append obj "/prim-1/libvhc-prim-1.so"))
(define prim-stamp (string-append obj "/prim-1/libvhc-prim-1.stamp"))

;; Writes the library stamp of prim-1 (no includes, no rts dir, no
;; cbits) with its stub P.capi.c, and the seed's stamp.
(define (write-native-stamps!)
  (write-file! (string-append obj "/libvhcrts.stamp")
               (string-append (seed-key work (c-compiler))
                              (file-output-lines obj '("libvhcrts.so"))))
  (write-file! prim-stamp
               (string-append (library-key work seed (c-compiler) #f '() #f '()
                                           (string-append obj "/prim-1") '("P.capi.c"))
                              (file-output-lines (string-append obj "/prim-1")
                                                 '("libvhc-prim-1.so")))))

(check-equal! "native-libs: no C, no library" '() (libs-or-problem))
(write-file! (string-append obj "/prim-1/P.capi.c") "stub")
(check! "native-libs: a stub and no library"
        (contains? (libs-or-problem)
                   (string-append "no " prim-lib ", but prim-1 has C")))
(write-file! prim-lib "lib")
(check! "native-libs: no seed"
        (contains? (libs-or-problem) (string-append "no " seed ":")))
(write-file! seed "seed")
(write-native-stamps!)
(check-equal! "native-libs: current, absolute"
              (list (string-append (current-directory) "/" prim-lib))
              (libs-or-problem))
(write-file! (string-append obj "/prim-1/P.capi.c") "another stub")
(check! "native-libs: a stub changed"
        (contains? (libs-or-problem) (string-append prim-lib " is stale")))
(write-file! (string-append obj "/prim-1/P.capi.c") "stub")
(check-equal! "native-libs: current again" 1 (length (libs-or-problem)))
(delete-file (string-append obj "/libvhcrts.stamp"))
(check! "native-libs: a stale seed"
        (contains? (libs-or-problem) (string-append seed " is stale")))
(write-native-stamps!)
;; base-1 has a cbits source: it needs its library.
(system (string-append "mkdir -p " boot "/pkg/base/cbits"))
(write-file! (string-append boot "/pkg/base/cbits/b.c") "int b;\n")
(check! "native-libs: cbits and no library"
        (contains? (libs-or-problem) "libvhc-base-1.so, but base-1 has C"))
(system (string-append "rm -rf " boot "/pkg"))

;;; The program's C stubs: main-stubs and build-main-stubs! on the fake
;;; store, with a real seed in its own obj dir.

(define prog-obj (string-append work "/prog/obj"))
(define (in-prog f) (string-append prog-obj "/" f))
(define (abs-path f) (string-append (current-directory) "/" f))

(check-equal! "main-stubs: no obj dir" '() (main-stubs (string-append work "/none")))
(system (string-append "mkdir -p " prog-obj "/main " prog-obj "/lib-1"))
(write-file! (in-prog "main/Main.so") "so")
(check-equal! "main-stubs: none" '() (main-stubs prog-obj))
(for-each (lambda (f) (write-file! (in-prog f) "int x;\n"))
          '("main/Main.capi.c" "main/A.capi.c" "lib-1/L.capi.c" "main/B.c"))
(check-equal! "main-stubs: by unit, then name, absolute"
              (map (lambda (f) (abs-path (in-prog f)))
                   '("lib-1/L.capi.c" "main/A.capi.c" "main/Main.capi.c"))
              (main-stubs prog-obj))
(system (string-append "rm -rf " prog-obj))

(define stub-lib (string-append work "/prog/cstub/libvhc-main.so"))

;; build-main-stubs! with obj, libs and cflags: the library or the
;; problem.
(define (stubs-with-flags obj libs cflags)
  (let-values ([(lib problem)
                (build-main-stubs! core obj work prog-obj stub-lib libs cflags 60)])
    (or problem lib)))

(define (stubs-with obj libs)
  (stubs-with-flags obj libs '()))

(system (string-append "mkdir -p " prog-obj "/main"))
(check-equal! "build-main-stubs!: no stubs"
              '(#f #f #f)
              (let-values ([(lib problem)
                            (build-main-stubs! core obj work prog-obj stub-lib '() '()
                                               60)])
                (list lib problem (file-exists? stub-lib))))

(define cc? (zero? (system "command -v cc >/dev/null 2>&1")))

;; A real seed with its stamp in sobj, and a boot library with
;; stubs_seven, linked to it.
(define sobj (string-append work "/stub-obj"))
(define seven-lib (string-append sobj "/boot/libvhc-boot.so"))

(define (stubs-part!)
  (system (string-append "mkdir -p " sobj "/boot"))
  (write-file! (in-prog "main/Main.capi.c")
               "int cstubs_fake(void);\nint cstubs_fake(void) { return 7; }\n")
  (check! "build-main-stubs!: no seed"
          (contains? (stubs-with sobj '()) "libvhcrts.so: run make trunk-build"))
  (check-equal! "build-main-stubs!: the seed builds" 0
                (system (string-append "sh tools/native-lib.sh seed -o " sobj
                                       "/libvhcrts.so")))
  (write-file! (string-append sobj "/libvhcrts.stamp")
               (string-append (seed-key work (c-compiler))
                              (file-output-lines sobj '("libvhcrts.so"))))
  (check-equal! "build-main-stubs!: built, the given path made absolute"
                (abs-path stub-lib) (stubs-with sobj '()))
  (check! "build-main-stubs!: the library is there" (file-exists? stub-lib))
  ;; A stub that calls a boot library needs it as a --lib.
  (write-file! (string-append sobj "/boot/seven.c")
               "int stubs_seven(void);\nint stubs_seven(void) { return 7; }\n")
  (check-equal! "build-main-stubs!: the boot library builds" 0
                (system (string-append "sh tools/native-lib.sh lib --seed " sobj
                                       "/libvhcrts.so -o " seven-lib " " sobj
                                       "/boot/seven.c")))
  (write-file! (in-prog "main/Main.capi.c")
               (string-append "int stubs_seven(void);\nint cstubs_eight(void);\n"
                              "int cstubs_eight(void) { return stubs_seven() + 1; }\n"))
  (check! "build-main-stubs!: a boot call, no libs"
          (starts-with? (stubs-with sobj '()) "the C stubs: native-lib.sh status 1: "))
  (check-equal! "build-main-stubs!: a boot call, the boot library in libs"
                (abs-path stub-lib) (stubs-with sobj (list seven-lib)))
  (write-file! (in-prog "main/Main.capi.c") "int broken(void) { return }\n")
  (check! "build-main-stubs!: a bad stub"
          (starts-with? (stubs-with sobj '()) "the C stubs: native-lib.sh status 1: "))
  (check-equal! "build-main-stubs!: a bad stub leaves no library" #f
                (file-exists? stub-lib))
  (include-part!))

;; The include dirs: the db's rts dir (its ghcversion.h comes in),
;; the include closure deps first (which.h is in gi-1's dir and in
;; base-1's: gi-1's wins), and a -iquote cflag for a header next to
;; the program. The db's confs are put back after.
(define (include-part!)
  (let* ([inc (string-append (current-directory) "/" work "/inc")]
         [confs (map (lambda (f) (string-append boot "/db/" f))
                     '("rts.conf" "gi.conf" "base.conf"))]
         [saved (map slurp confs)]
         [src (string-append work "/prog/src")])
    (define (header! file lines)
      (write-file! file (apply string-append (map (lambda (l) (string-append l "\n"))
                                                  lines))))
    (system (string-append "mkdir -p " inc "/rts " inc "/gi " inc "/base " src))
    (header! (string-append inc "/rts/ghcversion.h") '("#define FAKE_RTS 1"))
    (header! (string-append inc "/gi/which.h") '("#define WHICH 1"))
    (header! (string-append inc "/base/which.h") '("#define WHICH 2"))
    (header! (string-append inc "/base/base_only.h") '("#define BASE_ONLY 1"))
    (header! (string-append src "/Local.h") '("#define LOCAL 1"))
    (header! (in-prog "main/Main.capi.c")
             '("#include \"which.h\"" "#include \"base_only.h\"" "#include \"Local.h\""
               "#if !FAKE_RTS || WHICH != 1 || !BASE_ONLY || !LOCAL"
               "#error the wrong headers"
               "#endif"
               "int cstubs_inc(void);" "int cstubs_inc(void) { return 0; }"))
    (write-file! (car confs)
                 (string-append "name: rts\nid: rts-1\ninclude-dirs: " inc "/rts\n"))
    (write-file! (cadr confs)
                 (string-append "name: ghc-internal\nid: gi-1\nexposed-modules: A\n"
                                "depends: rts-1\ninclude-dirs: " inc "/gi\n"))
    (write-file! (caddr confs)
                 (string-append "name: base\nid: base-1\nexposed-modules: B\n"
                                "depends: gi-1\ninclude-dirs: " inc "/base\n"))
    (check! "build-main-stubs!: no -iquote, no Local.h"
            (starts-with? (stubs-with sobj '()) "the C stubs: native-lib.sh status 1: "))
    (check-equal! "build-main-stubs!: the rts dir, the closure, -iquote"
                  (abs-path stub-lib)
                  (stubs-with-flags sobj '() (list (string-append "-iquote" src))))
    (for-each write-file! confs saved)))

(if cc?
    (stubs-part!)
    (printf "run-main: no cc on PATH, the stub library checks skipped\n"))

(write-file! (string-append boot "/db/odd.conf")
             "name: odd\nid: odd-1\nexposed-modules: O\n")
(check! "trunk-units: no unit dir"
        (contains? (units-or-problem core) "odd.conf: no unit dir"))
(write-file! (string-append boot "/db/odd.conf")
             "name: odd\nid: odd-1\nexposed-modules: O\ndepends: zz\n")
(check! "trunk-units: an unknown dep"
        (contains? (units-or-problem core) "depends on zz"))
(write-file! (string-append boot "/db/odd.conf")
             "name: odd\nid: ..\nexposed-modules: O\n")
(check! "trunk-units: a bad unit name"
        (contains? (units-or-problem core) "can't be a unit dir"))
(delete-file (string-append boot "/db/odd.conf"))

;;; tools/trunk-check.ss: the problems before any work are exit 2.
;;; make trunk-check runs the real thing.

(define (trunk-check args)
  (run-capture (string-append (scheme-command) " --program tools/trunk-check.ss " args)))

(define (trunk-check-env env args)
  (run-capture (string-append "env " env " " (scheme-command)
                              " --program tools/trunk-check.ss " args)))

(define tc-work (string-append work "/tc"))

;; Runs the tool with args: status 2 and message on stderr. made?: is
;; tc-work there after it (wiped once the db reads)?
(define (check-problem! label args message made?)
  (system (string-append "rm -rf " tc-work))
  (let-values ([(st o e) (trunk-check args)])
    (check-equal! (string-append label ": status 2") 2 st)
    (check! (string-append label ": message") (contains? e message))
    (check-equal! (string-append label ": WORK-DIR made") made? (file-exists? tc-work))))

;; The stubs changed above, and the package stamp covers them.
(write-stamps! #f)
(define stamps (map (lambda (u) (stamp-path obj u)) '("ghc-internal" "base-1" "prim-1")))

(check-problem! "usage" "a b" "usage: trunk-check CORE-DIR OBJ-DIR WORK-DIR" #f)
(check-problem! "no db" (string-append work "/none/core " obj " " tc-work)
                "no package db: " #f)
(check-problem! "WORK-DIR is OBJ-DIR" (string-append core " " obj " " obj)
                "it would be wiped" #f)
(check! "WORK-DIR is OBJ-DIR: OBJ still holds its stamps" (for-all file-exists? stamps))
(check-problem! "WORK-DIR holds the store" (string-append core " " obj " " boot)
                "it would be wiped" #f)
(check! "WORK-DIR holds the store: the store is still there"
        (file-exists? (string-append boot "/db/gi.conf")))
(check-problem! "WORK-DIR inside OBJ-DIR"
                (string-append core " " obj " " obj "/prim-1/w")
                "it would be wiped" #f)
(check! "WORK-DIR inside OBJ-DIR: OBJ still holds its stamps"
        (for-all file-exists? stamps))
(write-file! (string-append core "/base-1/B.vcore") "B, changed")
(check-problem! "a stale stamp" (string-append core " " obj " " tc-work)
                "base-1/trunk-build.stamp is stale" #t)
(write-file! (string-append core "/base-1/B.vcore") "B")
;; Another C compiler: the library's key changes, the package's not.
(system (string-append "rm -rf " tc-work))
(let-values ([(st o e) (trunk-check-env "CC=another-cc"
                                        (string-append core " " obj " " tc-work))])
  (check-equal! "a stale library: status 2" 2 st)
  (check! "a stale library: message" (contains? e "libvhc-prim-1.so is stale")))
(let-values ([(st o e) (trunk-check-env "GHC=false"
                                        (string-append core " " obj " " tc-work))])
  (check-equal! "no GHC: status 2" 2 st)
  (check! "no GHC: the stamps passed" (contains? e "GHC does not run: false")))
(let-values ([(st o e) (trunk-check-env "GHC=/bin/echo"
                                        (string-append core " " obj " " tc-work))])
  (check-equal! "another GHC: status 2" 2 st)
  (check! "another GHC: message" (contains? e ", not 9.14.1")))
;; VHC_PLUGIN picks the plugin, as in trunk-build.
(let-values ([(st o e) (trunk-check-env (string-append "VHC_PLUGIN=" work "/no-plugin.so")
                                        (string-append core " " obj " " tc-work))])
  (check-equal! "VHC_PLUGIN: none there: status 2" 2 st)
  (check! "VHC_PLUGIN: none there: message"
          (contains? e (string-append "/" work "/no-plugin.so (or it is empty)"))))
(write-file! (string-append work "/empty.so") "")
(let-values ([(st o e) (trunk-check-env (string-append "VHC_PLUGIN=" work "/empty.so")
                                        (string-append core " " obj " " tc-work))])
  (check-equal! "VHC_PLUGIN: an empty file: status 2" 2 st)
  (check! "VHC_PLUGIN: an empty file: message"
          (contains? e (string-append "/" work "/empty.so (or it is empty)"))))
(write-file! (string-append work "/a;b.so") "x")
(let-values ([(st o e) (trunk-check-env (string-append "'VHC_PLUGIN=" work "/a;b.so'")
                                        (string-append core " " obj " " tc-work))])
  (check-equal! "VHC_PLUGIN with a ;: status 2" 2 st)
  (check! "VHC_PLUGIN with a ;: message" (contains? e "VHC_PLUGIN must not have ;")))
(write-file! (string-append work "/plugin.so") "x")
(let-values ([(st o e) (trunk-check-env (string-append "GHC=false VHC_PLUGIN=" work
                                                       "/plugin.so")
                                        (string-append core " " obj " " tc-work))])
  (check! "VHC_PLUGIN: a file there passes" (contains? e "GHC does not run: false")))
