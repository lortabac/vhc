;;; The main programs of tests/run/main: ordinary Haskell with a
;;; main :: IO (), run as executables. Each P.hs has P.stdout and maybe
;;; P.stdin, P.exit, P.stderr, P.args; a P/ dir holds its other
;;; modules. Used by tests/unit/run-main.ss (export only, in make test)
;;; and tests/unit/run-main-ghc.ss (GHC 9.14.1 natively). See
;;; tests/run/main/README.md.
(library (tests run-main)
  (export
    ;; Programs and their files
    main-dir main-programs program-problems parse-exit expected-exit
    parse-args program-args main-levels
    ;; Export
    export-main!
    ;; Run and compare
    run-command run-problems)
  (import (chezscheme) (tests unit-util)
          (only (tests core-util) fixture-name? ghc-export-command vcore-files read-bytes)
          (only (tests run-hs) run-capture-in sh-quote timeout-command))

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
  ;; GHC's own dbs, else a package db to use alone. GHC gets 300 s.
  (define (export-main! p level work db)
    (let* ([dir (string-append work "/" (car level) "/" p)]
           [out (string-append dir "/out")]
           [own (string-append main-dir "/" p)]
           [flags (append (cdr level)
                          (if (file-directory? own) (list (string-append "-i" own)) '())
                          (if db (list "-clear-package-db" "-package-db" db) '()))]
           [ghc (ghc-export-command main-dir p out (string-append dir "/ghc") flags)]
           [cmd (string-append (timeout-command) " 300 " ghc)])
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
      (if (null? ls) "" (car ls)))))
