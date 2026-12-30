;;; The programs of tests/run/core, end to end (S05.T03): hand-written
;;; Core compiled with bin/vhc-backend and run with bin/vhc-run, and
;;; the main/ ones also linked with bin/vhc-link and run as
;;; executables.
;;;
;;; ghc-internal/ (small GHC.Internal.Types and GHC.Internal.Tuple) is
;;; compiled once. Each program is compiled against it (--iface-dir),
;;; at Chez's optimize-level 3 and 2, and runs with it (a second
;;; --obj). A dir's `order` file has one compile run per line, its
;;; files in that order. The root is main.vcore. `expected` is what
;;; vhc-run prints: the NAMEs are the text before " = " on each line,
;;; and they must be all of Main's top-level binders, so none goes
;;; untested. The status is 1 when a line has an exception or a panic,
;;; else 0. A dir under fail/ runs with no NAME: `expected` is then
;;; stderr, and the status 2. A dir under main/ runs with vhc-run
;;; --main (see there). On a mismatch the test prints a diff.
(import (chezscheme) (tests harness) (tests unit-util)
        (only (tests core-util) words)
        (only (vhc backend iface) read-iface-file write-iface!)
        (prefix (ychr ground-types iface) iface:)
        (only (tests run-hs) top-occs name-of distinct expected-status))

(define work "build/test-run-core")
(define root "tests/run/core")

(system (string-append "rm -rf " work " && mkdir -p " work))

;; The subdirs of dir that hold an order file, sorted.
(define (programs-in dir)
  (filter (lambda (d) (file-exists? (string-append dir "/" d "/order")))
          (list-sort string<? (directory-list dir))))

(define (vhc-backend args)
  (run-capture (string-append "timeout 300 " (scheme-bin) " --script bin/vhc-backend "
                              args)))

(define (vhc-run args)
  (run-capture (string-append "timeout 120 " (scheme-bin) " --script bin/vhc-run " args)))

;; Compiles the files of dir into out at Chez's optimize-level level,
;; one run per line of its order file. iface-dirs: more dirs for the
;; imports.
(define (compile-dir! dir level out iface-dirs)
  (for-each
   (lambda (line)
     (let-values ([(st o e)
                   (vhc-backend
                    (string-append "compile --level " level " --out " out
                                   (apply string-append
                                          (map (lambda (d)
                                                 (string-append " --iface-dir " d))
                                               iface-dirs))
                                   (apply string-append
                                          (map (lambda (f) (string-append " " dir "/" f))
                                               (words line)))))])
       (check-equal! (string-append dir ": compile at " level ": " line) '(0 "")
                     (list st e))))
   (split-lines (slurp (string-append dir "/order")))))

