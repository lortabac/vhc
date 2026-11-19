;;; tools/boot-export.sh genprim, ghc-internal-configure and
;;; ghc-internal with a fake ghc, ghc-pkg and Setup, and a fake source
;;; tree (no GHC 9.14.1 source needed, no network).
;;; genprim: runs, outputs, log, time and stamp. A second run is up to
;;; date. A missing output or a new source stamp runs it again. A wrong
;;; GHC, no boot-source stamp and an unknown step are refused. A failing
;;; step removes its stamp.
;;; ghc-internal-configure: the .cabal, copied files, db/ and Setup's
;;; args. Up to date the second time. A missing output runs it again and
;;; changes the stamp. Refused or failing: a left @Name@, a wrong .cabal
;;; version, a wrong ghc-internal id, GHC_PACKAGE_PATH set, a
;;; setup-config without our id. CFLAGS and friends (LDFLAGS, GHCRTS)
;;; don't reach Setup.
;;; ghc-internal (fake plugin .so): Setup build's args, register in db/,
;;; the counts. A stale store file goes. Up to date again, also with
;;; another BOOT_JOBS. A new plugin or a missing .vcore runs it again
;;; (not configure). A .error is fine. Fails: a module with no file, a
;;; Prim.vcore, Prim not registered, a .vcore and a .error for one
;;; module, an unregistered module's file, another registered id, an old
;;; Base.o, a failing build (no stamp, no .time, not registered),
;;; ghc-pkg check. The db/ reset removes other entries. No configure
;;; stamp: both run. Refused: no plugin, a bad plugin path, a bad BOOT_JOBS, a
;;; BOOT_DIR with a backslash. CFLAGS, LDFLAGS, GHCRTS don't reach Setup.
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
;; As "X build ..." it checks the environment too (LDFLAGS and GHCRTS
;; as well), writes cwd and args to BUILDDIR/build-args, Base.o and the
;; .a, and a .vcore per module (GHC.Internal.Types, GHC.Internal.X) in
;; OUT/ghc-internal, OUT from the -fplugin-library arg. FAKE_ERRORS
;; modules get a .error, FAKE_SKIP ones nothing; FAKE_PRIM=1 writes
;; GHC.Internal.Prim.vcore; FAKE_BUILD_FAIL fails. As "X register ..."
;; it wants --inplace and --gen-pkg-config=F and writes the conf to F
;; (exposed: FAKE_MODULES or GHC.Internal.Prim GHC.Internal.Types;
;; hidden: GHC.Internal.X).
;; Else it is genprimopcode.
(define fake-exe (abs-path (string-append work "/fake-exe.sh")))
(call-with-output-file fake-exe
  (lambda (p)
    (display "#!/bin/sh
# build and register: the same environment checks, and the id from
# setup-config.
if [ \"${1:-}\" = build ] || [ \"${1:-}\" = register ]; then
  [ \"${GHC_ENVIRONMENT:-}\" = - ] || exit 3
  for v in CFLAGS CXXFLAGS CPPFLAGS CPP CC LDFLAGS GHCRTS; do
    eval \"[ -z \\\"\\${$v+x}\\\" ]\" || { echo \"fake Setup: $v is set\"; exit 4; }
  done
  bd=; po=; f=; inp=0
  for a in \"$@\"; do
    case $a in
      --builddir=*) bd=${a#--builddir=} ;;
      --ghc-option=-fplugin-library=*) po=$a ;;
      --gen-pkg-config=*) f=${a#--gen-pkg-config=} ;;
      --inplace) inp=1 ;;
    esac
  done
  id=$(sed 's/^config //' \"$bd/setup-config\") || exit 1
fi
if [ \"${1:-}\" = build ]; then
  { pwd; for a in \"$@\"; do echo \"$a\"; done; } > \"$bd/build-args\"
  [ -z \"${FAKE_BUILD_FAIL:-}\" ] || { echo 'fake build: boom'; exit 1; }
  out=$(printf '%s\\n' \"$po\" | sed -n 's/.*;\\[\"\\([^\"]*\\)\".*/\\1/p')
  [ -n \"$out\" ] || { echo 'fake build: no OUT'; exit 5; }
  mkdir -p \"$bd/build/GHC/Internal\" \"$out/ghc-internal\" || exit 1
  # FAKE_NO_OBJ: Base.o and the .a are not written again.
  if [ -z \"${FAKE_NO_OBJ:-}\" ]; then
    echo o > \"$bd/build/GHC/Internal/Base.o\"
    echo a > \"$bd/build/libHS$id.a\"
  fi
  for m in GHC.Internal.Types GHC.Internal.X; do
    case \" ${FAKE_SKIP:-} \" in *\" $m \"*) continue ;; esac
    case \" ${FAKE_ERRORS:-} \" in
      *\" $m \"*) echo \"vhc-export: $m: fake error\" > \"$out/ghc-internal/$m.error\" ;;
      *) printf '(header \"ghc-internal\" \"%s\")\\n(spec x)\\n' \"$m\" > \"$out/ghc-internal/$m.vcore\" ;;
    esac
  done
  [ -z \"${FAKE_PRIM:-}\" ] || echo x > \"$out/ghc-internal/GHC.Internal.Prim.vcore\"
  # FAKE_BOTH: a .error next to Types.vcore. FAKE_EXTRA: an unregistered
  # module's .vcore.
  [ -z \"${FAKE_BOTH:-}\" ] || echo e > \"$out/ghc-internal/GHC.Internal.Types.error\"
  [ -z \"${FAKE_EXTRA:-}\" ] || echo v > \"$out/ghc-internal/GHC.Internal.Extra.vcore\"
  exit 0
fi
if [ \"${1:-}\" = register ]; then
  [ $inp = 1 ] && [ -n \"$f\" ] || { echo 'fake register: want --inplace --gen-pkg-config=F'; exit 6; }
  set -- ${FAKE_MODULES:-GHC.Internal.Prim GHC.Internal.Types}
  { echo \"id: ${FAKE_REG_ID:-$id}\"; echo \"exposed-modules: $1\"; shift
    for m in \"$@\"; do echo \"    $m\"; done
    echo \"hidden-modules: GHC.Internal.X\"; } > \"$f\"
  exit 0
fi
if [ \"${1:-}\" = configure ]; then
  [ \"${GHC_ENVIRONMENT:-}\" = - ] || exit 3
  for v in CFLAGS CXXFLAGS CPPFLAGS CPP CC LDFLAGS GHCRTS; do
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

;; The fake ghc-pkg: the global fields, init, recache and list. With
;; --global-package-db=DB --no-user-package-db (DB alone): register F
;; (fails if DB has the id already, as the real one), check (exits
;; FAKE_CHECK) and field ghc-internal id, exposed-modules or
;; hidden-modules (a value may go on over indented lines).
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
  --global-package-db=*' --no-user-package-db '*)
    db=${1#--global-package-db=}
    shift 2
    case \"$*\" in
      'register '*)
        id=$(sed -n 's/^id: //p' \"$2\")
        [ ! -e \"$db/$id.conf\" ] || { echo \"fake ghc-pkg: $id already exists\" >&2; exit 1; }
        cp \"$2\" \"$db/$id.conf\" ;;
      check) exit \"${FAKE_CHECK:-0}\" ;;
      'list --simple-output')
        for c in \"$db\"/*.conf; do b=${c##*/}; echo \"${b%.conf}\"; done ;;
      'field ghc-internal '*' --simple-output')
        awk -v f=\"$3\" '/^[a-z-]+:/ { on = (index($0, f \":\") == 1)
                                     if (on) { sub(/^[^:]*:[ ]*/, \"\"); print }
                                     next }
                       on { sub(/^[ ]*/, \"\"); print }' \"$db\"/ghc-internal-*.conf ;;
      *) echo \"fake ghc-pkg: $*\" >&2; exit 1 ;;
    esac ;;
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
                          (string-append "CFLAGS=x CXXFLAGS=x CPPFLAGS=x CPP=x CC=x"
                                         " LDFLAGS=x GHCRTS=x"))])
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

;;; ghc-internal

(define gi-stamp (in-boot "stamps/ghc-internal"))
(define gi-log (in-boot "logs/ghc-internal.log"))
(define store (in-boot "core/ghc-internal"))
(define (in-store m) (string-append store "/" m))
(define gi-conf (in-boot "db/ghc-internal-9.1401.0-20f5.conf"))
(define plugin (abs-path (string-append work "/fake-plugin.so")))
(define (plugin! text)
  (call-with-output-file plugin (lambda (p) (display text p) (newline p)) 'replace))
(plugin! "v1")

;; Runs the ghc-internal step with the fake plugin. ENV comes after, so
;; it can set VHC_PLUGIN again.
(define (run-gi env)
  (run-export "ghc-internal" (string-append "VHC_PLUGIN=" plugin " " env)))

;; Removes the step's stamp, so the next run runs it.
(define (rm-gi-stamp!) (setup! (string-append "rm -f " gi-stamp)))

(let-values ([(status out err) (run-gi "BOOT_JOBS=3")])
  (check-equal! "gi: status 0" 0 status)
  (check! "gi: configure first" (contains? out "ghc-internal-configure: "))
  (check! "gi: says running" (contains? out "ghc-internal: running")))
(let ([args (slurp (in-boot "dist/ghc-internal/build-args"))])
  (check! "gi: cwd is the package" (starts-with? args (string-append pkg "\n")))
  (for-each
   (lambda (a)
     (check! (string-append "gi: arg " a) (contains? args (string-append "\n" a "\n"))))
   (list "build"
         (string-append "--builddir=" boot "/dist/ghc-internal")
         "-j3"
         (string-append "--ghc-option=-fplugin-library=" plugin
                        ";vhc-export;VHC.Export.Plugin;[\"" boot
                        "/core\",\"externals\",\"keep-going\"]")
         "--ghc-option=-fplugin-trustworthy")))
(check! "gi: registered" (contains? (slurp gi-conf) "id: ghc-internal-9.1401.0-20f5"))
(check! "gi: Types.vcore" (file-exists? (in-store "GHC.Internal.Types.vcore")))
(check! "gi: log has the counts"
        (contains? (slurp gi-log) "modules: 2 (vcore 2, error 0)"))
(check! "gi: log has the spec count" (contains? (slurp gi-log) "spec: 2"))
(check! "gi: stamp" (file-exists? gi-stamp))
(check! "gi: time" (contains? (slurp (in-boot "logs/ghc-internal.time")) "wall"))
(check-equal! "gi: tree untouched" before (let-values ([(s o e) (tree-files)]) o))

;; A stale file in the store goes.
(setup! (string-append "echo old > " (in-store "Old.vcore")))
(rm-gi-stamp!)
(let-values ([(status out err) (run-gi "")])
  (check-equal! "gi stale: status 0" 0 status))
(check! "gi stale: gone" (not (file-exists? (in-store "Old.vcore"))))

;; Up to date, also with another BOOT_JOBS (not in the key).
(let-values ([(status out err) (run-gi "")])
  (check! "gi again: up to date" (contains? out "ghc-internal: up to date")))
(let-values ([(status out err) (run-gi "BOOT_JOBS=5")])
  (check! "gi BOOT_JOBS: up to date" (contains? out "ghc-internal: up to date")))

;; A new plugin runs the step, not configure. The register in db/ must
;; not find the old entry.
(plugin! "v2")
(let-values ([(status out err) (run-gi "")])
  (check-equal! "gi new plugin: status 0" 0 status)
  (check! "gi new plugin: configure up to date"
          (contains? out "ghc-internal-configure: up to date"))
  (check! "gi new plugin: runs" (contains? out "ghc-internal: running")))

;; A missing .vcore runs it again.
(setup! (string-append "rm " (in-store "GHC.Internal.X.vcore")))
(let-values ([(status out err) (run-gi "")])
  (check! "gi output gone: runs" (contains? out "ghc-internal: running"))
  (check! "gi output gone: back" (file-exists? (in-store "GHC.Internal.X.vcore"))))

;; A plugin error (keep-going) is fine: .error instead of .vcore.
(rm-gi-stamp!)
(let-values ([(status out err) (run-gi "FAKE_ERRORS=GHC.Internal.X")])
  (check-equal! "gi .error: status 0" 0 status))
(check! "gi .error: there" (file-exists? (in-store "GHC.Internal.X.error")))
(check! "gi .error: no .vcore" (not (file-exists? (in-store "GHC.Internal.X.vcore"))))
(check! "gi .error: counted" (contains? (slurp gi-log) "(vcore 1, error 1)"))
(let-values ([(status out err) (run-gi "")])
  (check! "gi .error: up to date" (contains? out "ghc-internal: up to date")))
(rm-gi-stamp!)
(let-values ([(status out err) (run-gi "")])
  (check-equal! "gi after .error: status 0" 0 status))
(check! "gi after .error: .error gone"
        (not (file-exists? (in-store "GHC.Internal.X.error"))))

;; A registered module with no file: fails, the log names it.
(rm-gi-stamp!)
(let-values ([(status out err) (run-gi "FAKE_SKIP=GHC.Internal.X")])
  (check-equal! "gi skip: status 1" 1 status)
  (check! "gi skip: log names it" (contains? (slurp gi-log) "GHC.Internal.X"))
  (check! "gi skip: no stamp" (not (file-exists? gi-stamp))))

;; A GHC.Internal.Prim.vcore: fails.
(let-values ([(status out err) (run-gi "FAKE_PRIM=1")])
  (check-equal! "gi Prim: status 1" 1 status)
  (check! "gi Prim: log names it" (contains? (slurp gi-log) "GHC.Internal.Prim.vcore")))

;; GHC.Internal.Prim not registered: fails.
(let-values ([(status out err) (run-gi "FAKE_MODULES=GHC.Internal.Types")])
  (check-equal! "gi no Prim: status 1" 1 status)
  (check! "gi no Prim: log says so"
          (contains? (slurp gi-log) "GHC.Internal.Prim is registered 0 times")))

;; Both a .vcore and a .error for one module: fails.
(let-values ([(status out err) (run-gi "FAKE_BOTH=1")])
  (check-equal! "gi both: status 1" 1 status)
  (check! "gi both: log says so" (contains? (slurp gi-log) "both .vcore and .error")))

;; A file for a module that is not registered: fails.
(let-values ([(status out err) (run-gi "FAKE_EXTRA=1")])
  (check-equal! "gi extra: status 1" 1 status)
  (check! "gi extra: log names it"
          (contains? (slurp gi-log) "not a registered module:\nGHC.Internal.Extra")))

;; The registered id is not ours: fails.
(let-values ([(status out err) (run-gi "FAKE_REG_ID=ghc-internal-9.1401.0-zzzz")])
  (check-equal! "gi id: status 1" 1 status)
  (check! "gi id: log says so"
          (contains? (slurp gi-log) "registered id is ghc-internal-9.1401.0-zzzz")))

;; Base.o left from an earlier build, not written again: fails. Made
;; old first: the marker has a 1 s grain.
(setup! (string-append "touch -t 200001010000 "
                       (in-boot "dist/ghc-internal/build/GHC/Internal/Base.o")))
(let-values ([(status out err) (run-gi "FAKE_NO_OBJ=1")])
  (check-equal! "gi old Base.o: status 1" 1 status)
  (check! "gi old Base.o: log says so"
          (contains? (slurp gi-log) "Base.o is not newer than this build's start")))

;; Another package's entry in db/ goes (later steps key on this stamp).
(setup! (string-append "echo 'id: base-x' > " (in-boot "db/base-x.conf")))
(let-values ([(status out err) (run-gi "")])
  (check-equal! "gi db reset: status 0" 0 status))
(check! "gi db reset: other entry gone"
        (not (file-exists? (in-boot "db/base-x.conf"))))
(check! "gi db reset: rts kept" (file-exists? (in-boot "db/rts-1.0.3.conf")))

;; A failing build: no stamp, no .time, nothing registered.
(let-values ([(status out err) (run-gi "")])
  (check-equal! "gi good: status 0" 0 status))
;; Up to date: build is not called, so FAKE_BUILD_FAIL does nothing.
(let-values ([(status out err) (run-gi "FAKE_BUILD_FAIL=1")])
  (check-equal! "gi up to date: build not called" 0 status))
(check! "gi build fails: time there before"
        (file-exists? (in-boot "logs/ghc-internal.time")))
(rm-gi-stamp!)
(let-values ([(status out err) (run-gi "FAKE_BUILD_FAIL=1")])
  (check-equal! "gi build fails: status 1" 1 status)
  (check! "gi build fails: says failed" (contains? err "ghc-internal: FAILED"))
  (check! "gi build fails: log has the reason" (contains? (slurp gi-log) "boom")))
(check! "gi build fails: no stamp" (not (file-exists? gi-stamp)))
(check! "gi build fails: no time" (not (file-exists? (in-boot "logs/ghc-internal.time"))))
(check! "gi build fails: not registered" (not (file-exists? gi-conf)))

;; No configure stamp: both run.
(setup! (string-append "rm " stamp))
(let-values ([(status out err) (run-gi "")])
  (check-equal! "gi configure gone: status 0" 0 status)
  (check! "gi configure gone: configure runs"
          (contains? out "ghc-internal-configure: running"))
  (check! "gi configure gone: runs" (contains? out "ghc-internal: running")))

;; Refused before anything runs: no plugin, a bad plugin path, a bad
;; BOOT_JOBS, a BOOT_DIR with a backslash.
(define (gi-refused! name env msg)
  (let-values ([(status out err) (run-gi env)])
    (check-equal! (string-append name ": status 1") 1 status)
    (check! (string-append name ": message") (contains? err msg))
    (check! (string-append name ": nothing ran") (not (contains? out "running")))))
(gi-refused! "gi no plugin" (string-append "VHC_PLUGIN=" boot "/nope.so") "make plugin")
(gi-refused! "gi plugin ;" "'VHC_PLUGIN=/x/a;b.so'" "semicolon")
(gi-refused! "gi plugin relative" "VHC_PLUGIN=a.so" "absolute")
(gi-refused! "gi BOOT_JOBS=x" "BOOT_JOBS=x" "BOOT_JOBS")
(gi-refused! "gi BOOT_JOBS=0" "BOOT_JOBS=0" "BOOT_JOBS")
(gi-refused! "gi BOOT_DIR backslash" "'BOOT_DIR=/a\\b'" "backslash")

;; ghc-pkg check fails: the step fails.
(rm-gi-stamp!)
(let-values ([(status out err) (run-gi "FAKE_CHECK=1")])
  (check-equal! "gi check fails: status 1" 1 status)
  (check! "gi check fails: no stamp" (not (file-exists? gi-stamp))))

;; CFLAGS and friends, LDFLAGS and GHCRTS don't reach build and
;; register (the fake fails if they do).
(let-values ([(status out err)
              (run-gi "CFLAGS=x CXXFLAGS=x CPPFLAGS=x CPP=x CC=x LDFLAGS=x GHCRTS=x")])
  (check-equal! "gi CFLAGS set: status 0" 0 status)
  (check! "gi CFLAGS set: runs" (contains? out "ghc-internal: running")))
(check-equal! "gi: tree still untouched" before (let-values ([(s o e) (tree-files)]) o))
