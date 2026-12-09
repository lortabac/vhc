;;; The main programs of tests/run/main: ordinary Haskell with a
;;; main :: IO (), run as executables. Each P.hs has P.stdout and maybe
;;; P.stdin, P.exit, P.stderr, P.args; a P/ dir holds its other
;;; modules. Used by tools/trunk-check.ss (the VHC side), by
;;; tests/unit/run-main.ss (export only, in make test) and by
;;; tests/unit/run-main-ghc.ss (GHC 9.14.1 natively). See
;;; tests/run/main/README.md.
(library (tests run-main)
  (export
    ;; Programs and their files
    main-dir main-programs program-problems parse-exit expected-exit
    parse-args program-args main-levels
    ;; Export
    export-main!
    ;; Run and compare
    run-command run-problems
    ;; The boot objects
    trunk-units stamp-problem native-libs)
  (import (chezscheme) (tests unit-util)
          (only (tests core-util) fixture-name? ghc-export-command vcore-files read-bytes)
          (only (tests run-hs) run-capture-in sh-quote timeout-command)
          (only (tests trunk) read-db package-order pkg-external? unit-dir unit-name-ok?
                pkg-conf pkg-id pkg-name pkg-depends real-paths names-with-ext stamp-path
                current-key-common package-key-input make-key-input key-text
                key-input-root key-input-runtime key-input-backend key-input-plugin
                key-input-deps key-input-vcores key-input-errors stamp-matches?
                output-lines file-output-lines overlay-dir include-closure rts-include
                native-script c-compiler library-key seed-key)
          (only (vhc cli) condition->string))

  ;; The programs, relative to the repo root.
  (define main-dir "tests/run/main")

  ;; The extensions of a program's files, besides .hs.
  (define side-exts '("stdout" "stdin" "exit" "stderr" "args"))

  ;; The path of p's file with extension ext.
  (define (program-file p ext)
    (string-append main-dir "/" p "." ext))

  ;; The program names: the .hs files of main-dir with a module-like
  ;; name, sorted.
  (define (main-programs)
    (list-sort string<?
               (map path-root
                    (filter (lambda (f)
                              (and (string=? (path-extension f) "hs")
                                   (fixture-name? (path-root f))))
                            (directory-list main-dir)))))

  ;; What is wrong with the files of main-dir, as lines (none: '()): a
  ;; file or dir with no program, a file of an unknown kind, a program
  ;; with no .stdout, a bad .exit or .args, a P/ dir with a file that
  ;; is not a module or a module named like a program (all programs
  ;; share the search path tests/run/main).
  (define (program-problems)
    (let ([ps (main-programs)])
      (define (stray f)
        (let ([root (path-root f)] [ext (path-extension f)])
          (cond
            [(starts-with? f ".") #f]
            [(string=? f "README.md") #f]
            [(file-directory? (string-append main-dir "/" f))
             (if (member f ps) #f (string-append f "/: no " f ".hs"))]
            [(string=? ext "hs")
             (if (fixture-name? root) #f (string-append f ": not a module name"))]
            [(member ext side-exts)
             (if (member root ps) #f (string-append f ": no " root ".hs"))]
            [else (string-append f ": unknown file")])))
      (define (dir-file p f)
        (let ([path (string-append p "/" f)])
          (cond
            [(starts-with? f ".") #f]
            [(not (and (string=? (path-extension f) "hs") (fixture-name? (path-root f))))
             (string-append path ": not a module of " p)]
            [(member (path-root f) ps)
             (string-append path ": named like a program")]
            [else #f])))
      (define (dir-problems p)
        (let ([own (string-append main-dir "/" p)])
          (if (file-directory? own)
              (filter string? (map (lambda (f) (dir-file p f))
                                   (list-sort string<? (directory-list own))))
              '())))
      (define (own p)
        (append
         (if (file-exists? (program-file p "stdout"))
             '()
             (list (string-append p ": no .stdout")))
         (if (and (file-exists? (program-file p "exit"))
                  (not (parse-exit (slurp (program-file p "exit")))))
             (list (string-append p ".exit: not a status from 0 to 255"))
             '())
         (if (and (file-exists? (program-file p "args"))
                  (not (parse-args (read-bytes (program-file p "args")))))
             (list (string-append p ".args: not UTF-8 lines, each with a newline"))
             '())))
      (append (filter string? (map stray (list-sort string<? (directory-list main-dir))))
              (apply append (map own ps))
              (apply append (map dir-problems ps)))))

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

  ;; Exports program p at level (an entry of main-levels). Returns the
  ;; exit status, stderr, the .vcore paths it wrote and the command.
  ;; The .vcore go in work/<tag>/<P>/out, GHC's files in
  ;; work/<tag>/<P>/ghc; work is relative to the repo root. db: #f for
  ;; GHC's own dbs, else a package db to use alone. GHC gets secs
  ;; seconds.
  (define (export-main! p level work db secs)
    (let* ([dir (string-append work "/" (car level) "/" p)]
           [out (string-append dir "/out")]
           [own (string-append main-dir "/" p)]
           [flags (append (cdr level)
                          (if (file-directory? own) (list (string-append "-i" own)) '())
                          (if db (list "-clear-package-db" "-package-db" db) '()))]
           [ghc (ghc-export-command main-dir p out (string-append dir "/ghc") flags)]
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
  ;; the program's (124 or 137 on a timeout).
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
  ;; stderr. No .stderr means stderr must be empty. A missing output
  ;; file is a problem too.
  (define (run-problems p status out)
    (let ([want-err (if (file-exists? (program-file p "stderr"))
                        (read-bytes (program-file p "stderr"))
                        (bytevector))]
          [out-file (string-append out "/stdout")]
          [err-file (string-append out "/stderr")])
      (append
       (cond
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

  ;; The first line of text.
  (define (first-line text)
    (let ([ls (split-lines text)])
      (if (null? ls) "" (car ls))))

  ;;; The boot objects

  ;; The boot db: all the packages of core/../db, and those with modules
  ;; in trunk-build's order. Returns both lists and #f, or '() '() and
  ;; the problem (no db, a bad conf, an unknown dep, a cycle, a bad unit
  ;; name, no unit dir).
  (define (boot-packages core)
    (let ([db (string-append core "/../db")])
      (if (and (file-directory? db)
               (exists (lambda (f) (ends-with? f ".conf")) (directory-list db)))
          (let-values ([(all problem) (read-db-or-problem db)])
            (if problem
                (values '() '() problem)
                (boot-order core all)))
          (values '() '() (string-append "no package db: " db " has no .conf")))))

  ;; read-db's packages and #f, or '() and the problem. read-db raises
  ;; on a bad conf, so its message is the problem.
  (define (read-db-or-problem db)
    (guard (c [else (values '() (condition->string c))])
      (values (read-db db) #f)))

  ;; boot-packages once the db is read: all is every package.
  (define (boot-order core all)
    (let-values ([(order problem) (package-order all)])
      (if problem
          (values '() '() problem)
          (let* ([pkgs (filter (lambda (p) (not (pkg-external? p))) order)]
                 [bad (find (lambda (p) (not (and (unit-name-ok? (pkg-id p))
                                                  (unit-name-ok? (pkg-name p)))))
                            pkgs)]
                 [missing (find (lambda (p) (not (unit-dir core p))) pkgs)])
            (cond
              [bad
               (values '() '()
                       (string-append (pkg-conf bad)
                                      ": the id or name can't be a unit dir: "
                                      (pkg-id bad) ", " (pkg-name bad)))]
              [missing
               (values '() '()
                       (string-append (pkg-conf missing) ": no unit dir: neither "
                                      core "/" (pkg-id missing) " nor "
                                      core "/" (pkg-name missing)))]
              [else (values all pkgs #f)])))))

  ;; The unit of p: the name of its unit dir under core.
  (define (pkg-unit core p)
    (path-last (unit-dir core p)))

  ;; The units of the packages with modules, deps first, and #f; or '()
  ;; and the problem (as boot-packages).
  (define (trunk-units core)
    (let-values ([(all pkgs problem) (boot-packages core)])
      (values (map (lambda (p) (pkg-unit core p)) pkgs) problem)))

  ;; Is s one of xs?
  (define (string-in? s xs)
    (if (memp (lambda (x) (string=? x s)) xs) #t #f))

  ;;; Package stamps

  ;; The problem with the package stamps in obj, or #f. Each package
  ;; with modules must have its trunk-build.stamp, and the stamp must
  ;; be the key trunk-build would compute now, followed by the current
  ;; output lines (Note [Package stamp] in tools/trunk-build.ss). An
  ;; overlay module's line and the plugin line are taken from the
  ;; stamp: checking them would mean exporting the overlay again. Which
  ;; modules have an overlay is checked. sha256sum's output goes
  ;; through work's capture files.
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
        [(not (file-exists? stamp))
         (string-append "no " stamp ": run make trunk-build")]
        [(stamp-current? core obj work common pkgs p stamp) #f]
        [else
         (string-append stamp " is stale (the store, an overlay or the build changed):"
                        " run make trunk-build")])))

  ;; Is p's stamp the key followed by the output lines?
  (define (stamp-current? core obj work common pkgs p stamp)
    (let* ([unit (pkg-unit core p)]
           [dir (unit-dir core p)]
           [lines (map (lambda (l) (words-of l)) (split-lines (slurp stamp)))]
           [ovs (overlay-modules (pkg-name p))]
           [store (names-with-ext dir ".vcore")]
           [vcores (list-sort string<?
                              (append store
                                      (filter (lambda (m) (not (string-in? m store)))
                                              ovs)))]
           [errors (filter (lambda (m) (not (string-in? m ovs)))
                           (names-with-ext dir ".error"))]
           [ki (package-key-input
                work common obj
                (map (lambda (m)
                       (if (string-in? m ovs)
                           (list m "overlay" #f)
                           (list m "store" (string-append dir "/" m ".vcore"))))
                     vcores)
                (map (lambda (m) (cons m (string-append dir "/" m ".error"))) errors)
                (dep-units core pkgs p)
                #f)])
      (stamp-matches? stamp (key-text (with-stamp-lines ki lines (pair? ovs)))
                      (output-lines obj unit vcores))))

  ;; The units of p's deps with modules, in its depends order.
  (define (dep-units core pkgs p)
    (fold-right (lambda (id acc)
                  (let ([d (find (lambda (q) (string=? (pkg-id q) id)) pkgs)])
                    (if d (cons (pkg-unit core d) acc) acc)))
                '()
                (pkg-depends p)))

  ;; The modules of package name that have an overlay now.
  (define (overlay-modules name)
    (let* ([root (overlay-dir)]
           [dir (and root (string-append root "/" name))])
      (if (and dir (file-directory? dir)) (names-with-ext dir ".hs") '())))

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
           [udir (string-append obj "/" unit)]
           [lib (string-append udir "/libvhc-" unit ".so")]
           [stamp (string-append udir "/libvhc-" unit ".stamp")]
           [seed (string-append obj "/libvhcrts.so")]
           [pkg-dir (string-append boot "/pkg/" (pkg-name p))]
           [capi (if (file-directory? udir)
                     (map (lambda (m) (string-append m ".capi.c"))
                          (names-with-ext udir ".capi.c"))
                     '())])
      (let-values ([(sources problem) (cbits-sources work pkg-dir)])
        (cond
          [problem (values #f problem)]
          [(and (null? capi) (null? sources)) (values #f #f)]
          [(not (file-exists? lib))
           (values #f (string-append "no " lib ", but " unit
                                     " has C: run make trunk-build"))]
          ;; The library's key has the seed's sha.
          [(not (file-exists? seed))
           (values #f (string-append "no " seed ": run make trunk-build"))]
          [(stamp-matches? stamp
                           (library-key work seed
                                        (c-compiler) (rts-include all)
                                        (include-closure all p)
                                        (and (pair? sources) pkg-dir) sources udir capi)
                           (file-output-lines udir (list (path-last lib))))
           (values (absolute lib) #f)]
          [else
           (values #f (string-append lib " is stale (its stamp is not the current key):"
                                     " run make trunk-build"))]))))

  ;; The cbits files of pkg-dir that native-lib.sh compiles (its sources
  ;; mode), and #f; or '() and the problem. No dir: none.
  (define (cbits-sources work pkg-dir)
    (if (file-directory? pkg-dir)
        (let-values ([(st o e)
                      (run-capture-in work (string-append
                                            (timeout-command) " 120 sh " native-script
                                            " sources --pkg " (sh-quote pkg-dir)))])
          (if (= st 0)
              (values (split-lines o) #f)
              (values '() (string-append native-script " sources --pkg " pkg-dir
                                         ": status " (number->string st) ": " e))))
        (values '() #f)))

  ;; The problem with the seed obj/libvhcrts.so, or #f.
  (define (seed-problem obj work)
    (let ([seed (string-append obj "/libvhcrts.so")])
      (cond
        [(not (file-exists? seed))
         (string-append "no " seed ": run make trunk-build")]
        [(stamp-matches? (string-append obj "/libvhcrts.stamp")
                         (seed-key work (c-compiler))
                         (file-output-lines obj '("libvhcrts.so")))
         #f]
        [else (string-append seed " is stale: run make trunk-build")]))))
