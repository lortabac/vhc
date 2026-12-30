;;; Tests for tools/trunk-hc.sh (D251) and its helper
;;; tools/trunk-native.ss. Scratch files go in build/test-trunk-hc.
;;;
;;; GHC and the plugin are real. make test has no boot store, so GHC
;;; uses its own global db instead of the store's (VHC_TRUNK_DB).
;;; SCHEME is a fake sh script that stands in for the helper,
;;; vhc-backend and vhc-link: it logs its arguments and takes its exit
;;; status from a file.
;;;
;;; The real helper needs a store to pass, so here it only runs on
;;; its failures (no db, usage) and on --stubs with no stubs.
(import (chezscheme) (tests harness)
        (only (tests unit-util) run-capture slurp slurp-or-empty contains? starts-with?
              split-lines sh-quote scheme-command ghc-bin))

(define dir (string-append (current-directory) "/build/test-trunk-hc"))
(define script (string-append (current-directory) "/tools/trunk-hc.sh"))
(define boot (string-append dir "/boot"))
(define obj (string-append boot "/obj"))
(define fake (string-append dir "/fake-scheme"))
(define log-file (string-append dir "/log"))
(define main-dir (string-append (current-directory) "/tests/run/main"))
(define plugin (string-append (current-directory) "/build/plugin/libvhc-export.so"))

(let ([core (string-append boot "/core")])
  (system (string-append "rm -rf " (sh-quote dir) " && mkdir -p " (sh-quote core)
                         " " (sh-quote obj))))

;; The fake SCHEME. It tells the call apart by its arguments: stubs
;; (the helper's --stubs), helper, backend or link. Log line:
;; name|arg1|arg2... Exit status: the number in DIR/<name>.status,
;; else 0. The helper writes its cwd to DIR/helper.cwd and prints
;; DIR/libs; stubs prints its OUT.so; the backend writes
;; OUT/main/Main.capi.c when DIR/stubs is there; the link writes its
;; --out.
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
      "if [ $t = helper ]; then\n"
      "  pwd > \"$d/helper.cwd\"\n"
      "  cat \"$d/libs\"\n"
      "fi\n"
      "if [ $t = stubs ]; then\n"
      "  while [ \"$1\" != --stubs ]; do shift; done\n"
      "  echo \"$6\"\n"
      "fi\n"
      "if [ $t = backend ] && [ -f \"$d/stubs\" ]; then\n"
      "  while [ $# -gt 0 ]; do [ \"$1\" = --out ] && o=$2; shift; done\n"
      "  mkdir -p \"$o/main\" && : > \"$o/main/Main.capi.c\"\n"
      "fi\n"
      "if [ $t = link ]; then\n"
      "  while [ $# -gt 0 ]; do [ \"$1\" = --out ] && out=$2; shift; done\n"
      "  echo exe > \"$out\"\n"
      "fi\n"
      "exit 0\n"))))
(system (string-append "chmod +x " (sh-quote fake)))
(with-output-to-file (string-append dir "/libs")
  (lambda () (display "/l/libvhc-a.so\n/l/b c/libvhc-b.so\n")))

;; The first line of what GHC prints for flag, or "/nonexistent".
(define (ghc-line flag)
  (let-values ([(st out err) (run-capture (string-append (ghc-bin) " " flag))])
    (if (and (= st 0) (pair? (split-lines out))) (car (split-lines out)) "/nonexistent")))

;; GHC's global db: it stands in for the store's db.
(define global-db (ghc-line "--print-global-package-db"))

;; The library paths trunk-hc gives the helper: the Makefile's
;; LIBDIRS, with YCHR's dir from build/.toolchain.
(define libdirs
  (let* ([lines (split-lines (slurp "build/.toolchain"))]
         [line (find (lambda (l) (starts-with? l "ychr dir: ")) lines)]
         [ychr (if line (substring line 10 (string-length line)) "?")])
    (string-append ".::build/obj:build/gen:" ychr "/scheme::build/ychr-rt")))