;; Compiles dir/file into out at level, against iface-dirs.
(define (compile-file! dir file level out iface-dirs)
  (let-values ([(st o e)
                (vhc-backend
                 (string-append "compile --level " level " --out " out
                                (apply string-append
                                       (map (lambda (d) (string-append " --iface-dir " d))
                                            iface-dirs))
                                " " dir "/" file))])
    (check-equal! (string-append dir ": compile at " level) '(0 "") (list st e))))

;; Checks text against the file expected. On a mismatch, writes text
;; next to the work files and prints a diff before the FAIL line.
(define (check-text! label expected text out)
  (let ([same? (string=? (slurp expected) text)])
    (unless same?
      (call-with-output-file out (lambda (p) (display text p)) 'replace)
      (system (string-append "diff -u " expected " " out)))
    (check! label same?)))

;;; ghc-internal

(define ghc-out (string-append work "/ghc-internal"))
(compile-dir! (string-append root "/ghc-internal") "3" ghc-out '())

;;; The programs

(define programs (remove "ghc-internal" (programs-in root)))

(check! "at least 5 programs" (>= (length programs) 5))

(for-each
 (lambda (p)
   (let* ([dir (string-append root "/" p)]
          [expected (string-append dir "/expected")]
          [lines (split-lines (slurp expected))]
          [names (map name-of lines)]
          [status (expected-status lines)])
     ;; A NAME may repeat here (not in tests/run/hs): share prints
     ;; viaCaf twice, to show a CAF runs once.
     (check-equal! (string-append p ": the NAMEs are Main's tops")
                   (top-occs (string-append dir "/main.vcore")) (distinct names))
     (for-each
      (lambda (level)
        (let ([out (string-append work "/" p "-" level)]
              [label (string-append p " at " level)])
          (compile-dir! dir level out (list ghc-out))
          (let-values ([(st o e)
                        (vhc-run (string-append
                                  "--obj " out " --obj " ghc-out " --core " dir
                                  "/main.vcore --"
                                  (apply string-append
                                         (map (lambda (n)
                                                (string-append " " (sh-quote n)))
                                              names))))])
            (check-text! (string-append label ": stdout") expected o
                         (string-append out "/stdout"))
            (check-equal! (string-append label ": status") status st)
            (check-equal! (string-append label ": no stderr") "" e))))
      '("3" "2"))))
 programs)

;;; fail/

(define fails (programs-in (string-append root "/fail")))

(check! "at least 1 fail case" (>= (length fails) 1))

(for-each
 (lambda (f)
   (let ([dir (string-append root "/fail/" f)]
         [out (string-append work "/fail-" f)])
     (compile-dir! dir "3" out (list ghc-out))
     (let-values ([(st o e)
                   (vhc-run (string-append "--obj " out " --obj " ghc-out " --core " dir
                                           "/main.vcore"))])
       (check-text! (string-append "fail/" f ": stderr") (string-append dir "/expected") e
                    (string-append out "/stderr"))
       (check-equal! (string-append "fail/" f ": status 2") 2 st)
       (check-equal! (string-append "fail/" f ": no stdout") "" o))))
 fails)

;;; main/: vhc-run --main (D247)
;;; Each case has main.vcore and the expected stdout, stderr and
;;; status; args (shell words after --), native and stderr-first are
;;; optional. A native case needs a C library with errorBelch2 (and
;;; native_label_text and weak_exit_fin) and the seed, so it runs only
;;; when cc is on PATH. A case whose compile wrote C stubs
;;; (OUT/main/*.capi.c, its foreign exports) also gets their library,
;;; built with the seed outside OUT/main and passed as the first
;;; --native. A case with both stdout and stderr runs a second time
;;; with 2>&1, to check their order: stdout first, or stderr first
;;; with a stderr-first file. A case with an order file compiles its
;;; files as the programs above do; else only main.vcore.

(define main-root (string-append root "/main"))

;; The subdirs of dir that hold a main.vcore, sorted.
(define (main-cases dir)
  (filter (lambda (d) (file-exists? (string-append dir "/" d "/main.vcore")))
          (list-sort string<? (directory-list dir))))

(define cases (main-cases main-root))

(check! "at least 9 main cases" (>= (length cases) 9))

(define cc? (zero? (system "command -v cc >/dev/null 2>&1")))

(define native-dir (string-append work "/native"))
;; Given relative: vhc-run makes it absolute.
(define native-lib (string-append native-dir "/ghc-internal/libvhc-ghc-internal.so"))

;; Runs tools/native-lib.sh with args; checks it is quiet and exits 0.
(define (native-lib! label args)
  (let-values ([(st o e)
                (run-capture (string-append "timeout -s KILL 60 sh tools/native-lib.sh "
                                            args))])
    (check-equal! label '(0 "") (list st e))))

;; Builds the C library for the native cases, checking each step: the
;; seed, and a libvhc-ghc-internal.so with only base's errorBelch2
;; (cbits/PrelIOUtils.c), the C string native_label_text, for
;; main/native-label, and weak_exit_fin, a C finalizer that writes
;; "C finalizer" to fd 1, for main/weak-exit.
(define (build-native!)
  (system (string-append "mkdir -p " native-dir "/ghc-internal"))
  (with-output-to-file (string-append native-dir "/errorbelch2.c")
    (lambda ()
      (display "#include \"Rts.h\"\n")
      (display "void errorBelch2(const char *s, char *t);\n")
      (display "void errorBelch2(const char *s, char *t) { errorBelch(s, t); }\n")
      (display "extern const char native_label_text[];\n")
      (display "const char native_label_text[] = \"text from a native label\\n\";\n")
      (display "#include <unistd.h>\n")
      (display "void weak_exit_fin(void *p);\n")
      (display "void weak_exit_fin(void *p) {\n")
      (display "  (void)!write(1, \"C finalizer\\n\", 12);\n")
      (display "}\n"))
    'replace)
  (native-lib! "native: the seed" (string-append "seed -o " native-dir "/libvhcrts.so"))
  (native-lib! "native: libvhc-ghc-internal.so"
               (string-append "lib --seed " native-dir "/libvhcrts.so -o " native-lib " "
                              native-dir "/errorbelch2.c")))

(if cc?
    (build-native!)
    (printf "run-core: no cc on PATH, native main cases skipped\n"))

;; The first line of file.
(define (first-line file)
  (car (split-lines (slurp file))))

;; The C stubs that compiling a case into out wrote (in OUT/main;
;; other-unit has no such dir).
(define (stub-files out)
  (let ([d (string-append out "/main")])
    (if (file-directory? d)
        (map (lambda (f) (string-append d "/" f))
             (filter (lambda (f)
                       (let ([n (string-length f)])
                         (and (> n 7) (string=? (substring f (- n 7) n) ".capi.c"))))
                     (list-sort string<? (directory-list d))))
        '())))

;; The library of case c's stubs at level. Not in OUT/main: the vfasl
;; check below looks at every .so there.
(define (stub-lib c level)
  (string-append work "/cstub-" c "-" level "/libvhc-main.so"))

;; The --native args of case c at level, compiled into out: its stub
;; library first (when it has stubs), then the native library when
;; native?.
(define (case-natives c level out native?)
  (string-append (if (pair? (stub-files out))
                     (string-append " --native " (stub-lib c level))
                     "")
                 (if native? (string-append " --native " native-lib) "")))

;; Builds the library of case c's stubs at level, compiled into out,
;; when there are stubs, and gives case-natives. A case with stubs
;; must have a native file: the library needs cc and the seed.
(define (case-natives! c level out native?)
  (let ([stubs (stub-files out)] [lib (stub-lib c level)])
    (when (pair? stubs)
      (check! (string-append "main/" c ": stubs need a native file") native?)
      (system (string-append "mkdir -p " (path-parent lib)))
      (native-lib! (string-append "main/" c " at " level ": the stub library")
                   (string-append "lib --seed " native-dir "/libvhcrts.so -o " lib
                                  (apply string-append
                                         (map (lambda (f) (string-append " " f))
                                              stubs)))))
    (case-natives c level out native?)))

;; The vhc-run args that run case dir, compiled into out, with the
;; --native args natives.
(define (main-args dir out natives)
  (let* ([file (string-append dir "/args")]
         [args (if (file-exists? file) (string-append " " (first-line file)) "")])
    (string-append "--main --obj " out " --obj " ghc-out natives
                   " --core " dir "/main.vcore --" args)))

(for-each
 (lambda (c)
   (let* ([dir (string-append main-root "/" c)]
          [native? (file-exists? (string-append dir "/native"))]
          [stderr-first? (file-exists? (string-append dir "/stderr-first"))]
          [status (string->number (first-line (string-append dir "/status")))]
          [stdout (slurp (string-append dir "/stdout"))]
          [stderr (slurp (string-append dir "/stderr"))])
     (when (or cc? (not native?))
       (for-each
        (lambda (level)
          (let* ([out (string-append work "/main-" c "-" level)]
                 [label (string-append "main/" c " at " level)])
            (if (file-exists? (string-append dir "/order"))
                (compile-dir! dir level out (list ghc-out))
                (compile-file! dir "main.vcore" level out (list ghc-out)))
            (let ([cmd (main-args dir out (case-natives! c level out native?))])
              (let-values ([(st o e) (vhc-run cmd)])
                (check-text! (string-append label ": stdout")
                             (string-append dir "/stdout") o
                             (string-append out "/stdout"))
                (check-equal! (string-append label ": stderr") stderr e)
                (check-equal! (string-append label ": status") status st))
              (unless (or (string=? stdout "") (string=? stderr ""))
                (let-values ([(st o e) (vhc-run (string-append cmd " 2>&1"))])
                  (check-equal! (string-append label ": order")
                                (if stderr-first?
                                    (string-append stderr stdout)
                                    (string-append stdout stderr))
                                o))))))
        '("3" "2")))))
 cases)

;;; --main problems, on main/normal and main/panic (compiled at 3
;;; above)

(define normal-out (string-append work "/main-normal-3"))
(define normal-core (string-append main-root "/normal/main.vcore"))

;; vhc-run --main on main/normal, with gi (ghc-out or a copy) as the
;; second --obj and extra args before --core.
(define (run-normal gi extra)
  (vhc-run (string-append "--main --obj " normal-out " --obj " gi extra
                          " --core " normal-core)))

;; A copy of ghc-out at name, changed by (change! dir).
(define (ghc-copy! name change!)
  (let ([dir (string-append work "/" name)])
    (system (string-append "rm -rf " dir " && cp -r " ghc-out " " dir))
    (change! dir)
    dir))

(define (gi-vbi dir m) (string-append dir "/ghc-internal/" m ".vbi"))

;; IO.Exception is only a root: nothing refers to it.
(let ([gi (ghc-copy! "no-root"
                     (lambda (dir)
                       (delete-file (gi-vbi dir "GHC.Internal.IO.Exception"))))])
  (let-values ([(st o e) (run-normal gi "")])
    (check-equal! "main: a root module missing"
                  (list 2 "" (string-append "vhc-run: no object for ghc-internal:"
                                            "GHC.Internal.IO.Exception"
                                            " (a runtime root)\n"))
                  (list st o e))))

;; Is b the binder blockedIndefinitelyOnSTM?
(define (stm-binder? b)
  (string=? (iface:binder-occ b) "blockedIndefinitelyOnSTM"))

;; IO.Exception's .vbi without blockedIndefinitelyOnSTM.
(let ([gi (ghc-copy! "no-root-binder"
                     (lambda (dir)
                       (let* ([path (gi-vbi dir "GHC.Internal.IO.Exception")]
                              [iface (read-iface-file path)])
                         (write-iface!
                          path
                          (iface:iface-with-binders
                           iface (remp stm-binder? (iface:iface-binders iface)))))))])
  (let-values ([(st o e) (run-normal gi "")])
    (check-equal! "main: a root binder missing"
                  (list 2 "" (string-append "vhc-run: unresolved external ghc-internal:"
                                            "GHC.Internal.IO.Exception."
                                            "blockedIndefinitelyOnSTM\n"))
                  (list st o e))))

;; A LIB that is not a shared object: exit 2 before main runs.
(let ([lib (string-append work "/junk.so")])
  (with-output-to-file lib (lambda () (display "junk")) 'replace)
  (let-values ([(st o e) (run-normal ghc-out (string-append " --native " lib))])
    (check-equal! "main: a LIB that doesn't load: status, stdout" '(2 "") (list st o))
    (check! "main: a LIB that doesn't load: the message"
            (starts-with? e (string-append "vhc-run: " (current-directory) "/" lib
                                           ": load failed: ")))))

;; A panic with stderr closed: the message is lost, the status is
;; still 2.
(let-values ([(st o e)
              (vhc-run (string-append "--main --obj " work "/main-panic-3 --obj " ghc-out
                                      " --core " main-root "/panic/main.vcore 2>&-"))])
  (check-equal! "main: a panic with stderr closed" '(2 "flushed\n") (list st o)))

;; The load line of ghc-internal module m.
(define (gi-load m)
  (string-append "load ghc-internal:" m " " ghc-out "/ghc-internal/" m ".so"))

;; --trace: the modules, then the natives (absolute), then the program.
;; The LIB is a copy of the native library: it needs cc.
(when cc?
  (let ([lib (string-append work "/native-copy.so")])
    (system (string-append "cp " native-lib " " lib))
    (let-values ([(st o e) (run-normal ghc-out (string-append " --trace --native " lib))])
      (check-equal! "main --trace: status, stdout" '(0 "hello\n") (list st o))
      ;; The root's closure first, then the roots' modules in
      ;; program-roots order, then the native.
      (check-equal! "main --trace: the load order"
                    (append (map gi-load '("GHC.Internal.Types" "GHC.Internal.CString"
                                           "GHC.Internal.Exception.Type"
                                           "GHC.Internal.Tuple"
                                           "GHC.Internal.TopHandler"))
                            (list (string-append "load main:Main " normal-out
                                                 "/main/Main.so"))
                            (map gi-load '("GHC.Internal.Conc.Signal"
                                           "GHC.Internal.Control.Exception.Base"
                                           "GHC.Internal.IO.Exception"
                                           "GHC.Internal.Weak.Finalize"))
                            (list (string-append "load native " (current-directory) "/"
                                                 lib)))
                    (split-lines e)))))

;;; +RTS options (D254): -s, --info and errors, through vhc-run --main
;;; on cases compiled at 3 above. The +RTS blocks are in the ARGs.

(define rts-work (string-append work "/rts"))
(system (string-append "mkdir -p " rts-work))

;; vhc-run --main on case c with the shell words args.
(define (run-case c args)
  (vhc-run (string-append "--main --obj " work "/main-" c "-3 --obj " ghc-out
                          " --core " main-root "/" c "/main.vcore --" args)))

;; The lines of the -s report, in order: each text must come after
;; the one before.
(define report-marks
  '(" bytes allocated in the heap\n" " MiB total memory in use\n"
    "Tot time (elapsed)  Avg pause  Max pause\n" "\n  All     " "\n  INIT    time "
    "\n  MUT     time " "\n  GC      time " "\n  EXIT    time " "\n  Total   time "
    "\n  %GC     time " "\n  Alloc rate    " "\n  Productivity "))

;; The index of sub in str from start, or #f.
(define (index-from str sub start)
  (let ([n (string-length str)] [m (string-length sub)])
    (let loop ([i start])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring str i (+ i m)) sub) i]
        [else (loop (+ i 1))]))))

;; How many times sub is in str.
(define (count-of str sub)
  (let loop ([at 0] [n 0])
    (cond
      [(index-from str sub at) => (lambda (i) (loop (+ i 1) (+ n 1)))]
      [else n])))

;; Is text one -s report, its lines in order? A report written twice
;; has two INIT lines.
(define (report? text)
  (and (= (count-of text "  INIT    time ") 1)
       (let loop ([marks report-marks] [at 0])
         (cond
           [(null? marks) #t]
           [(index-from text (car marks) at) => (lambda (i) (loop (cdr marks) (+ i 1)))]
           [else #f]))))

;; The cpu and elapsed seconds of the phase line of text that starts
;; with "  NAME", e.g. ("INIT" "time" "0.085s" "(" "0.085s" "elapsed)").
(define (phase-times text name)
  (let* ([l (find (lambda (l) (starts-with? l (string-append "  " name " ")))
                  (split-lines text))]
         [ws (words l)])
    (define (secs w) (string->number (substring w 0 (- (string-length w) 1))))
    (list (secs (list-ref ws 2)) (secs (list-ref ws 4)))))

;; Do INIT + MUT + GC + EXIT give Total, cpu and elapsed? Each printed
;; number is rounded to 0.0005, so five of them may be off by 0.0025.
(define (adds-up? text)
  (let ([parts (map (lambda (n) (phase-times text n)) '("INIT" "MUT" "GC" "EXIT"))]
        [total (phase-times text "Total")])
    (for-all (lambda (i)
               (< (abs (- (apply + (map (lambda (p) (list-ref p i)) parts))
                          (list-ref total i)))
                  0.0026))
             '(0 1))))

;; What tools/bench-suite.sh's INIT awk reads from file.
(define (bench-init file)
  (let-values ([(st o e)
                (run-capture
                 (string-append "awk '/^ *INIT +time/ { s = $0; sub(/.*\\( */, \"\", s);"
                                " sub(/s elapsed\\).*/, \"\", s); print s }' " file))])
    o))

;; Is str a number with three decimals and a newline?
(define (seconds-line? str)
  (let ([n (string-length str)])
    (and (> n 5)
         (char=? (string-ref str (- n 1)) #\newline)
         (char=? (string-ref str (- n 5)) #\.)
         (number? (string->number (substring str 0 (- n 1)))))))

(define args-name (string-append main-root "/args/main"))

(let* ([st-file (string-append rts-work "/args-st")])
  (let-values ([(st o e) (run-case "args" (string-append " +RTS -s" st-file " -RTS a"))])
    (check-equal! "rts: -s<file>: the program's args, stderr, status"
                  (list (string-append args-name "\na\n") "" 0) (list o e st))
    (let ([text (slurp st-file)])
      (check! "rts: -s<file>: the first line"
              (starts-with? text (string-append "'" args-name "' 'a' +RTS '-s" st-file
                                                "' \n")))
      (check! "rts: -s<file>: the report, lines in order" (report? text))
      (check! "rts: -s<file>: INIT + MUT + GC + EXIT = Total" (adds-up? text))
      (check! "rts: -s<file>: the bench's awk reads INIT"
              (seconds-line? (bench-init st-file))))))

(let-values ([(st o e) (run-case "args" " +RTS -s -RTS")])
  (check-equal! "rts: -s: stdout, status" (list (string-append args-name "\n") 0)
                (list o st))
  (check! "rts: -s: the report on stderr, no first line"
          (and (report? e) (starts-with? e "  ") (not (contains? e "+RTS"))))
  (check! "rts: -s: INIT + MUT + GC + EXIT = Total" (adds-up? e)))

(let ([st-file (string-append rts-work "/exit-failure-st")])
  (let-values ([(st o e) (run-case "exit-failure" (string-append " +RTS -s" st-file))])
    (check-equal! "rts: exit-failure with -s<file>" '(3 "written\n" "") (list st o e))
    (check! "rts: exit-failure: the report" (report? (slurp st-file)))))

;; ExitOk through a catch#: exit 0, the report once.
(let ([st-file (string-append rts-work "/exit-success-st")])
  (let-values ([(st o e) (run-case "exit-success" (string-append " +RTS -s" st-file))])
    (check-equal! "rts: exit-success with -s<file>" '(0 "start\ncleanup\n" "")
                  (list st o e))
    (check! "rts: exit-success: the report" (report? (slurp st-file)))))

;; An uncaught exception: exit 1, the report once. The case needs the
;; native library (cc).
(when cc?
  (let ([st-file (string-append rts-work "/uncaught-st")])
    (let-values ([(st o e)
                  (vhc-run (string-append "--main --obj " work "/main-uncaught-3 --obj "
                                          ghc-out " --native " native-lib " --core "
                                          main-root "/uncaught/main.vcore -- +RTS -s"
                                          st-file))])
      (check-equal! "rts: uncaught with -s<file>"
                    '(1 "flushed\n" "main: Uncaught exception boom\n") (list st o e))
      (check! "rts: uncaught: the report" (report? (slurp st-file))))))

(let ([st-file (string-append rts-work "/killed-st")])
  (let-values ([(st o e) (run-case "killed" (string-append " +RTS -s" st-file))])
    (check-equal! "rts: killed with -s<file>"
                  '(250 "flushed\n" "main: main thread exited (uncaught exception)\n")
                  (list st o e))
    (check! "rts: killed: the report" (report? (slurp st-file)))))

(let ([st-file (string-append rts-work "/panic-st")])
  (let-values ([(st o e) (run-case "panic" (string-append " +RTS -s" st-file))])
    (check-equal! "rts: panic with -s<file>"
                  '(2 "flushed\n" "vhc-run: internal error: panic: boom\n") (list st o e))
    (check-equal! "rts: panic: only the first line"
                  (string-append "'" main-root "/panic/main' +RTS '-s" st-file "' \n")
                  (slurp st-file))))

;; GHC's printRtsInfo text, for VHC.
(define info-text
  (string-append
   " [(\"GHC RTS\", \"YES\")\n"
   " ,(\"GHC version\", \"9.14.1\")\n"
   " ,(\"RTS way\", \"vhc\")\n"
   " ,(\"Host platform\", \"x86_64-unknown-linux\")\n"
   " ,(\"Host architecture\", \"x86_64\")\n"
   " ,(\"Host OS\", \"linux\")\n"
   " ,(\"Host vendor\", \"unknown\")\n"
   " ,(\"Word size\", \"64\")\n"
   " ,(\"Compiler unregisterised\", \"NO\")\n"
   " ,(\"Tables next to code\", \"NO\")\n"
   " ,(\"Flag -with-rtsopts\", \"\")\n"
   " ,(\"I/O manager default\", \"none\")\n"
   " ]\n"))

(let-values ([(st o e) (run-case "args" " a +RTS --info")])
  (check-equal! "rts: --info: the text, main not run" (list 0 info-text "")
                (list st o e)))

;; The usage lines with prog's prefix.
(define (usage prog)
  (apply string-append
         (map (lambda (l) (string-append prog ": " l "\n"))
              '(""
                "Usage: <prog> <args> [+RTS <rtsopts> | -RTS <args>] ... --RTS <args>"
                ""
                "   +RTS     Indicates run time system options follow"
                "   -RTS     Indicates program arguments follow"
                "  --RTS     Indicates that ALL subsequent arguments will be given to the"
                "            program (including any of these RTS flags)"
                ""
                "The following run time system options are available:"
                ""
                "  -?        Prints this message and exits; the program is not executed"
                "  --info    Print information about the RTS used by this program"
                "  -K<size>  Sets the maximum stack size (default: 80% of the heap)"
                "            e.g.: -K32k -K512k -K8M"
                "  -s[<file>] Summary  GC statistics (if <file> omitted, uses stderr)"
                "  -C<secs>  Context-switch interval in seconds."
                "            0 or no argument means switch as often as possible."
                "            Default: 0.02 sec."
                "  --install-signal-handlers=<yes|no>"
                "             Install signal handlers (default: yes)"
                ""))))

(let-values ([(st o e) (run-case "args" " +RTS -? -RTS")])
  (check-equal! "rts: -?: the usage, exit 1, main not run" (list 1 "" (usage "main"))
                (list st o e)))

(let-values ([(st o e) (run-case "args" " +RTS -A1m -RTS")])
  (check-equal! "rts: an unknown option: the message, the usage, exit 1"
                (list 1 "" (string-append "main: unknown RTS option: -A1m\n"
                                          (usage "main")))
                (list st o e)))

(let-values ([(st o e) (run-case "args" " +RTS -K8m -K0 -RTS a")])
  (check-equal! "rts: -K8m -K0: main runs" (list 0 (string-append args-name "\na\n") "")
                (list st o e)))

;; A bad -K: GHC's decodeSize text, exit 1 at once, no usage.
(let-values ([(st o e) (run-case "args" " +RTS -A1m -K5x -? -RTS")])
  (check-equal! "rts: a bad -K: the messages so far, exit 1, no usage"
                (list 1 "" (string-append "main: unknown RTS option: -A1m\n"
                                          "main: error in RTS option -K5x:"
                                          " unknown unit suffix 'x'\n"))
                (list st o e)))

(let ([bad (string-append rts-work "/nope/st")])
  (let-values ([(st o e) (run-case "args" (string-append " +RTS -s" bad))])
    (check-equal! "rts: a stats file that can't be opened"
                  (list 1 "" (string-append "main: Can't open stats file " bad "\n"
                                            "\n" (usage "main")))
                  (list st o e))))

;;; static-root: Lib loads only for its static form. Without it the
;;; table is empty.

(let ([dir (string-append work "/static-root-no-lib")])
  (system (string-append "rm -rf " dir " && cp -r " work "/main-static-root-3 " dir
                         " && rm " dir "/main/Lib.vbi " dir "/main/Lib.so"))
  (let-values ([(st o e) (vhc-run (string-append "--main --obj " dir " --obj " ghc-out
                                                 " --core " main-root
                                                 "/static-root/main.vcore"))])
    (check-equal! "main: static-root without Lib" '(0 "0\n" "") (list st o e))))

;; A bad .vbi anywhere in the --obj dirs stops the static scan.
(define junk-gi
  (ghc-copy! "junk-vbi"
             (lambda (dir)
               (with-output-to-file (gi-vbi dir "Junk") (lambda () (display "junk"))
                 'replace))))

(let-values ([(st o e) (run-normal junk-gi "")])
  (check-equal! "main: a bad .vbi in the dirs"
                (list 2 "" (string-append "vhc-run: " (gi-vbi junk-gi "Junk")
                                          ": not a backend interface\n"))
                (list st o e)))

;;; vhc-link (D248)
;;; Each main case, at both levels, linked from the objects above and
;;; run as an executable named main, from the repo root. The exe says
;;; its own name where vhc-run says vhc-run, and its argv[0] is the
;;; path it was run as.

;; Runs bin/vhc-link with args. Returns the status, stdout and stderr.
(define (vhc-link args)
  (run-capture (string-append "timeout 120 " (scheme-bin) " --script bin/vhc-link "
                              args)))

;; Runs the exe at path with the shell words args, from directory cd
;; (#f: the current one).
(define (run-exe cd path args)
  (run-capture (string-append (if cd (string-append "cd " cd " && ") "")
                              "timeout 120 " path args)))

;; text with "vhc-run: " at the start of a line made "main: ".
(define (as-exe-stderr text)
  (apply string-append
         (map (lambda (l)
                (string-append (if (starts-with? l "vhc-run: ")
                                   (string-append "main: "
                                                  (substring l 9 (string-length l)))
                                   l)
                               "\n"))
              (split-lines text))))

;; The stdout of case c run as exe: for args and rts-args, argv[0]
;; is exe. It is the first line, and rts-args prints it twice.
(define (as-exe-stdout c text exe)
  (if (member c '("args" "rts-args"))
      (let ([lines (split-lines text)])
        (apply string-append
               (map (lambda (l) (string-append (if (string=? l (car lines)) exe l) "\n"))
                    lines)))
      text))

;; Links case dir, compiled into out, to exe. extra: more options.
(define (link-case dir out exe extra)
  (vhc-link (string-append "--obj " out " --obj " ghc-out extra " --out " exe " "
                           dir "/main.vcore")))

;; The Chez binary the #! line should name: scheme-bin, symlinks
;; resolved.
(define link-scheme
  (let-values ([(st o e) (run-capture (string-append "readlink -f \"$(command -v "
                                                     (scheme-bin) ")\""))])
    (car (split-lines o))))

(for-each
 (lambda (c)
   (let* ([dir (string-append main-root "/" c)]
          [native? (file-exists? (string-append dir "/native"))]
          [stderr-first? (file-exists? (string-append dir "/stderr-first"))]
          [status (string->number (first-line (string-append dir "/status")))]
          [args-file (string-append dir "/args")]
          [args (if (file-exists? args-file)
                    (string-append " " (first-line args-file))
                    "")]
          [stderr (as-exe-stderr (slurp (string-append dir "/stderr")))])
     (when (or cc? (not native?))
       (for-each
        (lambda (level)
          (let* ([out (string-append work "/main-" c "-" level)]
                 [exe-dir (string-append work "/link-" c "-" level)]
                 [exe (string-append exe-dir "/main")]
                 [stdout (as-exe-stdout c (slurp (string-append dir "/stdout")) exe)]
                 [label (string-append "link/" c " at " level)])
            (system (string-append "mkdir -p " exe-dir))
            (let-values ([(st o e)
                          (link-case dir out exe (case-natives c level out native?))])
              (check-equal! (string-append label ": link") '(0 "" "") (list st o e)))
            (let-values ([(st o e) (run-exe #f exe args)])
              (check-equal! (string-append label ": stdout") stdout o)
              (check-equal! (string-append label ": stderr") stderr e)
              (check-equal! (string-append label ": status") status st))
            (unless (or (string=? stdout "") (string=? stderr ""))
              (let-values ([(st o e) (run-exe #f exe (string-append args " 2>&1"))])
                (check-equal! (string-append label ": order")
                              (if stderr-first?
                                  (string-append stderr stdout)
                                  (string-append stdout stderr))
                              o)))))
        '("3" "2")))))
 cases)

;; The #! line and the mode, on exit-failure.
(let ([exe (string-append work "/link-exit-failure-3/main")])
  (let-values ([(st o e) (run-capture (string-append "head -n 1 " exe))])
    (check-equal! "link: the #! line"
                  (string-append "#!" link-scheme " --script\n")
                  o))
  (check-equal! "link: executable" 0 (system (string-append "test -x " exe))))

;; The .so files of dir's units main and ghc-internal.
(define (so-files dir)
  (apply append
         (map (lambda (unit)
                (let ([d (string-append dir "/" unit)])
                  (if (file-directory? d)
                      (map (lambda (f) (string-append d "/" f))
                           (filter (lambda (f) (string=? (path-extension f) "so"))
                                   (directory-list d)))
                      '())))
              '("main" "ghc-internal"))))

;; The objects are vfasl (D257), at both levels, ghc-out's too.
(for-each
 (lambda (dir)
   (let ([sos (so-files dir)])
     (check! (string-append dir ": has objects") (pair? sos))
     (for-each (lambda (f) (check! (string-append f ": vfasl") (vfasl-object? f)))
               sos)))
 (cons ghc-out
       (map (lambda (c) (string-append work "/main-" c))
            '("normal-3" "normal-2" "static-root-3" "static-root-2"))))

;; The kinds of exe's entries in order, with no headers and with
;; repeats merged. A linked exe gives (fasl vfasl fasl): the runtime's
;; objects, the program's, the trailer. The exes ran above with the
;; expected output.
(define (kind-runs exe)
  (let loop ([ks (filter (lambda (k) (not (eq? k 'header))) (fasl-entry-kinds exe))]
             [acc '()])
    (cond
      [(null? ks) (reverse acc)]
      [(and (pair? acc) (eq? (car acc) (car ks))) (loop (cdr ks) acc)]
      [else (loop (cdr ks) (cons (car ks) acc))])))

(for-each
 (lambda (c)
   (for-each
    (lambda (level)
      (check-equal! (string-append "link/" c " at " level ": fasl, vfasl, fasl")
                    '(fasl vfasl fasl)
                    (kind-runs (string-append work "/link-" c "-" level "/main"))))
    '("3" "2")))
 '("normal" "static-root"))

;; Another cwd, and an exe with another name.
(define elsewhere (string-append work "/elsewhere"))
(define cwd2 (string-append work "/cwd2"))
(system (string-append "rm -rf " elsewhere " " cwd2 " && mkdir -p " elsewhere " " cwd2))
(define prog-x (string-append (current-directory) "/" elsewhere "/prog-x"))

;; Links case c (compiled at 3) to prog-x and runs it from cwd2.
(define (link-run-x c)
  (let-values ([(st o e) (link-case (string-append main-root "/" c)
                                    (string-append work "/main-" c "-3") prog-x "")])
    (check-equal! (string-append "link: " c " as prog-x") '(0 "" "") (list st o e)))
  (run-exe cwd2 prog-x ""))

(let-values ([(st o e) (link-run-x "killed")])
  (check-equal! "link: killed, elsewhere"
                '("flushed\n" "prog-x: main thread exited (uncaught exception)\n" 250)
                (list o e st)))
(let-values ([(st o e) (link-run-x "panic")])
  (check-equal! "link: panic, elsewhere"
                '("flushed\n" "prog-x: internal error: panic: boom\n" 2)
                (list o e st)))
(let-values ([(st o e) (link-run-x "exit-failure")])
  (check-equal! "link: exit-failure, elsewhere" '("written\n" "" 3) (list o e st)))

;; +RTS in a linked exe.
(let ([exe (string-append work "/link-args-3/main")]
      [st-file (string-append rts-work "/link-st")])
  (let-values ([(st o e) (run-exe #f exe (string-append " +RTS -s" st-file " -RTS x"))])
    (check-equal! "link rts: -s<file>" (list 0 (string-append exe "\nx\n") "")
                  (list st o e))
    (let ([text (slurp st-file)])
      (check! "link rts: -s<file>: the first line"
              (starts-with? text (string-append "'" exe "' 'x' +RTS '-s" st-file "' \n")))
      (check! "link rts: -s<file>: the report" (report? text))
      (check! "link rts: -s<file>: INIT + MUT + GC + EXIT = Total" (adds-up? text))))
  (let-values ([(st o e) (run-exe #f exe " +RTS --info -RTS")])
    (check-equal! "link rts: --info" (list 0 info-text "") (list st o e))))

;; A LIB that is gone when the exe runs.
(when cc?
  (let ([lib (string-append work "/native-gone.so")]
        [exe (string-append work "/link-uncaught-3/gone")])
    (system (string-append "cp " native-lib " " lib))
    (let-values ([(st o e) (link-case (string-append main-root "/uncaught")
                                      (string-append work "/main-uncaught-3") exe
                                      (string-append " --native " lib))])
      (check-equal! "link: a LIB to delete" '(0 "" "") (list st o e)))
    (delete-file lib)
    (let-values ([(st o e) (run-exe #f exe "")])
      (check-equal! "link: a deleted LIB: status, stdout" '(2 "") (list st o))
      (check! "link: a deleted LIB: the message"
              (starts-with? e (string-append "gone: " (current-directory) "/" lib
                                             ": load failed: "))))))

;;; vhc-link problems: exit 2, the EXE that was there keeps its bytes,
;;; and no EXE.tmp

(define bad-exe (string-append work "/link-bad/main"))
(system (string-append "rm -rf " work "/link-bad && mkdir -p " work "/link-bad"))

;; Writes "OLD" at bad-exe, runs vhc-link with args and checks that it
;; fails with no stdout and leaves bad-exe as it was. Gives stderr.
(define (link-fails label args)
  (with-output-to-file bad-exe (lambda () (display "OLD")) 'replace)
  (let-values ([(st o e) (vhc-link args)])
    (check-equal! (string-append label ": status, stdout") '(2 "") (list st o))
    (check-equal! (string-append label ": EXE kept") "OLD" (slurp bad-exe))
    e))

;; link-fails with stderr, and no EXE.tmp left.
(define (check-link-fails! label args stderr)
  (check-equal! label stderr (link-fails label args))
  (check! (string-append label ": no EXE.tmp")
          (not (file-exists? (string-append bad-exe ".tmp")))))

;; The args that link main/normal with gi as the second --obj.
(define (normal-link-args gi)
  (string-append "--obj " normal-out " --obj " gi " --out " bad-exe " " normal-core))

(check-link-fails! "link: a root module missing"
                   (normal-link-args (string-append work "/no-root"))
                   (string-append "vhc-link: no object for ghc-internal:"
                                  "GHC.Internal.IO.Exception (a runtime root)\n"))
(check-link-fails! "link: a root binder missing"
                   (normal-link-args (string-append work "/no-root-binder"))
                   (string-append "vhc-link: unresolved external ghc-internal:"
                                  "GHC.Internal.IO.Exception.blockedIndefinitelyOnSTM\n"))
(check-link-fails! "link: a bad .vbi in the dirs" (normal-link-args junk-gi)
                   (string-append "vhc-link: " (gi-vbi junk-gi "Junk")
                                  ": not a backend interface\n"))
(check-link-fails! "link: not a main module"
                   (string-append "--obj " normal-out " --out " bad-exe " " root
                                  "/arith/main.vcore")
                   (string-append "vhc-link: " root "/arith/main.vcore: no :Main.main in"
                                  " main:Main (not a main module)\n"))
(check-link-fails! "link: --out in a missing dir"
                   (string-append "--obj " normal-out " --out " work "/nope/main "
                                  normal-core)
                   (string-append "vhc-link: " work "/nope: no such directory\n"))

;; The trial load (D248 (5)): a module .so that doesn't load is exit 2
;; at link time. A Main.so from another runtime build would be the
;; real case; junk is a cheap stand-in for any load failure.
(let ([dir (string-append work "/main-normal-junk")])
  (system (string-append "rm -rf " dir " && cp -r " normal-out " " dir))
  (with-output-to-file (string-append dir "/main/Main.so") (lambda () (display "junk"))
    'replace)
  (let ([e (link-fails "link: a .so that doesn't load"
                       (string-append "--obj " dir " --obj " ghc-out " --out " bad-exe " "
                                      normal-core))])
    (check! "link: a .so that doesn't load: the message"
            (starts-with? e (string-append "vhc-link: " dir
                                           "/main/Main.so: load failed: ")))
    (check! "link: a .so that doesn't load: no EXE.tmp"
            (not (file-exists? (string-append bad-exe ".tmp"))))))

;; A failure inside the write: EXE.tmp is a directory.
(let ([tmp (string-append bad-exe ".tmp")])
  (system (string-append "mkdir -p " tmp))
  (let ([e (link-fails "link: EXE.tmp a directory" (normal-link-args ghc-out))])
    (check! "link: EXE.tmp a directory: the message"
            (starts-with? e "vhc-link: i/o error: ")))
  (system (string-append "rm -rf " tmp)))
