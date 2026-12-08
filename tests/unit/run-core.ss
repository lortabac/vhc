;;; The programs of tests/run/core, end to end (S05.T03): hand-written
;;; Core compiled with bin/vhc-backend and run with bin/vhc-run.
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
        (only (tests run-hs) top-occs sh-quote name-of distinct expected-status))

(define work "build/test-run-core")
(define root "tests/run/core")

(system (string-append "rm -rf " work " && mkdir -p " work))

;; The subdirs of dir that hold an order file, sorted.
(define (programs-in dir)
  (filter (lambda (d) (file-exists? (string-append dir "/" d "/order")))
          (list-sort string<? (directory-list dir))))

(define (vhc-backend args)
  (run-capture (string-append "timeout 300 " (scheme-bin) " --script bin/vhc-backend " args)))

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
                                          (map (lambda (d) (string-append " --iface-dir " d))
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
                        (vhc-run (string-append "--obj " out " --obj " ghc-out " --core " dir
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
;;; optional. A native case needs a C library with errorBelch2 and the
;;; seed, so it runs only when cc is on PATH. A case with both stdout
;;; and stderr runs a second time with 2>&1, to check their order:
;;; stdout first, or stderr first with a stderr-first file.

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
;; (cbits/PrelIOUtils.c).
(define (build-native!)
  (system (string-append "mkdir -p " native-dir "/ghc-internal"))
  (with-output-to-file (string-append native-dir "/errorbelch2.c")
    (lambda ()
      (display "#include \"Rts.h\"\n")
      (display "void errorBelch2(const char *s, char *t);\n")
      (display "void errorBelch2(const char *s, char *t) { errorBelch(s, t); }\n"))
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

;; The vhc-run args that run case dir, compiled into out.
(define (main-args dir out native?)
  (let* ([file (string-append dir "/args")]
         [args (if (file-exists? file) (string-append " " (first-line file)) "")])
    (string-append "--main --obj " out " --obj " ghc-out
                   (if native? (string-append " --native " native-lib) "")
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
                 [label (string-append "main/" c " at " level)]
                 [cmd (main-args dir out native?)])
            (compile-file! dir "main.vcore" level out (list ghc-out))
            (let-values ([(st o e) (vhc-run cmd)])
              (check-text! (string-append label ": stdout") (string-append dir "/stdout")
                           o (string-append out "/stdout"))
              (check-equal! (string-append label ": stderr") stderr e)
              (check-equal! (string-append label ": status") status st))
            (unless (or (string=? stdout "") (string=? stderr ""))
              (let-values ([(st o e) (vhc-run (string-append cmd " 2>&1"))])
                (check-equal! (string-append label ": order")
                              (if stderr-first?
                                  (string-append stderr stdout)
                                  (string-append stdout stderr))
                              o)))))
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
                            (map gi-load '("GHC.Internal.Control.Exception.Base"
                                           "GHC.Internal.IO.Exception"))
                            (list (string-append "load native " (current-directory) "/"
                                                 lib)))
                    (split-lines e)))))