;; The environment of a run.
(define env
  (string-append "env -u TRUNK_OBJ -u VHC_TRUNK_HC BOOT_DIR=" (sh-quote boot)
                 " VHC_TRUNK_DB=" (sh-quote global-db)
                 " VHC_PLUGIN=" (sh-quote plugin)
                 " SCHEME=" (sh-quote fake)
                 " GHC=" (sh-quote (ghc-bin))))

;; Runs trunk-hc.sh in cwd with args (a sh string), after a fresh log
;; and the given statuses ((name . n) pairs). extra: more NAME=VALUE
;; words for env, or "". Exit status, stdout, stderr.
(define (run-hc-env cwd statuses extra args)
  (system (string-append "rm -f " (sh-quote log-file) " " (sh-quote dir) "/*.status"))
  (for-each (lambda (status)
              (with-output-to-file (string-append dir "/" (car status) ".status")
                (lambda () (display (cdr status)) (newline))))
            statuses)
  (run-capture (string-append "cd " (sh-quote cwd) " && " env " " extra
                              " timeout -k 10 120 " (sh-quote script) " " args)))

(define (run-hc cwd statuses args)
  (run-hc-env cwd statuses "" args))

;; s split at each |.
(define (split-bars s)
  (let loop ([cs (string->list s)] [cur '()] [acc '()])
    (cond
      [(null? cs) (reverse (cons (list->string (reverse cur)) acc))]
      [(char=? (car cs) #\|) (loop (cdr cs) '() (cons (list->string (reverse cur)) acc))]
      [else (loop (cdr cs) (cons (car cs) cur) acc)])))

;; The fake's calls, each a list: the name, then the arguments.
(define (calls)
  (map split-bars (split-lines (slurp-or-empty log-file))))

;; The names of the calls.
(define (call-names)
  (map car (calls)))

;; The arguments of the first call named name, or #f.
(define (call-args name)
  (let ([c (find (lambda (c) (string=? (car c) name)) (calls))])
    (and c (cdr c))))

;;; A build, as make bench-build runs it. The paths have a space.

(define work (string-append dir "/work dir"))
(define vhc-dir (string-append work "/o/vhc-trunk"))
(define exe (string-append work "/Modules"))

(define bench-args
  (string-append "-package-env - -O0 -j1 -rtsopts -hide-all-packages -package base"
                 " --make Modules.hs -iModules"
                 " -outputdir " (sh-quote (string-append work "/o"))
                 " -o " (sh-quote exe)))

;; A V from an older build, with trunk-hc's marker: its stray .vcore
;; must go.
(let ([old (string-append vhc-dir "/core/main")])
  (system (string-append "mkdir -p " (sh-quote old)
                         " && echo old > " (sh-quote (string-append old "/Old.vcore"))
                         " && : > " (sh-quote (string-append vhc-dir "/.trunk-hc")))))

(let-values ([(st out err) (run-hc main-dir '() bench-args)])
  (check-equal! "build: exit 0" 0 st)
  (check! "build: stdout is GHC's" (contains? out "Compiling Main"))
  (check! "build: no message of ours" (not (contains? (string-append out err) "trunk-hc:")))
  (check-equal! "build: the calls" '("helper" "backend" "link") (call-names))
  (check-equal! "build: the helper's arguments"
                (list "--libdirs" libdirs "--libexts" ".sls"
                      "--program" "tools/trunk-native.ss" (string-append boot "/core") obj
                      (string-append vhc-dir "/work"))
                (call-args "helper"))
  (check-equal! "build: the helper runs from the repo root"
                (string-append (current-directory) "\n")
                (slurp-or-empty (string-append dir "/helper.cwd")))
  (check-equal! "build: the backend's arguments"
                (list "compile" "--out" (string-append vhc-dir "/obj") "--iface-dir" obj
                      (string-append vhc-dir "/core/main/Lib.vcore")
                      (string-append vhc-dir "/core/main/Main.vcore"))
                (list-tail (call-args "backend") 2))
  (check-equal! "build: the link's arguments"
                (list "--obj" (string-append vhc-dir "/obj") "--obj" obj
                      "--native" "/l/libvhc-a.so" "--native" "/l/b c/libvhc-b.so"
                      "--out" exe "--" (string-append vhc-dir "/core/main/Main.vcore"))
                (list-tail (call-args "link") 2))
  (check-equal! "build: the .vcore files" '("Lib.vcore" "Main.vcore")
                (list-sort string<? (directory-list (string-append vhc-dir "/core/main"))))
  (check! "build: the executable" (file-exists? exe)))

;; A user +RTS with no -RTS comes after our flags, so it can't take
;; -no-link or the plugin.
(let-values ([(st out err) (run-hc main-dir '() (string-append bench-args " +RTS -s"))])
  (check-equal! "+RTS with no -RTS: exit 0, all steps" '(0 ("helper" "backend" "link"))
                (list st (call-names)))
  (check! "+RTS with no -RTS: GHC's RTS stats" (contains? err "total memory in use")))

(let-values ([(st out err) (run-hc main-dir '() (string-append bench-args " -no-link"))])
  (check-equal! "-no-link: exit 0" 0 st)
  (check-equal! "-no-link: no link" '("helper" "backend") (call-names)))

;;; The program's C stubs: when the backend writes one, the helper's
;;; --stubs builds the library, and it is the first --native.

(define stub-lib (string-append vhc-dir "/lib/libvhc-main.so"))
(with-output-to-file (string-append dir "/stubs") (lambda () (display "")))

(let-values ([(st out err) (run-hc main-dir '() bench-args)])
  (check-equal! "stubs: exit 0" 0 st)
  (check-equal! "stubs: the calls" '("helper" "backend" "stubs" "link") (call-names))
  (check-equal! "stubs: the --stubs arguments"
                (list "--libdirs" libdirs "--libexts" ".sls"
                      "--program" "tools/trunk-native.ss" "--stubs"
                      (string-append boot "/core") obj (string-append vhc-dir "/work")
                      (string-append vhc-dir "/obj") stub-lib
                      "/l/libvhc-a.so" "/l/b c/libvhc-b.so"
                      "--" (string-append "-iquote" main-dir "/."))
                (call-args "stubs"))
  (check-equal! "stubs: the link's natives, the stub library first"
                (list "--native" stub-lib "--native" "/l/libvhc-a.so"
                      "--native" "/l/b c/libvhc-b.so")
                (list-head (list-tail (call-args "link") 6) 6)))

(let-values ([(st out err) (run-hc main-dir '(("stubs" . 2)) bench-args)])
  (check-equal! "stubs failure: exit 2, no link" '(2 ("helper" "backend" "stubs"))
                (list st (call-names)))
  (check! "stubs failure: the message" (contains? err "trunk-hc: the program's C stubs")))

;; The stubs' cc flags, as GHC's: -iquote for each source's dir, the
;; -I dirs (a list split at :, made absolute) and the -optc flags,
;; joined or not. A -optcxx flag is not one.
(let-values ([(st out err)
              (run-hc main-dir '()
                      (string-append bench-args " -Iinc:/abs/i -optc -DA -optc-DB"
                                     " -optcxx -DX -optcxx-DY"))])
  (check-equal! "stubs: the cc flags"
                (list 0 (list "--" (string-append "-iquote" main-dir "/.")
                              (string-append "-I" main-dir "/inc") "-I/abs/i"
                              "-DA" "-DB"))
                (list st (member "--" (call-args "stubs")))))

;; No stubs: no --stubs call. A library left in V/lib is wiped.
(delete-file (string-append dir "/stubs"))
(with-output-to-file stub-lib (lambda () (display "old")) 'replace)
(let-values ([(st out err) (run-hc main-dir '() bench-args)])
  (check-equal! "no stubs: no --stubs call" '(0 ("helper" "backend" "link"))
                (list st (call-names)))
  (check-equal! "no stubs: V/lib is wiped" '()
                (directory-list (string-append vhc-dir "/lib"))))

;;; Failures of the VHC steps

;; The exit status and the calls of a build with statuses.
(define (failing statuses)
  (let-values ([(st out err) (run-hc main-dir statuses bench-args)])
    (list st (call-names))))

(check-equal! "backend diag: exit 1" '(1 ("helper" "backend")) (failing '(("backend" . 1))))
(check-equal! "backend failure: exit 2" '(2 ("helper" "backend")) (failing '(("backend" . 2))))
(check-equal! "link failure: exit 2" '(2 ("helper" "backend" "link"))
              (failing '(("link" . 2))))
(let-values ([(st out err) (run-hc main-dir '(("helper" . 2)) bench-args)])
  (check-equal! "helper failure: exit 2, no other call" '(2 ("helper")) (list st (call-names)))
  (check! "helper failure: the message" (contains? err "trunk-hc: TRUNK_OBJ"))
  (check-equal! "helper failure: GHC never ran" '()
                (directory-list (string-append vhc-dir "/core"))))

;;; No Main, the default executable, a GHC error

(define src (string-append dir "/src"))
(system (string-append "mkdir -p " (sh-quote src) " && cp " (sh-quote main-dir) "/Hello.hs "
                       (sh-quote main-dir) "/Modules/Lib.hs " (sh-quote src)
                       " && printf 'module Bad where\\nx :: Int\\nx = True\\n' > "
                       (sh-quote (string-append src "/Bad.hs"))))
(define work2 (sh-quote (string-append dir "/work2")))

;; The --out of the link call, or #f.
(define (link-out)
  (let* ([args (call-args "link")]
         [tail (and args (member "--out" args))])
    (and tail (cadr tail))))

(let* ([args (string-append "-O0 src/Lib.hs -outputdir " work2 " -o lib")])
  (let-values ([(st out err) (run-hc dir '() args)])
    (check-equal! "no Main with -o: exit 1, no compile" '(1 ("helper"))
                  (list st (call-names)))
    (check! "no Main with -o: GHC's message"
            (contains? err (string-append "Output was redirected with -o, but no output"
                                          " will be generated.")))))

(let ([args (string-append "-O0 src/Lib.hs -outputdir " work2)])
  (let-values ([(st out err) (run-hc dir '() args)])
    (check-equal! "no Main, no -o: exit 0, no link" '(0 ("helper" "backend"))
                  (list st (call-names)))))

(let ([args (string-append "-O0 --make src/Hello.hs -outputdir " work2)])
  (let-values ([(st out err) (run-hc dir '() args)])
    (check-equal! "default executable: exit 0" 0 st)
    (check-equal! "default executable: the source without .hs" (string-append src "/Hello")
                  (link-out))))

;; A relative -o, and no -outputdir: V is EXE.vhc-trunk.
(system (string-append "mkdir -p " (sh-quote (string-append dir "/rel"))))
(let-values ([(st out err) (run-hc dir '() "-O0 src/Hello.hs -o rel/hello")])
  (check-equal! "relative -o: exit 0" 0 st)
  (check-equal! "relative -o: made absolute" (string-append dir "/rel/hello") (link-out))
  (check! "relative -o: V is EXE.vhc-trunk"
          (file-exists? (string-append dir "/rel/hello.vhc-trunk/.trunk-hc"))))

(let ([args (string-append "-O0 src/Bad.hs -outputdir " work2)])
  (let-values ([(st out err) (run-hc dir '() args)])
    (check-equal! "GHC error: exit 1, no compile" '(1 ("helper")) (list st (call-names)))
    (check! "GHC error: GHC's message" (contains? err "Couldn't match"))))

;;; V: only a dir with trunk-hc's marker is wiped

;; dir/name/vhc/core/keep.sls, like VHC's own vhc/core: -odir name
;; must never touch it.
(define (make-keep! name)
  (let ([core (string-append dir "/" name "/vhc/core")])
    (system (string-append "mkdir -p " (sh-quote core) " && echo keep > "
                           (sh-quote (string-append core "/keep.sls"))))))

(define (kept? name)
  (file-exists? (string-append dir "/" name "/vhc/core/keep.sls")))

(make-keep! "own1")
(let-values ([(st out err) (run-hc dir '() "-O0 src/Hello.hs -odir own1 -o own1/hello")])
  (check-equal! "-odir: exit 0" 0 st)
  (check! "-odir: vhc/core is kept" (kept? "own1"))
  (check! "-odir: V is D/vhc-trunk, with the marker"
          (file-exists? (string-append dir "/own1/vhc-trunk/.trunk-hc"))))

;; A V that has no marker: exit 2, nothing removed.
(make-keep! "own2")
(let ([mine (string-append dir "/own2/vhc-trunk/core")])
  (system (string-append "mkdir -p " (sh-quote mine) " && echo mine > "
                         (sh-quote (string-append mine "/mine.txt"))))
  (let-values ([(st out err) (run-hc dir '() "-O0 src/Hello.hs -odir own2 -o own2/hello")])
    (check-equal! "V not ours: exit 2, no call" '(2 ()) (list st (call-names)))
    (check! "V not ours: the message" (contains? err "exists and is not ours"))
    (check! "V not ours: its files are kept"
            (and (kept? "own2") (file-exists? (string-append mine "/mine.txt"))))))

;; V is a plain file, or a link to a dir with no marker: exit 2, and
;; the file and the dir's files stay.
(let ([own3 (string-append dir "/own3")]
      [own4 (string-append dir "/own4")])
  (system (string-append "mkdir -p " (sh-quote own3) " " (sh-quote (string-append own4 "/t"))
                         " && echo file > " (sh-quote (string-append own3 "/vhc-trunk"))
                         " && echo mine > " (sh-quote (string-append own4 "/t/mine.txt"))
                         " && ln -s t " (sh-quote (string-append own4 "/vhc-trunk"))))
  (let-values ([(st out err) (run-hc dir '() "-O0 src/Hello.hs -odir own3 -o own3/hello")])
    (check-equal! "V is a file: exit 2, no call" '(2 ()) (list st (call-names)))
    (check-equal! "V is a file: it stays" "file\n"
                  (slurp-or-empty (string-append own3 "/vhc-trunk"))))
  (let-values ([(st out err) (run-hc dir '() "-O0 src/Hello.hs -odir own4 -o own4/hello")])
    (check-equal! "V links to a dir not ours: exit 2, no call" '(2 ()) (list st (call-names)))
    (check! "V links to a dir not ours: its files stay"
            (file-exists? (string-append own4 "/t/mine.txt")))))

;;; Flags with a separate value

;; -ghcversion-file's value looks like a source, -optc's like
;; -fno-code and -#include's like a C file: all are skipped. So it is
;; a build with one source, and the executable and V are named after
;; it.
(let ([args (string-append "-O0 -ghcversion-file src/Lib.hs -optc -fno-code"
                           " -#include src/x.c src/Hello.hs")])
  (let-values ([(st out err) (run-hc dir '() args)])
    (check-equal! "separate values: exit 0" 0 st)
    (check-equal! "separate values: one source" (string-append src "/Hello") (link-out))
    (check! "separate values: V is S.vhc-trunk"
            (file-exists? (string-append src "/Hello.vhc-trunk/.trunk-hc")))))

;;; Modes and refused flags

(let ([cmd (string-append "env BOOT_DIR=relative " (sh-quote script) " --numeric-version")])
  (let-values ([(st out err) (run-capture cmd)])
    (check-equal! "--numeric-version: GHC's, no check" '(0 "9.14.1\n") (list st out))))

(let ([cmd (string-append "env BOOT_DIR=relative " (sh-quote script) " --print-libdir")])
  (let-values ([(st out err) (run-capture cmd)])
    (check-equal! "--print-libdir: GHC's"
                  (list 0 (string-append (ghc-line "--print-libdir") "\n"))
                  (list st out))))

;; GHC's other modes: GHC with the boot db, no VHC step, no V.
(let ([args (string-append "-fno-code src/Hello.hs -outputdir " work2 "/fno")])
  (let-values ([(st out err) (run-hc dir '() args)])
    (check-equal! "-fno-code: exit 0, no call" '(0 ()) (list st (call-names)))
    (check! "-fno-code: no V"
            (not (file-exists? (string-append dir "/work2/fno/vhc-trunk"))))))

(define (check-refused! name extra args message)
  (let-values ([(st out err) (run-hc-env dir '() extra args)])
    (check-equal! (string-append name ": exit 2, no call") '(2 ()) (list st (call-names)))
    (check! (string-append name ": the message") (contains? err message))))

(check-refused! "@file" "" "@args src/Hello.hs" "response files are not supported")
(check-refused! "-c" "" "-c src/Hello.hs" "-c is not supported")
;; GHC reads -c as its mode even there, as a mode flag is read first.
(check-refused! "-c after a flag with a value" "" "-with-rtsopts -c src/Hello.hs"
                "-c is not supported")
(check-refused! "-unit" "" "-unit a -unit b" "-unit (several home units)")
(check-refused! "-working-dir" "" "-working-dir src Hello.hs"
                "-working-dir is not supported")
(check-refused! "-l" "" "src/Hello.hs -lm" "-l is not supported")
(check-refused! "a C file" "" "src/Hello.hs src/x.c" "not supported: src/x.c")
(check-refused! "an object file" "" "src/Hello.hs x.o" "not supported: x.o")
(check-refused! "a Cmm file" "" "src/Hello.hs x.cmm" "not supported: x.cmm")
(check-refused! "no VHC dir" "" "src/Hello.hs src/Lib.hs" "give -outputdir or -o")
(check-refused! "relative BOOT_DIR" "BOOT_DIR=x" "src/Hello.hs" "BOOT_DIR must be absolute")
(check-refused! "relative TRUNK_OBJ" "TRUNK_OBJ=rel/obj" "src/Hello.hs"
                "TRUNK_OBJ must be absolute")
(check-refused! "no plugin" "VHC_PLUGIN=/nonexistent/p.so"
                (string-append "src/Hello.hs -outputdir " work2) "no plugin")
(check-refused! "GHC is trunk-hc" (string-append "GHC=" (sh-quote script))
                (string-append "src/Hello.hs -outputdir " work2) "not 9.14.1")

;; bench-suite.sh refuses a BENCH_HC whose file mentions bench-hc.sh
;; (its hc shim), so this script must not mention it.
(check-equal! "the script never names bench-hc.sh" 1
              (system (string-append "grep -qF bench-hc.sh " (sh-quote script))))

;;; The helper, for real

(define helper
  (string-append "timeout -k 10 60 " (scheme-command) " --program tools/trunk-native.ss"))

(let ([cmd (string-append helper " " (sh-quote (string-append dir "/nostore/core"))
                          " " (sh-quote obj) " " (sh-quote (string-append dir "/hw")))])
  (let-values ([(st out err) (run-capture cmd)])
    (check-equal! "helper: no db: exit 2, nothing on stdout" '(2 "") (list st out))
    (check! "helper: no db: the message" (contains? err "trunk-native: no package db"))))

(let-values ([(st out err) (run-capture (string-append helper " a b"))])
  (check-equal! "helper: usage: exit 2" 2 st)
  (check! "helper: usage: the message" (contains? err "usage: trunk-native")))

;; Three args that start with --stubs are no call of the first form.
(for-each
 (lambda (args)
   (let-values ([(st out err) (run-capture (string-append helper " --stubs " args))])
     (check-equal! (string-append "helper: --stubs " args ": exit 2") 2 st)
     (check! (string-append "helper: --stubs " args ": the usage message")
             (contains? err "usage: trunk-native --stubs"))))
 '("a b" "a b c d"))

;; No stubs in PROG-OBJ: nothing to build, nothing printed.
(system (string-append "mkdir -p " (sh-quote (string-append dir "/prog-obj/main"))))
(let ([cmd (string-append helper " --stubs " (sh-quote (string-append boot "/core"))
                          " " (sh-quote obj) " " (sh-quote (string-append dir "/hw2"))
                          " " (sh-quote (string-append dir "/prog-obj"))
                          " " (sh-quote (string-append dir "/lib/libvhc-main.so")))])
  (let-values ([(st out err) (run-capture cmd)])
    (check-equal! "helper: --stubs, no stubs: exit 0, nothing printed" '(0 "" "")
                  (list st out err))))
