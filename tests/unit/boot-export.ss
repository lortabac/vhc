;;; tools/boot-export.sh genprim and ghc-internal-configure with a fake
;;; ghc, ghc-pkg and Setup, and a fake source tree (no GHC 9.14.1 source
;;; needed, no network).
;;; genprim: runs, outputs, log, time and stamp. A second run is up to
;;; date. A missing output or a new source stamp runs it again. A wrong
;;; GHC, no boot-source stamp and an unknown step are refused. A failing
;;; step removes its stamp.
;;; ghc-internal-configure: the .cabal, copied files, db/ and Setup's
;;; args. Up to date the second time. A missing output runs it again and
;;; changes the stamp. Refused or failing: a left @Name@, a wrong .cabal
;;; version, a wrong ghc-internal id, GHC_PACKAGE_PATH set, a
;;; setup-config without our id. CFLAGS and friends don't reach Setup.
;;; The source tree is not written.
(import (chezscheme) (tests harness) (tests unit-util))

(define work "build/test-boot-export")
(define cwd (current-directory))

;; Makes a path absolute (the driver wants an absolute BOOT_DIR).
(define (abs-path p) (string-append cwd "/" p))

(define (setup! cmd)
  (check! (string-append "setup: " cmd) (= 0 (system cmd))))

;;; The fake source tree and the fake ghc

;; The tree has the genprimopcode dir and primops.txt.pp, with a LINE
;; pragma line that must be dropped.
(define tree (abs-path (string-append work "/tree")))
(setup! (string-append "rm -rf " work " && mkdir -p " work
                       "/tree/utils/genprimopcode "
                       work "/tree/compiler/GHC/Builtin " work "/boot/src"))
;; ghc-internal and utils/fs. The .cabal.in has an autoconf name, an
;; e-mail and Haddock @base@: only the first may go.
(define gi (string-append tree "/libraries/ghc-internal"))
(define cabal-in (string-append gi "/ghc-internal.cabal.in"))
(define cabal-text
  (string-append "name: ghc-internal\nversion: @ProjectVersionForLib@.0\n"
                 "maintainer: a@b.org\n-- use @base@\n"))
(setup! (string-append "mkdir -p " gi "/cbits " gi "/include " gi "/src/GHC/Internal "
                       tree "/utils/fs"))
(setup! (string-append "printf '" cabal-text "' > " cabal-in))
(setup! (string-append "echo 'main = defaultMain' > " gi "/Setup.hs"))
(setup! (string-append "echo c > " gi "/cbits/x.c"))
(setup! (string-append "echo h > " gi "/include/x.h"))
(setup! (string-append "echo m > " gi "/src/GHC/Internal/X.hs"))
(setup! (string-append "echo fs.c > " tree "/utils/fs/fs.c"))
(setup! (string-append "echo fs.h > " tree "/utils/fs/fs.h"))

;; The fake global DB, with an rts conf that uses ${pkgroot}.
(define gdb-root (abs-path (string-append work "/gdb/lib")))
(define gdb (string-append gdb-root "/package.conf.d"))
(setup! (string-append "mkdir -p " gdb))
(setup! (string-append "printf 'name: rts\\nlibrary-dirs: ${pkgroot}/../lib/rts\\n"
                       "data-dir: ${pkgroot}/../share/rts\\n' > " gdb "/rts-1.0.3.conf"))
(setup! (string-append "echo 'main = ()' > " tree
                       "/utils/genprimopcode/Main.hs"))
(setup! (string-append "printf '{-# LINE 1 \"x\" #-}\\nprimop A\\nprimop B\\n' > "
                       tree "/compiler/GHC/Builtin/primops.txt.pp"))

