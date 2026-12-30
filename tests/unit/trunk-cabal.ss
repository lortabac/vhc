;;; Tests for tools/trunk-cabal.sh (D251) on the project
;;; tests/run/cabal/hello. Scratch files go in build/test-trunk-cabal.
;;;
;;; cabal, GHC and the plugin are real, offline. make test has no boot
;;; store, so GHC uses its own global db instead of the store's
;;; (VHC_TRUNK_DB). SCHEME is a fake sh script that stands in for the
;;; helper (tools/trunk-native.ss), vhc-backend and vhc-link, as in
;;; tests/unit/trunk-hc.ss: it logs its arguments and takes its exit
;;; status from a file.
(import (chezscheme) (tests harness)
        (only (tests unit-util) run-capture slurp slurp-or-empty contains? split-lines
              sh-quote ghc-bin))

(define dir (string-append (current-directory) "/build/test-trunk-cabal"))
(define script (string-append (current-directory) "/tools/trunk-cabal.sh"))
(define project (string-append (current-directory) "/tests/run/cabal/hello"))
(define boot (string-append dir "/boot"))
(define obj (string-append boot "/obj"))
(define fake (string-append dir "/fake-scheme"))
(define log-file (string-append dir "/log"))
(define plugin (string-append (current-directory) "/build/plugin/libvhc-export.so"))

(let ([core (string-append boot "/core")])
  (system (string-append "rm -rf " (sh-quote dir) " && mkdir -p " (sh-quote core)
                         " " (sh-quote obj))))

;; The fake SCHEME: as trunk-hc.ss's. Log line: name|arg1|arg2...
;; With DIR/stubs, the backend writes a stub in the library's unit.
(with-output-to-file fake
  (lambda ()
    (display
     (string-append
      "#!/bin/sh\n"
      "d=" (sh-quote dir) "\n"
      "case \"$*\" in\n"
      "  *'tools/trunk-native.ss --stubs'*) t=stubs ;;\n"
      "  *tools/trunk-native.ss*) t=helper ;;\n"
      "  */bin/vhc-backend*) t=backend ;;\n"
      "  */bin/vhc-link*) t=link ;;\n"
      "  *) t=other ;;\n"
      "esac\n"
      "{ printf '%s' \"$t\"; for a do printf '|%s' \"$a\"; done; echo; } >> \"$d/log\"\n"
      "st=0\n"
      "[ -f \"$d/$t.status\" ] && st=$(cat \"$d/$t.status\")\n"
      "[ $st = 0 ] || exit $st\n"
      "[ $t = helper ] && cat \"$d/libs\"\n"
      "if [ $t = stubs ]; then\n"
      "  while [ \"$1\" != --stubs ]; do shift; done\n"
      "  echo \"$6\"\n"
      "fi\n"
      "if [ $t = backend ] && [ -f \"$d/stubs\" ]; then\n"
      "  while [ $# -gt 0 ]; do [ \"$1\" = --out ] && o=$2; shift; done\n"
      "  mkdir -p \"$o/hello-0.1-inplace\" && : > \"$o/hello-0.1-inplace/Greet.capi.c\"\n"
      "fi\n"
      "if [ $t = link ]; then\n"
      "  while [ $# -gt 0 ]; do [ \"$1\" = --out ] && out=$2; shift; done\n"
      "  echo exe > \"$out\"\n"
      "fi\n"
      "exit 0\n"))))
(system (string-append "chmod +x " (sh-quote fake)))
(with-output-to-file (string-append dir "/libs")
  (lambda () (display "/l/libvhc-a.so\n")))

;; GHC's global db: it stands in for the store's db.
(define global-db
  (let-values ([(st out err) (run-capture (string-append (ghc-bin)
                                                         " --print-global-package-db"))])
    (if (and (= st 0) (pair? (split-lines out))) (car (split-lines out)) "/nonexistent")))

;; A CABAL_DIR the script must not use.
(define elsewhere (string-append dir "/elsewhere"))

