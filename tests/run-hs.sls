;;; The run programs of tests/run/hs (S05.T04, D220): Haskell sources
;;; with NoImplicitPrelude that use only the 11 primitive modules. Used
;;; by tools/run-check.ss (export, compile, run) and by
;;; tests/unit/run-hs.ss (export only, in make test). See
;;; tests/run/hs/README.md.
(library (tests run-hs)
  (export
    ;; Programs
    run-dir primitive-modules run-programs orphan-expected run-levels
    vhc-run-names program-names
    ;; Export and the files it writes
    run-capture-in export-program! top-occs closed-set-problems
    ;; Expected output
    expected-lines expected-status name-of distinct
    ;; The 11 modules' objects: stamp key, staleness
    module-outputs stamp-path stamp-key export-stamp-key modules-stale?
    write-stamp!
    ;; The build's objects (also for tools/trunk-build.ss)
    so-files
    ;; Timing lines and status
    timing-lines make-timing timing-module timing-phase timing-ms phase-names
    worst-status sh-quote timeout-command)
  (import (chezscheme) (tests unit-util)
          (only (tests core-util) fixture-name? ghc-export-command vcore-files words)
          (only (vhc core read) read-core-file)
          (only (vhc backend imports) needed-modules need-unit need-module)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:))

  ;; The programs, relative to the repo root.
  (define run-dir "tests/run/hs")

  ;; The 11 primitive modules of ghc-internal (spec §5), the closed set
  ;; the programs may import, over the virtual GHC.Internal.Prim.
  (define primitive-modules
    '("GHC.Internal.Types" "GHC.Internal.Classes" "GHC.Internal.CString"
      "GHC.Internal.Magic" "GHC.Internal.Magic.Dict" "GHC.Internal.Tuple"
      "GHC.Internal.Debug" "GHC.Internal.Prim.Ext" "GHC.Internal.Prim.Panic"
      "GHC.Internal.Prim.Exception" "GHC.Internal.Prim.PtrEq"))

  ;; The files of run-dir with extension ext, without it, sorted.
  (define (names-with-ext ext)
    (list-sort string<?
               (map path-root
                    (filter (lambda (f)
                              (and (string=? (path-extension f) ext)
                                   (not (starts-with? f "."))))
                            (directory-list run-dir)))))

  ;; The program names: the .hs files of run-dir with a module name.
  (define (run-programs)
    (filter fixture-name? (names-with-ext "hs")))

  ;; .expected files with no program.
  (define (orphan-expected)
    (filter (lambda (n) (not (member n (run-programs)))) (names-with-ext "expected")))

  ;; The export levels: a tag and GHC's flags. Both compare against
  ;; one .expected. Rules are off at -O1: they need GHC.Internal.Base
  ;; (build), which is not in the 11 (D220).
  (define run-levels
    '(("O0" "-O0") ("O1" "-O1" "-fno-enable-rewrite-rules")))

  ;; The NAMEs of a program's first line: "-- vhc-run: n1 n2 ...". No
  ;; such line gives ("result"). Raises on a line that mentions vhc
  ;; but is not that (so "-- vhc:" is out: the levels are the tool's),
  ;; and on a line with no NAME.
  (define (vhc-run-names raw)
    (let* ([n (string-length raw)]
           [line (if (and (> n 0) (char=? (string-ref raw (- n 1)) #\return))
                     (substring raw 0 (- n 1))
                     raw)])
      (cond
        [(starts-with? line "-- vhc-run:")
         (let ([ws (words (substring line 11 (string-length line)))])
           (when (null? ws) (error 'vhc-run-names "no NAME" line))
           ws)]
        [(and (starts-with? line "--") (contains? (string-downcase line) "vhc"))
         (error 'vhc-run-names "bad vhc-run line" line)]
        [else '("result")])))

  ;; The NAMEs of program p.
  (define (program-names p)
    (call-with-input-file (string-append run-dir "/" p ".hs")
      (lambda (port)
        (let ([l (get-line port)])
          (vhc-run-names (if (eof-object? l) "" l))))))

  ;; s as one sh word.
  (define (sh-quote s)
    (call-with-string-output-port
     (lambda (p)
       (put-char p #\')
       (string-for-each (lambda (c)
                          (if (char=? c #\') (put-string p "'\\''") (put-char p c)))
                        s)
       (put-char p #\'))))

  ;; Runs cmd with sh, its output in dir/capture-out.txt and
  ;; capture-err.txt (not run-capture's build/ files: make test may run
  ;; at the same time). Returns the exit status, stdout and stderr.
  (define (run-capture-in dir cmd)
    (let* ([out (string-append dir "/capture-out.txt")]
           [err (string-append dir "/capture-err.txt")]
           [status (system (string-append "(" cmd ") >" (sh-quote out)
                                          " 2>" (sh-quote err)))])
      (values status (slurp out) (slurp err))))

  ;; Exports program p at level (an entry of run-levels) under
  ;; work/<tag>: the .vcore in out/<P>, GHC's files in ghc/<P>. work is
  ;; relative to the repo root. GHC gets 300 s, with the timeout
  ;; command in TIMEOUT (make passes it). Returns the exit status,
  ;; stderr, the .vcore paths it wrote and the command.
  (define (export-program! p level work)
    (let* ([dir (string-append work "/" (car level))]
           [out (string-append dir "/out/" p)]
           [cmd (string-append
                 (timeout-command) " 300 "
                 (ghc-export-command run-dir p out (string-append dir "/ghc/" p)
                                     (cdr level)))])
      (system (string-append "rm -rf " (sh-quote out) " && mkdir -p " (sh-quote out)))
      (let-values ([(status o e) (run-capture-in dir cmd)])
        (values status e
                (map (lambda (r) (string-append out "/" r)) (vcore-files out))
                cmd))))

  ;; The occs of the top-level binders of the .vcore at path, sorted.
  (define (top-occs path)
    (let-values ([(v diags) (read-core-file path)])
      (define (bndr-occ b) (core:e-occ (core:id-name b)))
      (unless v (error 'top-occs "does not read" path))
      (list-sort string<?
                 (apply append
                        (map (lambda (b)
                               (if (core:nonrec? b)
                                   (list (bndr-occ (core:nonrec-bndr b)))
                                   (map (lambda (d) (bndr-occ (core:def-bndr d)))
                                        (core:rec-defs b))))
                             (cf:vcore-binds v))))))

  ;; The modules outside the 11 (and GHC.Internal.Prim) that the
  ;; .vcore at path imports (its header's deps) or needs (its extids
  ;; and extdecls), as "unit:Module", each once, sorted. Raises if it
  ;; doesn't read.
  (define (closed-set-problems path)
    (let-values ([(v diags) (read-core-file path)])
      (unless v (error 'closed-set-problems "does not read" path))
      (let ([mods (append
                   (map (lambda (d) (cons (core:dep-unit d) (core:dep-module d)))
                        (core:header-deps (cf:vcore-header v)))
                   (map (lambda (n) (cons (need-unit n) (need-module n)))
                        (needed-modules v)))])
        (distinct (map (lambda (m) (string-append (car m) ":" (cdr m)))
                       (filter (lambda (m) (not (closed? m))) mods))))))

  ;; Is (unit . module) one of the 11 or GHC.Internal.Prim?
  (define (closed? m)
    (and (string=? (car m) "ghc-internal")
         (or (string=? (cdr m) "GHC.Internal.Prim")
             (member (cdr m) primitive-modules))
         #t))

  ;; The lines of p's .expected.
  (define (expected-lines p)
    (split-lines (slurp (string-append run-dir "/" p ".expected"))))

  ;; vhc-run's status for the expected lines: 1 if a line has an
  ;; exception or a panic, else 0.
  (define (expected-status lines)
    (if (exists raise-line? lines) 1 0))

  ;; Does an expected line end with a raise?
  (define (raise-line? l)
    (or (contains? l "*** exception: ") (contains? l "*** panic: ")))

  ;; The NAME of an expected line: the text before " = ", or the whole
  ;; line when it has none (then it matches no NAME, and a check fails).
  (define (name-of line)
    (let loop ([i 0])
      (cond
        [(> (+ i 3) (string-length line)) line]
        [(string=? (substring line i (+ i 3)) " = ") (substring line 0 i)]
        [else (loop (+ i 1))])))

  ;; The strings xs sorted, each once.
  (define (distinct xs)
    (let loop ([xs (list-sort string<? xs)] [acc '()])
      (cond
        [(null? xs) (reverse acc)]
        [(and (pair? acc) (string=? (car xs) (car acc))) (loop (cdr xs) acc)]
        [else (loop (cdr xs) (cons (car xs) acc))])))

  ;; The timeout command: TIMEOUT (make passes it), else timeout -k 10.
  (define (timeout-command)
    (or (getenv "TIMEOUT") "timeout -k 10"))

  ;;; The 11 modules' objects

  ;; The .so and .vbi files compile writes for the 11 into obj.
  (define (module-outputs obj)
    (apply append
           (map (lambda (m)
                  (let ([base (string-append obj "/ghc-internal/" m)])
                    (list (string-append base ".so") (string-append base ".vbi"))))
                primitive-modules)))

  (define (stamp-path obj)
    (string-append obj "/ghc-internal/run-check.stamp"))

  ;; "path size mtime" of a file.
  (define (file-line path)
    (let* ([p (open-file-input-port path)]
           [size (file-length p)]
           [t (file-modification-time path)])
      (close-port p)
      (string-append path " " (number->string size) " "
                     (number->string (time-second t)) "."
                     (number->string (time-nanosecond t)) "\n")))

  ;; The .so files under dir, sorted, as paths.
  (define (so-files dir)
    (define (walk d)
      (apply append
             (map (lambda (f)
                    (let ([path (string-append d "/" f)])
                      (cond
                        [(file-directory? path) (walk path)]
                        [(string=? (path-extension f) "so") (list path)]
                        [else '()])))
                  (directory-list d))))
    (if (file-directory? dir) (list-sort string<? (walk dir)) '()))

  ;; The key of the 11's objects: the repo root (the current dir), the
  ;; content of the export's stamp (export-stamp: its run id changes on
  ;; every export, "none" when there is no file), the objects of the
  ;; runtime and backend (build/obj/vhc, build/gen) and the 11 .vcore
  ;; files in core (CORE-DIR/ghc-internal), each with its size and
  ;; mtime. Any change compiles the 11 again. A key, not "newer than": a
  ;; BOOT_DIR shared by worktrees can hold objects newer than this
  ;; checkout's runtime that Chez won't load (another compilation
  ;; instance). The export stamp names the export that wrote the store,
  ;; not this checkout's plugin. See D220.
  (define (export-stamp-key core export-stamp)
    (call-with-string-output-port
     (lambda (port)
       (put-string port (string-append "root " (current-directory) "\n"))
       (put-string port (string-append "export "
                                       (if (file-exists? export-stamp)
                                           (slurp export-stamp)
                                           "none")
                                       "\n"))
       (for-each (lambda (f) (put-string port (file-line f)))
                 (append (so-files "build/obj/vhc") (so-files "build/gen")))
       (for-each (lambda (m)
                   (put-string port (file-line (string-append core "/" m ".vcore"))))
                 primitive-modules))))

  ;; The key with the export's stamp. core is BOOT_DIR/core/ghc-internal,
  ;; the stamp BOOT_DIR/stamps/ghc-internal.
  (define (stamp-key core)
    (export-stamp-key core (string-append core "/../../stamps/ghc-internal")))

  ;; Must the 11 compile again? Yes when an output or the stamp is
  ;; missing, or the stamp is not the key.
  (define (modules-stale? core obj)
    (let ([stamp (stamp-path obj)])
      (or (not (for-all file-exists? (module-outputs obj)))
          (not (file-exists? stamp))
          (not (string=? (slurp stamp) (stamp-key core))))))

  ;; Writes the stamp: only after a compile with status 0.
  (define (write-stamp! core obj)
    (call-with-output-file (stamp-path obj)
      (lambda (p) (put-string p (stamp-key core)))
      'replace))

  ;;; Timing lines and status

  ;; vhc-backend compile --timings's phases: the phase type of
  ;; vhc/chr/timing.chr, by hand (keep them in step).
  (define phase-names '("read" "lower" "codegen" "chez" "iface" "driver"))

  ;; One timing line of vhc-backend compile --timings. module is ""
  ;; for a timing-total line. ms is a number (CPU ms).
  (define-record-type timing
    (fields module phase ms)
    (sealed #t))

  ;; The lines of text with tag "timing" ("timing UNIT MODULE PHASE MS")
  ;; or "timing-total" ("timing-total PHASE MS"), as timings.
  (define (timing-lines text tag)
    (let ([total? (string=? tag "timing-total")])
      (fold-right
       (lambda (ws acc)
         (cond
           [(not (string=? (car ws) tag)) acc]
           [(and total? (= (length ws) 3))
            (cons (make-timing "" (cadr ws) (or (string->number (caddr ws)) 0)) acc)]
           [(and (not total?) (= (length ws) 5))
            (cons (make-timing (caddr ws) (cadddr ws)
                               (or (string->number (list-ref ws 4)) 0))
                  acc)]
           [else acc]))
       '()
       (filter pair? (map words (split-lines text))))))

  ;; The tool's exit status from two: 2 wins, then 1.
  (define (worst-status a b)
    (max a b)))