;; The exe that fake ghc --make makes. As "X configure ..." it is Setup:
;; it fails if CFLAGS, CXXFLAGS, CPPFLAGS, CPP or CC is set, writes its
;; cwd and args (one per line) to BUILDDIR/args and makes configure's
;; outputs. setup-config names the --ipid, or FAKE_SETUP_ID if set.
;; Else it is genprimopcode.
(define fake-exe (abs-path (string-append work "/fake-exe.sh")))
(call-with-output-file fake-exe
  (lambda (p)
    (display "#!/bin/sh
if [ \"${1:-}\" = configure ]; then
  [ \"${GHC_ENVIRONMENT:-}\" = - ] || exit 3
  for v in CFLAGS CXXFLAGS CPPFLAGS CPP CC; do
    eval \"[ -z \\\"\\${$v+x}\\\" ]\" || { echo \"fake Setup: $v is set\"; exit 4; }
  done
  bd=; id=
  for a in \"$@\"; do
    case $a in
      --builddir=*) bd=${a#--builddir=} ;;
      --ipid=*) id=${a#--ipid=} ;;
    esac
  done
  mkdir -p \"$bd/build/include\" || exit 1
  { pwd; for a in \"$@\"; do echo \"$a\"; done; } > \"$bd/args\"
  echo \"config ${FAKE_SETUP_ID:-$id}\" > \"$bd/setup-config\"
  for f in config.log ghc-internal.buildinfo \\
           include/HsBaseConfig.h include/EventConfig.h; do
    echo x > \"$bd/build/$f\"
  done
  exit 0
fi
cat > /dev/null
echo \"module fake $1\"
" p))
  'replace)

;; The fake C compiler: only -dumpfullversion.
(define fake-cc (abs-path (string-append work "/fake-cc.sh")))
(call-with-output-file fake-cc
  (lambda (p) (display "#!/bin/sh\necho 1.2.3\n" p))
  'replace)

;; The fake ghc. --make copies fake-exe to the exe and writes a file into
;; -outputdir (like .o files). With FAKE_FAIL set, --make fails. -E
;; copies the input.
(define fake-ghc (abs-path (string-append work "/fake-ghc.sh")))
(call-with-output-file fake-ghc
  (lambda (p)
    (display (string-append "#!/bin/sh
[ \"$1\" = --numeric-version ] && { echo \"${FAKE_VER:-9.14.1}\"; exit 0; }
[ \"$1\" = --print-global-package-db ] && { echo " gdb "; exit 0; }
[ \"$1\" = --info ] && { echo ' ,(\"C compiler command\",\"" fake-cc "\")'; exit 0; }
[ \"${GHC_ENVIRONMENT:-}\" = - ] || exit 3
out=; in=; od=; mk=0
while [ $# -gt 0 ]; do
  case $1 in
    -o) out=$2; shift ;;
    -outputdir) od=$2; shift ;;
    --make) mk=1 ;;
    *.pp) in=$1 ;;
  esac
  shift
done
if [ $mk = 1 ]; then
  [ -z \"${FAKE_FAIL:-}\" ] || { echo 'fake ghc: boom'; exit 1; }
  echo obj > \"$od/Main.o\"
  cp " fake-exe " \"$out\"
  chmod +x \"$out\"
else
  cp \"$in\" \"$out\"
fi
") p))
  'replace)

;; The fake ghc-pkg: the global fields, init, recache and list.
(define fake-pkg (abs-path (string-append work "/fake-ghc-pkg.sh")))
(call-with-output-file fake-pkg
  (lambda (p)
    (display "#!/bin/sh
case \"$*\" in
  '--global field ghc-internal id --simple-output')
    echo \"${FAKE_IPID:-ghc-internal-9.1401.0-20f5}\" ;;
  '--global field ghc-internal version --simple-output')
    echo \"${FAKE_VERSION:-9.1401.0}\" ;;
  '--global field Cabal id --simple-output') echo Cabal-3.16.0.0-x ;;
  'init '*) mkdir \"$2\" ;;
  --package-db=*' recache') echo cache > \"${1#--package-db=}/package.cache\" ;;
  --package-db=*' list --simple-output') echo rts-1.0.3 ;;
  *) echo \"fake ghc-pkg: $*\" >&2; exit 1 ;;
esac
" p))
  'replace)
(setup! (string-append "chmod +x " fake-ghc " " fake-exe " " fake-pkg " " fake-cc))

;;; Helpers

(define boot (abs-path (string-append work "/boot")))

;; Runs the driver on a step. ENV is a string of VAR=value assignments.
(define (run-export step env)
  (run-capture (string-append "env BOOT_DIR=" boot " GHC=" fake-ghc
                              " GHC_PKG=" fake-pkg " " env
                              " sh tools/boot-export.sh " step)))

;; Writes the boot-source stamp.
(define (stamp! text)
  (call-with-output-file (string-append boot "/src/.done")
    (lambda (p) (display text p) (newline p))
    'replace))

;; A file in BOOT_DIR/gen.
(define (gen f) (string-append boot "/gen/" f))

;; The sorted file list of the tree, to see that nothing is written.
(define (tree-files)
  (run-capture (string-append "find " tree " -type f | sort")))

;;; No stamp, unknown step

(let-values ([(status out err) (run-export "genprim" "")])
  (check-equal! "no stamp: status 1" 1 status)
  (check! "no stamp: message" (contains? err "boot-source")))

;; The step name is checked first: exit 2 and nothing created.
(let-values ([(status out err) (run-export "nope" "")])
  (check-equal! "unknown step: status 2" 2 status)
  (check! "unknown step: nothing created"
          (not (file-exists? (string-append boot "/logs")))))

;;; A good run

(stamp! (string-append "tree " tree))
(define before (let-values ([(s o e) (tree-files)]) o))

(let-values ([(status out err) (run-export "genprim" "")])
  (check-equal! "run: status 0" 0 status)
  (check! "run: says running" (contains? out "genprim: running")))
(check! "run: primops.txt has no LINE"
        (and (contains? (slurp (gen "primops.txt")) "primop B")
             (not (contains? (slurp (gen "primops.txt")) "{-# LINE"))))
(check! "run: wrappers"
        (contains? (slurp (gen "PrimopWrappers.hs")) "--make-haskell-wrappers"))
(check! "run: prim" (contains? (slurp (gen "Prim.hs")) "--make-haskell-source"))
(check! "run: object in outputdir" (file-exists? (gen "genprimopcode/obj/Main.o")))
(check! "run: log" (file-exists? (string-append boot "/logs/genprim.log")))
(check! "run: time has wall"
        (contains? (slurp (string-append boot "/logs/genprim.time")) "wall"))
(check! "run: stamp" (file-exists? (string-append boot "/stamps/genprim")))
(check-equal! "run: tree untouched" before
              (let-values ([(s o e) (tree-files)]) o))

(let-values ([(status out err) (run-export "genprim" "")])
  (check-equal! "again: status 0" 0 status)
  (check! "again: up to date" (contains? out "genprim: up to date")))

;;; Running again

;; An output is gone.
(setup! (string-append "rm " (gen "Prim.hs")))
(let-values ([(status out err) (run-export "genprim" "")])
  (check! "output gone: runs" (contains? out "genprim: running"))
  (check! "output gone: back" (file-exists? (gen "Prim.hs"))))

;; A source dir that does not exist is refused.
(stamp! "tree /elsewhere")
(let-values ([(status out err) (run-export "genprim" "")])
  (check! "bad source dir: refused" (not (= 0 status))))

;; A new source stamp (same tree, other text): runs again.
(stamp! (string-append "tree " tree "/"))
(let-values ([(status out err) (run-export "genprim" "")])
  (check! "new stamp: runs" (contains? out "genprim: running")))

;;; Refusals and failures

(let-values ([(status out err) (run-export "genprim" "FAKE_VER=9.12.2")])
  (check-equal! "wrong ghc: status 1" 1 status)
  (check! "wrong ghc: message" (contains? err "9.14.1")))

;; The ghc passes the version check and fails --make. The stamp and the
;; time file from the good run must be gone, and the log says why.
(check! "failing step: stamp there before"
        (file-exists? (string-append boot "/stamps/genprim")))
(setup! (string-append "rm " (gen "Prim.hs")))
(let-values ([(status out err) (run-export "genprim" "FAKE_FAIL=1")])
  (check-equal! "failing step: status 1" 1 status)
  (check! "failing step: says failed" (contains? err "genprim: FAILED")))
(check! "failing step: stamp removed"
        (not (file-exists? (string-append boot "/stamps/genprim"))))
(check! "failing step: time removed"
        (not (file-exists? (string-append boot "/logs/genprim.time"))))
(check! "failing step: log has the reason"
        (contains? (slurp (string-append boot "/logs/genprim.log")) "boom"))

;;; ghc-internal-configure

;; A file in BOOT_DIR.
(define (in-boot f) (string-append boot "/" f))
(define pkg (in-boot "pkg/ghc-internal"))
(define cabal-out (string-append pkg "/ghc-internal.cabal"))
(define stamp (in-boot "stamps/ghc-internal-configure"))

;; genprim failed last, so it runs again first.
(let-values ([(status out err) (run-export "ghc-internal-configure" "")])
  (check-equal! "configure: status 0" 0 status)
  (check! "configure: genprim first" (contains? out "genprim: running"))
  (check! "configure: says running" (contains? out "ghc-internal-configure: running")))
(check! "configure: version set" (contains? (slurp cabal-out) "version: 9.1401.0\n"))
(check! "configure: no @Name@" (not (contains? (slurp cabal-out) "@Project")))
(check! "configure: Haddock and e-mail kept"
        (and (contains? (slurp cabal-out) "@base@")
             (contains? (slurp cabal-out) "a@b.org")))
(check! "configure: fs.c" (contains? (slurp (string-append pkg "/cbits/fs.c")) "fs.c"))
(check! "configure: fs.h" (contains? (slurp (string-append pkg "/include/fs.h")) "fs.h"))
(check! "configure: Prim.hs"
        (contains? (slurp (string-append pkg "/src/GHC/Internal/Prim.hs"))
                   "--make-haskell-source"))
(check! "configure: PrimopWrappers.hs"
        (contains? (slurp (string-append pkg "/src/GHC/Internal/PrimopWrappers.hs"))
                   "--make-haskell-wrappers"))
(check! "configure: rts conf, pkgroot made absolute"
        (let ([c (slurp (in-boot "db/rts-1.0.3.conf"))])
          (and (not (contains? c "pkgroot"))
               (contains? c (string-append "library-dirs: " gdb-root "/../lib/rts")))))
(check! "configure: package.cache" (file-exists? (in-boot "db/package.cache")))
(let ([args (slurp (in-boot "dist/ghc-internal/args"))])
  (check! "configure: cwd is the package" (starts-with? args (string-append pkg "\n")))
  (for-each
   (lambda (a)
     (check! (string-append "configure: arg " a)
             (contains? args (string-append "\n" a "\n"))))
   (list "configure"
         "--ipid=ghc-internal-9.1401.0-20f5"
         "--package-db=clear"
         (string-append "--package-db=" boot "/db")
         "bignum-native"
         (string-append "--builddir=" boot "/dist/ghc-internal")
         (string-append "--with-compiler=" fake-ghc)
         (string-append "--with-hc-pkg=" fake-pkg)
         (string-append "--configure-option=CPPFLAGS=-I" pkg))))
(check! "configure: stamp" (file-exists? stamp))
(check! "configure: time"
        (contains? (slurp (in-boot "logs/ghc-internal-configure.time")) "wall"))
(check-equal! "configure: tree untouched" before
              (let-values ([(s o e) (tree-files)]) o))

(let-values ([(status out err) (run-export "ghc-internal-configure" "")])
  (check-equal! "configure again: status 0" 0 status)
  (check! "configure again: genprim up to date" (contains? out "genprim: up to date"))
  (check! "configure again: up to date"
          (contains? out "ghc-internal-configure: up to date")))

;; A missing output runs the step again (genprim stays), and the stamp
;; changes, so later steps keyed on it run too.
(define old-stamp (slurp stamp))
(setup! (string-append "rm " (in-boot "dist/ghc-internal/setup-config")))
(let-values ([(status out err) (run-export "ghc-internal-configure" "")])
  (check-equal! "configure output gone: status 0" 0 status)
  (check! "configure output gone: genprim up to date"
          (contains? out "genprim: up to date"))
  (check! "configure output gone: runs"
          (contains? out "ghc-internal-configure: running"))
  (check! "configure output gone: back"
          (file-exists? (in-boot "dist/ghc-internal/setup-config"))))
(check! "configure output gone: stamp changed" (not (string=? old-stamp (slurp stamp))))

;; CFLAGS and friends are unset for Setup (the fake fails if not). A
;; tree's stamp is its path, so remove the stamp to run again.
(setup! (string-append "rm " stamp))
(let-values ([(status out err)
              (run-export "ghc-internal-configure"
                          "CFLAGS=x CXXFLAGS=x CPPFLAGS=x CPP=x CC=x")])
  (check-equal! "CFLAGS set: status 0" 0 status)
  (check! "CFLAGS set: runs" (contains? out "ghc-internal-configure: running")))

;; setup-config without our id: fails.
(setup! (string-append "rm " stamp))
(let-values ([(status out err) (run-export "ghc-internal-configure"
                                           "FAKE_SETUP_ID=ghc-internal")])
  (check-equal! "setup-config id: status 1" 1 status)
  (check! "setup-config id: log says so"
          (contains? (slurp (in-boot "logs/ghc-internal-configure.log"))
                     "does not name ghc-internal-9.1401.0-20f5"))
  (check! "setup-config id: no stamp" (not (file-exists? stamp))))

;; The .cabal's version is not the installed one: fails.
(let-values ([(status out err) (run-export "ghc-internal-configure"
                                           "FAKE_VERSION=9.1401.1")])
  (check-equal! "version: status 1" 1 status)
  (check! "version: log says so"
          (contains? (slurp (in-boot "logs/ghc-internal-configure.log"))
                     "version 9.1401.0, installed 9.1401.1"))
  (check! "version: no stamp" (not (file-exists? stamp))))

;; A left @Name@: fails, the log names it, no stamp.
(setup! (string-append "echo 'x: @Foo@' >> " cabal-in))
(let-values ([(status out err) (run-export "ghc-internal-configure" "")])
  (check-equal! "left @Name@: status 1" 1 status)
  (check! "left @Name@: log names it"
          (contains? (slurp (in-boot "logs/ghc-internal-configure.log")) "@Foo@"))
  (check! "left @Name@: no stamp" (not (file-exists? stamp))))
(setup! (string-append "printf '" cabal-text "' > " cabal-in))

;; Good again, for the refusals below.
(let-values ([(status out err) (run-export "ghc-internal-configure" "")])
  (check-equal! "good again: status 0" 0 status))
(define good-stamp (slurp stamp))
(define genprim-stamp (slurp (in-boot "stamps/genprim")))

;; Another ghc-internal id is refused before anything runs.
(let-values ([(status out err) (run-export "ghc-internal-configure"
                                           "FAKE_IPID=ghc-internal-1.0-x")])
  (check-equal! "wrong id: status 1" 1 status)
  (check! "wrong id: message" (contains? err "ghc-internal-1.0-x"))
  (check! "wrong id: nothing ran" (not (contains? out "running")))
  (check-equal! "wrong id: stamps kept" (list good-stamp genprim-stamp)
                (list (slurp stamp) (slurp (in-boot "stamps/genprim")))))

;; GHC_PACKAGE_PATH set: refused before anything runs.
(let-values ([(status out err) (run-export "ghc-internal-configure"
                                           "GHC_PACKAGE_PATH=/x")])
  (check-equal! "GHC_PACKAGE_PATH: status 1" 1 status)
  (check! "GHC_PACKAGE_PATH: message" (contains? err "GHC_PACKAGE_PATH"))
  (check! "GHC_PACKAGE_PATH: nothing ran" (not (contains? out "running"))))
