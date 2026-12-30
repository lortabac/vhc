;;; The main programs of tests/run/main and tests/run/ghc: ordinary
;;; Haskell with a main :: IO (), run as executables. Each P.hs has
;;; P.stdout (or the marker P.ignore-stdout) and maybe P.stdin, P.exit,
;;; P.stderr, P.args, P.levels, P.ghc-opts; a P/ dir holds its other
;;; modules.
;;; Program names are unique across the dirs. Used by
;;; tools/trunk-check.ss (the VHC side), by tests/unit/run-main.ss
;;; (export only, in make test) and by tests/unit/run-main-ghc.ss (GHC
;;; 9.14.1 natively). See tests/run/main/README.md and
;;; tests/run/ghc/README.md.
(library (tests run-main)
  (export
    ;; Programs and their files
    main-dir ghc-dir program-dirs dir-programs main-programs program-dir program-file
    program-name? program-problems parse-exit expected-exit parse-args program-args
    main-levels parse-levels program-levels ignore-stdout? parse-ghc-opts
    program-ghc-opts
    ;; Export
    export-main!
    ;; Run and compare
    run-command run-problems
    ;; The boot objects
    trunk-units boot-problem stamp-problem native-libs
    ;; The program's C stubs
    main-stubs build-main-stubs!)
  (import (chezscheme) (tests unit-util)
          (only (tests core-util) fixture-name? ghc-export-command ghc-export-command-at
                vcore-files read-bytes)
          (only (tests run-hs) run-capture-in timeout-command)
          (only (tests trunk) unit-dir pkg-unit db-dir db-problem module-packages pkg-name
                real-paths stamp-path current-key-common package-key-input make-key-input
                key-text key-input-root key-input-runtime key-input-backend key-input-deps
                key-input-vcores key-input-errors stamp-matches? output-lines overlay-dir
                include-closure rts-include key-modules key-vcores key-errors module-deps
                overlay-modules seed-path seed-stamp-path seed-outputs library-path
                library-stamp-path library-outputs store-pkg-dir unit-stubs has-c?
                unit-library-key run-cbits-sources native-script c-compiler seed-key
                first-line missing-modules head-lines))

  ;; The program dirs, relative to the repo root.
  (define main-dir "tests/run/main")
  (define ghc-dir "tests/run/ghc")

  ;; The dirs the programs come from, in order. A parameter, so tests
  ;; can use fake dirs.
  (define program-dirs (make-parameter (list main-dir ghc-dir)))

  ;; The extensions of a program's files, besides .hs.
  (define side-exts '("stdout" "stdin" "exit" "stderr" "args" "ignore-stdout" "levels"
                      "ghc-opts"))

  ;; Files a dir may have that are not a program's.
  (define dir-files '("README.md" "LICENSE" "SOURCES.tsv"))

  ;; Is name a program name? An ASCII letter, then letters, digits, _
  ;; and -. GHC's tests have names like conc001 and threadstatus-9333.
  (define (program-name? name)
    (define (letter? c) (or (char<=? #\a c #\z) (char<=? #\A c #\Z)))
    (and (> (string-length name) 0)
         (letter? (string-ref name 0))
         (for-all (lambda (c)
                    (or (letter? c) (char<=? #\0 c #\9) (memv c '(#\_ #\-))))
                  (string->list name))))

  ;; The programs of dir: its .hs files with a program name, sorted.
  (define (dir-programs dir)
    (list-sort string<?
               (map path-root
                    (filter (lambda (f)
                              (and (string=? (path-extension f) "hs")
                                   (program-name? (path-root f))))
                            (directory-list dir)))))

  ;; The programs of every dir, dir by dir.
  (define (main-programs)
    (apply append (map dir-programs (program-dirs))))

  ;; The first dir with p.hs. Raises if there is none.
  (define (program-dir p)
    (or (find (lambda (d) (file-exists? (string-append d "/" p ".hs"))) (program-dirs))
        (error 'program-dir "no such program" p)))

  ;; The path of p's file with extension ext.
  (define (program-file p ext)
    (string-append (program-dir p) "/" p "." ext))

  ;; What is wrong with the files of the program dirs, as lines (none:
  ;; '()), each starting with the dir.
  (define (program-problems)
    (let loop ([dirs (program-dirs)] [before '()] [acc '()])
      (if (null? dirs)
          acc
          (loop (cdr dirs) (append before (list (car dirs)))
                (append acc (dir-problems (car dirs) before))))))

  ;; What is wrong with the files of dir, as lines:
  ;; - a file or dir with no program, a file of an unknown kind;
  ;; - a program named like one of an earlier dir in before (their
  ;;   work dirs would be the same);
  ;; - a program with neither or both of .stdout and .ignore-stdout, a
  ;;   .ignore-stdout that is not empty;
  ;; - a bad .exit, .args, .levels or .ghc-opts;
  ;; - a P/ dir with a file that is not a module, or a module named
  ;;   like a program (the programs of a dir share its search path).
  (define (dir-problems dir before)
    (let ([ps (dir-programs dir)])
      (define (path f) (string-append dir "/" f))
      (define (file p ext) (path (string-append p "." ext)))
      (define (stray f)
        (let ([root (path-root f)] [ext (path-extension f)])
          (cond
            [(starts-with? f ".") #f]
            [(member f dir-files) #f]
            [(file-directory? (path f))
             (if (member f ps) #f (string-append (path f) "/: no " f ".hs"))]
            [(string=? ext "hs")
             (if (program-name? root) #f (string-append (path f) ": not a program name"))]
            [(member ext side-exts)
             (if (member root ps) #f (string-append (path f) ": no " root ".hs"))]
            [else (string-append (path f) ": unknown file")])))
      (define (dir-file p f)
        (let ([mod (string-append (path p) "/" f)])
          (cond
            [(starts-with? f ".") #f]
            [(not (and (string=? (path-extension f) "hs") (fixture-name? (path-root f))))
             (string-append mod ": not a module of " p)]
            [(member (path-root f) ps)
             (string-append mod ": named like a program")]
            [else #f])))
      (define (own-dir-problems p)
        (if (file-directory? (path p))
            (filter string? (map (lambda (f) (dir-file p f))
                                 (list-sort string<? (directory-list (path p)))))
            '()))
      (define (own p)
        (let ([stdout? (file-exists? (file p "stdout"))]
              [ignore? (file-exists? (file p "ignore-stdout"))])
          (append
           (cond
             [(and stdout? ignore?)
              (list (string-append (path p) ": both .stdout and .ignore-stdout"))]
             [(not (or stdout? ignore?)) (list (string-append (path p) ": no .stdout"))]
             [else '()])
           (if (and ignore?
                    (> (bytevector-length (read-bytes (file p "ignore-stdout"))) 0))
               (list (string-append (path p) ".ignore-stdout: not empty"))
               '())
           (cond
             [(find (lambda (d) (file-exists? (string-append d "/" p ".hs"))) before)
              => (lambda (d)
                   (list (string-append (path p) ": named like a program of " d)))]
             [else '()])
           (if (and (file-exists? (file p "exit"))
                    (not (parse-exit (slurp (file p "exit")))))
               (list (string-append (path p) ".exit: not a status from 0 to 255"))
               '())
           (if (and (file-exists? (file p "args"))
                    (not (parse-args (read-bytes (file p "args")))))
               (list (string-append (path p)
                                    ".args: not UTF-8 lines, each with a newline"))
               '())
           (if (and (file-exists? (file p "levels"))
                    (not (parse-levels (read-bytes (file p "levels")))))
               (list (string-append (path p) ".levels: not O0 or O1 lines, each once,"
                                    " each with a newline"))
               '())
           (if (and (file-exists? (file p "ghc-opts"))
                    (not (parse-ghc-opts (read-bytes (file p "ghc-opts")))))
               (list (string-append (path p) ".ghc-opts: not UTF-8 lines, each a flag"
                                    " with a newline"))
               '()))))
      (append (filter string? (map stray (list-sort string<? (directory-list dir))))
              (apply append (map own ps))
              (apply append (map own-dir-problems ps)))))

  ;; The status in a .exit's text: a decimal from 0 to 255 and a
  ;; newline. #f if it is not that.
  (define (parse-exit text)
    (let* ([n (string-length text)]
           [digits (if (and (> n 0) (char=? (string-ref text (- n 1)) #\newline))
                       (substring text 0 (- n 1))
                       text)])
      (and (> (string-length digits) 0)
           (for-all char-numeric? (string->list digits))
           (let ([v (string->number digits 10)])
             (and v (<= 0 v 255) v)))))

  ;; The exit status p must give: its .exit, else 0. Raises on a bad
  ;; .exit.
  (define (expected-exit p)
    (let ([path (program-file p "exit")])
      (if (file-exists? path)
          (or (parse-exit (slurp path)) (error 'expected-exit "bad .exit" path))
          0)))

  ;; The arguments in a .args's bytes: one per line, each line ends
  ;; with a newline. An empty line is an empty argument. #f if the
  ;; bytes are not UTF-8, the last line has no newline, or an argument
  ;; holds a NUL (argv can't).
  (define (parse-args bytes)
    (let* ([text (utf8->string bytes)]
           [n (string-length text)])
      (and (bytevector=? (string->utf8 text) bytes)
           (or (= n 0) (char=? (string-ref text (- n 1)) #\newline))
           (not (memv #\nul (string->list text)))
           (split-lines text))))

  ;; The arguments p gets: its .args, else none. Raises on a bad .args.
  (define (program-args p)
    (let ([path (program-file p "args")])
      (if (file-exists? path)
          (or (parse-args (read-bytes path)) (error 'program-args "bad .args" path))
          '())))

  ;; The levels: a tag and GHC's flags. Rules are on at -O1.
  (define main-levels '(("O0" "-O0") ("O1" "-O1")))

  ;; The levels in a .levels's bytes: one or more lines, each O0 or O1
  ;; with a newline, none twice. Returns their entries of main-levels,
  ;; in main-levels' order. #f if it is not that.
  (define (parse-levels bytes)
    (let* ([text (utf8->string bytes)]
           [n (string-length text)]
           [tags (split-lines text)])
      (and (> n 0)
           (char=? (string-ref text (- n 1)) #\newline)
           (for-all (lambda (t) (assoc t main-levels)) tags)
           (= (length tags) (length (remove-duplicates tags)))
           (filter (lambda (l) (member (car l) tags)) main-levels))))

  ;; xs without repeats.
  (define (remove-duplicates xs)
    (fold-right (lambda (x acc) (if (member x acc) acc (cons x acc))) '() xs))

  ;; The levels p runs at: its .levels, else main-levels. Raises on a
  ;; bad .levels.
  (define (program-levels p)
    (let ([path (program-file p "levels")])
      (if (file-exists? path)
          (or (parse-levels (read-bytes path)) (error 'program-levels "bad .levels" path))
          main-levels)))

  ;; The GHC flags in a .ghc-opts's bytes: one per line, as .args, but
  ;; at least one and none empty. #f if it is not that.
  (define (parse-ghc-opts bytes)
    (let ([opts (parse-args bytes)])
      (and opts
           (pair? opts)
           (for-all (lambda (o) (> (string-length o) 0)) opts)
           opts)))

  ;; The GHC flags p is built with: its .ghc-opts, else none. Both
  ;; builds use them: the export here and run-main-ghc.ss's native one.
  ;; Raises on a bad .ghc-opts.
  (define (program-ghc-opts p)
    (let ([path (program-file p "ghc-opts")])
      (if (file-exists? path)
          (or (parse-ghc-opts (read-bytes path))
              (error 'program-ghc-opts "bad .ghc-opts" path))
          '())))

  ;; Does p have the marker .ignore-stdout? Then its stdout is not
  ;; compared.
  (define (ignore-stdout? p)
    (file-exists? (program-file p "ignore-stdout")))

  ;; Exports program p at level (an entry of main-levels). Returns the
  ;; exit status, stderr, the .vcore paths it wrote and the command.
  ;; The .vcore go in work/<tag>/<P>/out, GHC's files in
  ;; work/<tag>/<P>/ghc; work is relative to the repo root. db: #f for
  ;; GHC's own dbs, else a package db to use alone. GHC gets secs
  ;; seconds. plugin: #f for build/plugin's, else its absolute path.
  ;; p's .ghc-opts go after the level's flags.
  (define (export-main! p level work db secs plugin)
    (let* ([dir (string-append work "/" (car level) "/" p)]
           [out (string-append dir "/out")]
           [src (program-dir p)]
           [own (string-append src "/" p)]
           [flags (append (cdr level)
                          (program-ghc-opts p)
                          (if (file-directory? own) (list (string-append "-i" own)) '())
                          (if db (list "-clear-package-db" "-package-db" db) '()))]
           [ghc (if plugin
                    (ghc-export-command-at plugin src p out (string-append dir "/ghc")
                                           flags)
                    (ghc-export-command src p out (string-append dir "/ghc") flags))]
           [cmd (string-append (timeout-command) " " (number->string secs) " " ghc)])
      (system (string-append "rm -rf " (sh-quote dir) " && mkdir -p " (sh-quote out)))
      (let-values ([(status o e) (run-capture-in dir cmd)])
        (values status e
                (map (lambda (r) (string-append out "/" r)) (vcore-files out))
                cmd))))

  ;; path made absolute, from the current dir.
  (define (absolute path)
    (if (starts-with? path "/") path (string-append (current-directory) "/" path)))

  ;; The sh command that runs exe as program p: in dir cwd, under
  ;; timeout secs, with an empty environment but LC_ALL=C.UTF-8, p's
  ;; .args, p's .stdin through a pipe (else /dev/null), stdout and
  ;; stderr into the files stdout and stderr of dir out. Its status is
  ;; the program's (124 or 137 on a timeout). The empty environment is
  ;; fine for the C libraries: each one has a RUNPATH to the dirs of
  ;; the libraries it needs.
  (define (run-command p exe cwd secs out)
    (let* ([stdin (program-file p "stdin")]
           [piped? (file-exists? stdin)]
           [o (absolute out)])
      (string-append
       "cd " (sh-quote (absolute cwd)) " && "
       (if piped? (string-append "cat " (sh-quote (absolute stdin)) " | ") "")
       (timeout-command) " " (number->string secs)
       " env -i LC_ALL=C.UTF-8 " (sh-quote (absolute exe))
       (apply string-append (map (lambda (a) (string-append " " (sh-quote a)))
                                 (program-args p)))
       (if piped? "" " </dev/null")
       " >" (sh-quote (string-append o "/stdout"))
       " 2>" (sh-quote (string-append o "/stderr")))))

  ;; How a run of p differs from what it must give, as lines (none:
  ;; '()). status is the run's, out the dir with its stdout and
  ;; stderr. No .stderr means stderr must be empty. With .ignore-stdout,
  ;; stdout is not compared. A missing output file is a problem too.
  (define (run-problems p status out)
    (let ([want-err (if (file-exists? (program-file p "stderr"))
                        (read-bytes (program-file p "stderr"))
                        (bytevector))]
          [out-file (string-append out "/stdout")]
          [err-file (string-append out "/stderr")])
      (append
       (cond
         [(ignore-stdout? p) '()]
         [(not (file-exists? out-file)) (list (string-append "no " out-file))]
         [(bytevector=? (read-bytes out-file) (read-bytes (program-file p "stdout"))) '()]
         [else (list (string-append "stdout differs from " (program-file p "stdout")))])
       (if (= status (expected-exit p))
           '()
           (list (format "exit status ~a, not ~a" status (expected-exit p))))
       (cond
         [(not (file-exists? err-file)) (list (string-append "no " err-file))]
         [(bytevector=? (read-bytes err-file) want-err) '()]
         [else
          (list (string-append "stderr differs: "
                               (first-line (utf8->string (read-bytes err-file)))))]))))

  ;;; The boot objects

  ;; The boot db: all the packages of core/../db, and those with modules
  ;; in trunk-build's order. Returns both lists and #f, or '() '() and
  ;; the problem (no db, a bad conf, an unknown dep, a cycle, a bad unit
  ;; name, no unit dir).
  (define (boot-packages core)
    (let ([db (db-dir core)])
      (cond
        [(db-problem db) => (lambda (p) (values '() '() p))]
        [else (module-packages core db)])))

  ;; The problem with the boot db, as boot-packages, or #f.
  (define (boot-problem core)
    (let-values ([(all pkgs problem) (boot-packages core)])
      problem))

  ;; The units of the packages with modules, deps first, and #f; or '()
  ;; and the problem (as boot-packages).
  (define (trunk-units core)
    (let-values ([(all pkgs problem) (boot-packages core)])
      (values (map (lambda (p) (pkg-unit core p)) pkgs) problem)))

  ;;; Package stamps

  ;; The problem with the package stamps in obj, or #f. Each package
  ;; with modules must have no failed export (export-problem) and its
  ;; trunk-build.stamp, and the stamp must be the key trunk-build would
  ;; compute now, followed by the current output lines (Note [Package
  ;; stamp] in tools/trunk-build.ss). An overlay module's line and the
  ;; plugin line are taken from the stamp: checking them would mean
  ;; exporting the overlay again. Which modules have an overlay is
  ;; checked. sha256sum's output goes through work's capture files.
  (define (stamp-problem core obj work)
    (let-values ([(all pkgs problem) (boot-packages core)])
      (or problem
          (let ([common (current-key-common work)])
            (exists (lambda (p) (package-stamp-problem core obj work common pkgs p))
                    pkgs)))))

  ;; The problem with p's stamp, or #f. pkgs are the packages with
  ;; modules.
  (define (package-stamp-problem core obj work common pkgs p)
    (let ([stamp (stamp-path obj (pkg-unit core p))])
      (cond
        [(export-problem core p) => (lambda (problem) problem)]
        [(not (file-exists? stamp))
         (string-append "no " stamp ": run make trunk-build")]
        [(stamp-current? core obj work common pkgs p stamp) #f]
        [else
         (string-append stamp " is stale (the store, an overlay or the build changed):"
                        " run make trunk-build")])))

  ;; The problem when the store's export of p failed, or #f: a .error
  ;; module with no overlay, or a module of the conf with no file. Such
  ;; a package is never ok in trunk-build: it gets no C library and its
  ;; dependents are skipped. Running trunk-build again won't help.
  (define (export-problem core p)
    (let ([dir (unit-dir core p)]
          [unit (pkg-unit core p)])
      (let-values ([(vcores errors)
                    (key-modules dir (overlay-modules (overlay-dir) (pkg-name p)))])
        (let ([missing (missing-modules p (append vcores errors))])
          (cond
            [(pair? errors)
             (string-append unit " has export errors (" dir "/" (car errors) ".error"
                            (if (pair? (cdr errors))
                                (string-append " and "
                                               (number->string (length (cdr errors)))
                                               " more")
                                "")
                            "): fix the export or add an overlay")]
            [(pair? missing)
             (string-append unit ": " (car missing) " is in the conf, but the store has"
                            " no .vcore or .error for it: fix the export")]
            [else #f])))))

  ;; Is p's stamp the key followed by the output lines?
  (define (stamp-current? core obj work common pkgs p stamp)
    (let* ([unit (pkg-unit core p)]
           [dir (unit-dir core p)]
           [lines (map (lambda (l) (words-of l)) (split-lines (slurp stamp)))]
           [ovs (overlay-modules (overlay-dir) (pkg-name p))])
      (let-values ([(vcores errors) (key-modules dir ovs)])
        (let ([ki (package-key-input
                   work common obj
                   (key-vcores dir ovs '() vcores)
                   (key-errors dir errors)
                   (map (lambda (d) (pkg-unit core d)) (module-deps pkgs p))
                   #f)])
          (stamp-matches? stamp (key-text (with-stamp-lines ki lines (pair? ovs)))
                          (output-lines obj unit vcores))))))

  ;; ki with the overlay shas (#f in ki) and, when overlay? is true,
  ;; the plugin taken from the stamp's lines (each a list of words).
  ;; A line that is not there gives "missing", so the key won't match.
  (define (with-stamp-lines ki lines overlay?)
    (define (stamp-value pred n)
      (let ([l (find pred lines)])
        (if l (list-ref l n) "missing")))
    (make-key-input
     (key-input-root ki) (key-input-runtime ki) (key-input-backend ki)
     (and overlay?
          (stamp-value (lambda (l) (and (= (length l) 2) (string=? (car l) "plugin"))) 1))
     (key-input-deps ki)
     (map (lambda (v)
            (if (caddr v)
                v
                (list (car v) (cadr v)
                      (stamp-value (lambda (l)
                                     (and (= (length l) 4) (string=? (car l) "vcore")
                                          (string=? (cadr l) (car v))
                                          (string=? (caddr l) "overlay")))
                                   3))))
          (key-input-vcores ki))
     (key-input-errors ki)))

  ;; The words of a stamp line, split on spaces.
  (define (words-of l)
    (let loop ([cs (string->list l)] [w '()] [acc '()])
      (define (flush) (if (null? w) acc (cons (list->string (reverse w)) acc)))
      (cond
        [(null? cs) (reverse (flush))]
        [(char=? (car cs) #\space) (loop (cdr cs) '() (flush))]
        [else (loop (cdr cs) (cons (car cs) w) acc)])))

  ;;; C libraries

  ;; The --native libraries of a program linked against obj, in load
  ;; order, as absolute paths, and #f; or '() and the problem. For each
  ;; package with modules, deps first: a unit with C (a .capi.c stub in
  ;; obj/<unit>, or a cbits file that native-lib.sh sources lists) must
  ;; have obj/<unit>/libvhc-<unit>.so, and its stamp must be the key
  ;; trunk-build would compute now (Note [C libraries] in
  ;; tools/trunk-build.ss). A unit with no C gives none. When there is
  ;; a library, the seed obj/libvhcrts.so must be there with a current
  ;; stamp. sha256sum's and native-lib.sh's output go through work's
  ;; capture files.
  (define (native-libs core obj work)
    (let-values ([(all pkgs problem) (boot-packages core)])
      (if problem
          (values '() problem)
          (let ([boot (car (real-paths (list (string-append core "/.."))))])
            (let loop ([ps pkgs] [acc '()])
              (if (null? ps)
                  (let ([libs (reverse acc)])
                    (values libs (and (pair? libs) (seed-problem obj work))))
                  (let-values ([(lib problem) (unit-library core obj work boot all
                                                            (car ps))])
                    (cond
                      [problem (values '() problem)]
                      [lib (loop (cdr ps) (cons lib acc))]
                      [else (loop (cdr ps) acc)]))))))))

  ;; p's library as an absolute path (#f: no C) and #f; or #f and the
  ;; problem.
  (define (unit-library core obj work boot all p)
    (let* ([unit (pkg-unit core p)]
           [lib (library-path obj unit)]
           [seed (seed-path obj)]
           [pkg-dir (store-pkg-dir boot p)]
           [capi (unit-stubs obj unit)])
      (let-values ([(sources problem) (cbits-sources work pkg-dir)])
        (cond
          [problem (values #f problem)]
          [(not (has-c? capi sources)) (values #f #f)]
          [(not (file-exists? lib))
           (values #f (string-append "no " lib ", but " unit
                                     " has C: run make trunk-build"))]
          ;; The library's key has the seed's sha.
          [(not (file-exists? seed))
           (values #f (string-append "no " seed ": run make trunk-build"))]
          [(stamp-matches? (library-stamp-path obj unit)
                           (unit-library-key work obj unit
                                             (c-compiler) (rts-include all)
                                             (include-closure all p)
                                             (and (pair? sources) pkg-dir) sources capi)
                           (library-outputs obj unit))
           (values (absolute lib) #f)]
          [else
           (values #f (string-append lib " is stale (its stamp is not the current key):"
                                     " run make trunk-build"))]))))

  ;; The cbits files of pkg-dir that native-lib.sh compiles (its sources
  ;; mode), and #f; or '() and the problem. No dir: none. Its output
  ;; goes through work's capture files.
  (define (cbits-sources work pkg-dir)
    (let ([err (string-append work "/capture-err.txt")])
      (let-values ([(sources st)
                    (run-cbits-sources pkg-dir 120 (string-append work "/capture-out.txt")
                                       err)])
        (if (= st 0)
            (values sources #f)
            (values '() (string-append native-script " sources --pkg " pkg-dir
                                       ": status " (number->string st) ": "
                                       (slurp err)))))))

  ;; The problem with the seed obj/libvhcrts.so, or #f.
  (define (seed-problem obj work)
    (let ([seed (seed-path obj)])
      (cond
        [(not (file-exists? seed))
         (string-append "no " seed ": run make trunk-build")]
        [(stamp-matches? (seed-stamp-path obj) (seed-key work (c-compiler))
                         (seed-outputs obj))
         #f]
        [else (string-append seed " is stale: run make trunk-build")])))

  ;;; The program's C stubs

  #| Note [Program stubs]

  vhc-backend writes a program's capi wrappers and export stubs into
  PROG-OBJ/<unit>/*.capi.c (unit main, and a cabal library's unit).
  Without their library, the first capi call is "unresolved foreign
  symbol vhc_capi_main_...", and C can't call an export. So each
  tool that links a program (trunk-check, and trunk-hc and
  trunk-cabal through tools/trunk-native.ss --stubs) builds a library
  LIB from them, and gives it as the first --native, before the boot
  libraries. The exe loads LIB by absolute path, so LIB must stay
  after the link: it goes next to the program's obj dir, not in it.

  The command is

    native-lib.sh lib --seed OBJ/libvhcrts.so [--rts-include RTS]
      [-I DIR]... [--lib BOOTLIB]... [--cflag FLAG]... -o LIB -- STUB...

  - The seed: an export stub calls errorBelch, and native-lib.sh
    links with --no-undefined.
  - RTS: the db's rts include dir, as trunk-build passes. Without it
    native-lib.sh would ask whatever ghc-pkg is on PATH.
  - The -I dirs: the include closure of each package with modules,
    deps first, no repeats. So a capi header of a boot package
    (HsBase.h) is found.
  - The --lib files: the boot libraries (native-libs). LIB gets
    DT_NEEDED on them, so a capi import of a function of a boot
    package's cbits resolves at load, as in GHC.
  - The --cflag flags: the caller's. GHC compiles a stub with
    -iquote for the module's source dir, the user's -I dirs and the
    -optc flags; the callers pass what they know of these.
  No stamp: the callers wipe the dir each run, and a build takes
  well under a second.
  |#

  ;; The C stubs vhc-backend wrote into prog-obj, as absolute paths:
  ;; prog-obj/<unit>/*.capi.c, sorted by unit, then by name. The unit
  ;; is main, but a cabal project's library has its own. None: '().
  (define (main-stubs prog-obj)
    (define (unit-stubs-of u)
      (let ([d (string-append prog-obj "/" u)])
        (if (file-directory? d)
            (map (lambda (f) (absolute (string-append d "/" f)))
                 (filter (lambda (f) (ends-with? f ".capi.c"))
                         (list-sort string<? (directory-list d))))
            '())))
    (if (file-directory? prog-obj)
        (apply append (map unit-stubs-of (list-sort string<? (directory-list prog-obj))))
        '()))

  ;; Builds the library lib from the program's stubs (main-stubs of
  ;; prog-obj) with native-lib.sh, capped at secs. lib links against
  ;; libs, the boot libraries (native-libs); cflags go to cc. Returns
  ;; lib as an absolute path and #f; #f #f when there are no stubs; or
  ;; #f and the problem. See Note [Program stubs].
  (define (build-main-stubs! core obj work prog-obj lib libs cflags secs)
    (let ([stubs (main-stubs prog-obj)])
      (if (null? stubs)
          (values #f #f)
          (let-values ([(all pkgs problem) (boot-packages core)])
            (cond
              [problem (values #f problem)]
              [(seed-problem obj work) => (lambda (p) (values #f p))]
              [else
               (let ([cmd (stubs-command obj all pkgs lib libs cflags stubs secs)])
                 (run-stubs-lib! work cmd lib secs))])))))

  ;; The native-lib.sh command of build-main-stubs!, capped at secs.
  (define (stubs-command obj all pkgs lib libs cflags stubs secs)
    (let ([rts (rts-include all)]
          [incs (fold-left (lambda (acc p)
                             (append acc (filter (lambda (d) (not (member d acc)))
                                                 (include-closure all p))))
                           '()
                           pkgs)])
      (define (words flag xs)
        (apply string-append (map (lambda (x) (string-append " " flag (sh-quote x))) xs)))
      (string-append (timeout-command) " " (number->string secs) " sh " native-script
                     " lib --seed " (sh-quote (seed-path obj))
                     (if rts (string-append " --rts-include " (sh-quote rts)) "")
                     (words "-I " incs) (words "--lib " libs) (words "--cflag " cflags)
                     " -o " (sh-quote lib) " --" (words "" stubs))))

  ;; Runs cmd, which builds lib under a cap of secs, through work's
  ;; capture files. lib is deleted first: native-lib.sh keeps the old
  ;; file when it fails.
  (define (run-stubs-lib! work cmd lib secs)
    (when (file-exists? lib) (delete-file lib))
    (system (string-append "mkdir -p " (sh-quote (path-parent lib))))
    (let-values ([(st o e) (run-capture-in work cmd)])
      (if (and (= st 0) (file-exists? lib))
          (values (absolute lib) #f)
          (values #f (string-append "the C stubs: native-lib.sh status "
                                    (number->string st)
                                    (if (memv st '(124 137))
                                        (string-append " (a timeout: the cap is "
                                                       (number->string secs) " s)")
                                        "")
                                    ": " (head-lines e 10)))))))