(define env
  (string-append "env -u TRUNK_OBJ -u VHC_TRUNK_HC -u CABAL_CONFIG BOOT_DIR=" (sh-quote boot)
                 " VHC_TRUNK_DB=" (sh-quote global-db)
                 " VHC_PLUGIN=" (sh-quote plugin)
                 " SCHEME=" (sh-quote fake)
                 " GHC=" (sh-quote (ghc-bin))
                 " CABAL_DIR=" (sh-quote elsewhere)))

;; Runs trunk-cabal.sh with args (a sh string), after a fresh log and
;; the given statuses ((name . n) pairs). extra: more NAME=VALUE words
;; for env, or "". Exit status, stdout, stderr.
(define (run-cabal-env statuses extra args)
  (system (string-append "rm -f " (sh-quote log-file) " " (sh-quote dir) "/*.status"))
  (for-each (lambda (status)
              (with-output-to-file (string-append dir "/" (car status) ".status")
                (lambda () (display (cdr status)) (newline))))
            statuses)
  (run-capture (string-append env " " extra " timeout -k 10 300 " (sh-quote script) " "
                              args)))

(define (run-cabal statuses args)
  (run-cabal-env statuses "" args))

;; s split at each |.
(define (split-bars s)
  (let loop ([cs (string->list s)] [cur '()] [acc '()])
    (cond
      [(null? cs) (reverse (cons (list->string (reverse cur)) acc))]
      [(char=? (car cs) #\|) (loop (cdr cs) '() (cons (list->string (reverse cur)) acc))]
      [else (loop (cdr cs) (cons (car cs) cur) acc)])))

(define (calls)
  (map split-bars (split-lines (slurp-or-empty log-file))))

(define (call-names)
  (map car (calls)))

;; The arguments of the first call named name, or #f.
(define (call-args name)
  (let ([c (find (lambda (c) (string=? (car c) name)) (calls))])
    (and c (cdr c))))

;; The files under d (find -type f), sorted, as one string.
(define (files-under d)
  (let-values ([(st out err)
                (run-capture (string-append "cd " (sh-quote d)
                                            " && find . -type f | LC_ALL=C sort"))])
    out))

;;; A build. The work dir has a space.

(define work (string-append dir "/work dir"))
(define core (string-append work "/vhc/core"))
(define lib-vcore (string-append core "/hello-0.1-inplace/Greet.vcore"))
(define main-vcore (string-append core "/hello-0.1-inplace-hello/Main.vcore"))

;; A work dir from an older run, with the marker: its stray .vcore
;; must go.
(system (string-append "mkdir -p " (sh-quote (string-append core "/old"))
                       " && echo old > " (sh-quote (string-append core "/old/Old.vcore"))
                       " && : > " (sh-quote (string-append work "/.trunk-cabal"))))

(define (args-of w name extra)
  (string-append (sh-quote project) " " (sh-quote w) " " name " -O0" extra))

(define project-files (files-under project))

(let-values ([(st out err) (run-cabal '() (args-of work "hello" ""))])
  (check-equal! "build: exit 0" 0 st)
  (check! "build: stdout is cabal's" (contains? out "Compiling Main"))
  (check! "build: no message of ours" (not (contains? (string-append out err) "trunk-cabal:")))
  (check-equal! "build: the calls" '("helper" "backend" "link") (call-names))
  (check-equal! "build: the helper's work dir" (string-append work "/vhc/work")
                (list-ref (call-args "helper") 8))
  ;; The glob's order is the locale's.
  (check-equal! "build: the backend's arguments"
                (list "compile" "--out" (string-append work "/vhc/obj") "--iface-dir" obj
                      main-vcore lib-vcore)
                (let ([args (list-tail (call-args "backend") 2)])
                  (append (list-head args 5) (list-sort string<? (list-tail args 5)))))
  (check-equal! "build: the link's arguments"
                (list "--obj" (string-append work "/vhc/obj") "--obj" obj
                      "--native" "/l/libvhc-a.so"
                      "--out" (string-append work "/hello") "--" main-vcore)
                (list-tail (call-args "link") 2))
  (check-equal! "build: one dir per unit, the old .vcore gone"
                "./hello-0.1-inplace-hello/Main.vcore\n./hello-0.1-inplace/Greet.vcore\n"
                (files-under core))
  (check! "build: the root is the exe's Main"
          (contains? (slurp main-vcore) "(e \"main\" \":Main\" \"main\")"))
  (check! "build: the library has no root"
          (not (contains? (slurp lib-vcore) "\":Main\"")))
  (check! "build: the executable" (file-exists? (string-append work "/hello")))
  (check-equal! "build: GHC linked nothing" ""
                (let-values ([(st out err)
                              (run-capture (string-append "find " (sh-quote work)
                                                          "/dist -type f -name hello"))])
                  out))
  (check! "build: the CABAL-ARGs reach cabal (-O0)"
          (contains? (files-under (string-append work "/dist")) "/noopt/"))
  (check! "build: cabal's dir and store are in WORK-DIR"
          (and (file-exists? (string-append work "/cabal/config"))
               (file-exists? (string-append work "/store"))))
  (check! "build: the caller's CABAL_DIR is not used" (not (file-exists? elsewhere)))
  (check-equal! "build: the project dir gets nothing" project-files (files-under project))
  (check! "build: the ghc shim names the db"
          (contains? (slurp (string-append work "/hc/ghc"))
                     (string-append "-clear-package-db -package-db '" global-db "'")))
  (check! "build: the ghc-pkg shim names the db"
          (contains? (slurp (string-append work "/hc/ghc-pkg"))
                     (string-append "'--global-package-db=" global-db "'"))))

;;; A stub in the library's unit: the stub library is the first
;;; --native.

(with-output-to-file (string-append dir "/stubs") (lambda () (display "")))
(let-values ([(st out err) (run-cabal '() (args-of work "hello" ""))])
  (let ([lib (string-append work "/vhc/lib/libvhc-main.so")])
    (check-equal! "stubs: the calls" '(0 ("helper" "backend" "stubs" "link"))
                  (list st (call-names)))
    (check-equal! "stubs: the --stubs dirs and libraries"
                  (list (string-append work "/vhc/work") (string-append work "/vhc/obj")
                        lib "/l/libvhc-a.so" "--")
                  (list-tail (call-args "stubs") 9))
    (check-equal! "stubs: the link's natives"
                  (list "--native" lib "--native" "/l/libvhc-a.so")
                  (list-head (list-tail (call-args "link") 6) 4))))
(delete-file (string-append dir "/stubs"))

;;; Failures of the VHC steps

(define (failing statuses)
  (let-values ([(st out err) (run-cabal statuses (args-of work "hello" ""))])
    (list st (call-names))))

(check-equal! "backend diag: exit 1" '(1 ("helper" "backend")) (failing '(("backend" . 1))))
(check-equal! "backend failure: exit 2" '(2 ("helper" "backend")) (failing '(("backend" . 2))))
(check-equal! "a build again: exit 0" '(0 ("helper" "backend" "link")) (failing '()))
(check! "a build again: the exe" (file-exists? (string-append work "/hello")))
(check-equal! "link failure: exit 2" '(2 ("helper" "backend" "link"))
              (failing '(("link" . 2))))
(check! "link failure: the old exe is gone" (not (file-exists? (string-append work "/hello"))))
(let-values ([(st out err) (run-cabal '(("helper" . 2)) (args-of work "hello" ""))])
  (check-equal! "helper failure: exit 2, no other call" '(2 ("helper")) (list st (call-names)))
  (check! "helper failure: the message" (contains? err "trunk-cabal: TRUNK_OBJ"))
  (check-equal! "helper failure: cabal never ran" "" (files-under core)))

;;; Other projects: a cabal failure, two roots

;; Copies the fixture into dir/name, then runs the sh command edit in
;; it.
(define (variant! name edit)
  (let ([d (string-append dir "/" name)])
    (system (string-append "rm -rf " (sh-quote d) " && cp -R " (sh-quote project) " "
                           (sh-quote d) " && cd " (sh-quote d) " && " edit))
    d))

(let* ([bad (variant! "bad" (string-append "printf 'module Greet where\\ngreet :: Int\\n"
                                            "greet = True\\n' > src/Greet.hs"))]
       [w (string-append dir "/w-bad")])
  (let-values ([(st out err) (run-cabal '() (string-append (sh-quote bad) " " (sh-quote w)
                                                           " hello -O0"))])
    (check-equal! "cabal failure: exit 1, no compile" '(1 ("helper")) (list st (call-names)))
    (check! "cabal failure: GHC's message" (contains? (string-append out err)
                                                      "Couldn't match"))))

;; The library also has a module Main with a main: GHC gives it a
;; :Main.main too.
(let* ([two (variant! "two"
                      (string-append "sed -i 's/exposed-modules:  Greet/exposed-modules:"
                                     "  Greet, Main/' hello.cabal"
                                     " && printf 'module Main where\\nmain :: IO ()\\n"
                                     "main = pure ()\\n' > src/Main.hs"))]
       [w (string-append dir "/w-two")])
  (let-values ([(st out err) (run-cabal '() (string-append (sh-quote two) " " (sh-quote w)
                                                           " hello -O0"))])
    (check-equal! "two roots: exit 2, no compile" '(2 ("helper")) (list st (call-names)))
    (check! "two roots: the message" (contains? err "2 modules define :Main.main"))))

;;; Usage and the work dir

(define (check-refused-env! name extra args message)
  (let-values ([(st out err) (run-cabal-env '() extra args)])
    (check-equal! (string-append name ": exit 2, no call") '(2 ()) (list st (call-names)))
    (check! (string-append name ": the message") (contains? err message))))

(define (check-refused! name args message)
  (check-refused-env! name "" args message))

(check-refused! "no EXE-NAME" (string-append (sh-quote project) " " (sh-quote work))
                "want PROJECT-DIR WORK-DIR EXE-NAME")
(check-refused! "a bad EXE-NAME" (args-of work "a/b" "") "not an exe name: a/b")
(check-refused! "an EXE-NAME like a flag" (args-of work "-v" "") "not an exe name: -v")
(check-refused! "an EXE-NAME of WORK-DIR's own" (args-of work "store" "")
                "EXE-NAME store is taken in WORK-DIR")
(check-refused! "an EXE-NAME like the marker" (args-of work ".trunk-cabal" "")
                "EXE-NAME .trunk-cabal is taken in WORK-DIR")
;; true is a sh builtin: command -v gives no path.
(check-refused-env! "a ghc-pkg with no path" "GHC_PKG=true" (args-of work "hello" "")
                    "ghc-pkg is not a file: true")
(check-refused-env! "GHC is trunk-hc"
                    (string-append "GHC=" (sh-quote (string-append (current-directory)
                                                                   "/tools/trunk-hc.sh")))
                    (args-of work "hello" "") "runs trunk-hc: set GHC to the real GHC")
(check-refused! "no project" (string-append (sh-quote (string-append dir "/nope")) " "
                                            (sh-quote work) " hello")
                "no project dir")
(check-refused! "a ; in WORK-DIR" (args-of (string-append dir "/a;b") "hello" "")
                "WORK-DIR must not have")
(check! "a ; in WORK-DIR: not made" (not (file-exists? (string-append dir "/a;b"))))

;; A work dir with no marker: exit 2, its files kept.
(let ([w (string-append dir "/mine")])
  (system (string-append "mkdir -p " (sh-quote (string-append w "/vhc"))
                         " && echo mine > " (sh-quote (string-append w "/vhc/mine.txt"))))
  (check-refused! "WORK-DIR not ours" (args-of w "hello" "") "exists and is not ours")
  (check! "WORK-DIR not ours: its files are kept"
          (file-exists? (string-append w "/vhc/mine.txt"))))
