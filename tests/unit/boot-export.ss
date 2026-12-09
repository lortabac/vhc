;;; tools/boot-export.sh genprim, ghc-internal-configure, ghc-internal,
;;; ghc-prim, base and all with a fake ghc, ghc-pkg and Setup, and a
;;; fake source tree (no GHC 9.14.1 source needed, no network).
;;; genprim: runs, outputs, log, time and stamp. A second run is up to
;;; date. A missing output or a new source stamp runs it again. A wrong
;;; GHC, no boot-source stamp and an unknown step are refused. A failing
;;; step removes its stamp.
;;; The source stamp comes from boot-source.sh in tree mode (the
;;; hand-off). A ghc-pkg of another version is refused. GHC_PKG's
;;; default is the ghc-pkg next to GHC (tools/boot-lib.sh, the Makefile).
;;; CFLAGS and friends don't reach genprim's ghc.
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
;;; ghc-prim and base (all): a Simple Setup, configure and build args,
;;; the .cabal (base's from .cabal.in), the store dirs by full id, the
;;; module sets by names (ghc-prim's re-exports don't count), base's
;;; depends on both in db/. Up to date for all. A new plugin runs only
;;; the three package steps. A rerun of ghc-internal or ghc-prim runs
;;; the later ones. Fails: a missing or extra module file, a wrong
;;; version, a left @Name@. A failed ghc-prim leaves no base in db/.
;;; Refused: a bad ghc-prim or base id, --run all.
;;; verify: ok on a good export (and nothing run). Fails on a stale stamp,
;;; a missing unit dir, an extra dir in core/, an extra module file.
;;; The source tree is not written.
;;; boot-prune: usage errors exit 2. A failed verify refuses and
;;; removes nothing.
;;; boot-prune with a tree stamp: the src dir stays.
;;; boot-prune with a sha stamp (boot-source on a fake tarball):
;;; -n removes nothing. A prune removes exactly the src tree's contents
;;; and the objects verify doesn't check. Verify is ok after. The
;;; trunk-build and C library keys don't change. A second prune does
;;; nothing. boot-source extracts the tree again.
;;; boot-prune keeps the tree when the tarball is gone or has another
;;; sha. It leaves symlinks and their targets alone (the tree, src,
;;; dist, dist/base, dist/base/build). An object with a space goes. A failing rm leaves
;;; the whole tree in src/.prune-old, and the next prune removes it. A
;;; verify that fails after the prune gives exit 1.
;;; The scripts run without the user's GHC_PACKAGE_PATH, BOOT_JOBS,
;;; VHC_PLUGIN and VHC_GHC_SRC.
(import (chezscheme) (tests harness) (tests unit-util) (tests trunk))

(define work "build/test-boot-export")
(define cwd (current-directory))

;; Makes a path absolute (the driver wants an absolute BOOT_DIR).
(define (abs-path p) (string-append cwd "/" p))

;; The user's settings must not reach the scripts.
(define clean-env "env -u GHC_PACKAGE_PATH -u BOOT_JOBS -u VHC_PLUGIN -u VHC_GHC_SRC")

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
;; What boot-source.sh wants in a tree.
(setup! (string-append "echo x > " gi "/configure && echo x > " gi
                       "/include/HsBaseConfig.h.in && echo x > " tree
                       "/utils/genprimopcode/Lexer.hs"))
;; ghc-prim (a .cabal as it is) and base (a .cabal.in), build-type
;; Simple: no Setup.hs. base's .cabal.in has an e-mail too.
(define prim-dir (string-append tree "/libraries/ghc-prim"))
(define base-dir (string-append tree "/libraries/base"))
(define base-in (string-append base-dir "/base.cabal.in"))
(define base-text
  (string-append "name: base\nversion: 4.22.0.0\n"
                 "maintainer: x <c@haskell.org>\n"
                 "build-depends: ghc-internal == @ProjectVersionForLib@.*, ghc-prim\n"))
(setup! (string-append "mkdir -p " prim-dir " " base-dir "/src"))
(setup! (string-append "printf 'name: ghc-prim\\nversion: 0.13.1\\n' > "
                       prim-dir "/ghc-prim.cabal"))
(setup! (string-append "echo 'module Dummy where' > " prim-dir "/Dummy.hs"))
(setup! (string-append "printf '" base-text "' > " base-in))
(setup! (string-append "echo 'module Prelude where' > " base-dir "/src/Prelude.hs"))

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
;; outputs. The package is the cwd's name. ghc-prim needs ghc-internal
;; in the --package-db, base both (as Cabal), else it fails.
;; setup-config names the --ipid, or FAKE_SETUP_ID if set, and those
;; deps' ids. As "X build ..." it checks the environment too (LDFLAGS
;; and GHCRTS as well), writes cwd and args to BUILDDIR/build-args, the
;; object and the .a, and a .vcore per module in OUT/UNIT, OUT from the
;; -fplugin-library arg, UNIT ghc-internal or the id. Modules:
;; ghc-internal GHC.Internal.Types and X, ghc-prim Dummy, base Prelude,
;; Data.Y and Base.H. FAKE_ERRORS modules get a .error, FAKE_SKIP ones
;; nothing; FAKE_PRIM=1 writes GHC.Internal.Prim.vcore; FAKE_BUILD_FAIL
;; fails. As "X register ..." it wants --inplace and --gen-pkg-config=F
;; and writes the conf to F, with the deps as depends (ghc-internal
;; exposes FAKE_MODULES or GHC.Internal.Prim GHC.Internal.Types and hides
;; GHC.Internal.X; ghc-prim only re-exports).
;; Else it is genprimopcode.
(define fake-exe (abs-path (string-append work "/fake-exe.sh")))
(call-with-output-file fake-exe
  (lambda (p)
    (display "#!/bin/sh
# The package is the cwd's name (pkg/NAME). Its modules, the object
# build checks, and the packages it needs in db/.
pk=$(basename \"$PWD\")
case $pk in
  ghc-internal) mods='GHC.Internal.Types GHC.Internal.X'; obj=GHC/Internal/Base.o; need= ;;
  ghc-prim) mods=Dummy; obj=Dummy.o; need=ghc-internal ;;
  base) mods='Prelude Data.Y Base.H'; obj=Prelude.o; need='ghc-internal ghc-prim' ;;
  *) mods=; obj=; need= ;;
esac
# build and register: the same environment checks, and the id and deps
# from setup-config.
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
  id=$(sed -n 's/^config //p' \"$bd/setup-config\") || exit 1
  deps=$(sed -n 's/^deps //p' \"$bd/setup-config\")
fi
if [ \"${1:-}\" = build ]; then
  { pwd; for a in \"$@\"; do echo \"$a\"; done; } > \"$bd/build-args\"
  [ -z \"${FAKE_BUILD_FAIL:-}\" ] || { echo 'fake build: boom'; exit 1; }
  out=$(printf '%s\\n' \"$po\" | sed -n 's/.*;\\[\"\\([^\"]*\\)\".*/\\1/p')
  [ -n \"$out\" ] || { echo 'fake build: no OUT'; exit 5; }
  # The store dir is the unit string: ghc-internal is wired.
  if [ \"$pk\" = ghc-internal ]; then u=ghc-internal; else u=$id; fi
  mkdir -p \"$(dirname \"$bd/build/$obj\")\" \"$out/$u\" || exit 1
  # FAKE_NO_OBJ: the object and the .a are not written again.
  if [ -z \"${FAKE_NO_OBJ:-}\" ]; then
    echo o > \"$bd/build/$obj\"
    echo a > \"$bd/build/libHS$id.a\"
  fi
  for m in $mods; do
    case \" ${FAKE_SKIP:-} \" in *\" $m \"*) continue ;; esac
    case \" ${FAKE_ERRORS:-} \" in
      *\" $m \"*) echo \"vhc-export: $m: fake error\" > \"$out/$u/$m.error\" ;;
      *) printf '(header \"%s\" \"%s\")\\n(spec x)\\n' \"$u\" \"$m\" > \"$out/$u/$m.vcore\" ;;
    esac
  done
  [ -z \"${FAKE_PRIM:-}\" ] || echo x > \"$out/$u/GHC.Internal.Prim.vcore\"
  # FAKE_BOTH: a .error next to the first module's .vcore. FAKE_EXTRA:
  # an unregistered module's .vcore.
  set -- $mods
  [ -z \"${FAKE_BOTH:-}\" ] || echo e > \"$out/$u/$1.error\"
  [ -z \"${FAKE_EXTRA:-}\" ] || echo v > \"$out/$u/GHC.Internal.Extra.vcore\"
  exit 0
fi
# register: the conf, with what configure found as depends. ghc-internal
# exposes FAKE_MODULES (default Prim and Types) and hides X. ghc-prim
# only re-exports (two entries, one per line) and hides Dummy. base
# exposes Prelude and Data.Y and hides Base.H.
if [ \"${1:-}\" = register ]; then
  [ $inp = 1 ] && [ -n \"$f\" ] || { echo 'fake register: want --inplace --gen-pkg-config=F'; exit 6; }
  {
    echo \"id: ${FAKE_REG_ID:-$id}\"
    case $pk in
      ghc-internal)
        set -- ${FAKE_MODULES:-GHC.Internal.Prim GHC.Internal.Types}
        echo \"exposed-modules: $1\"; shift
        for m in \"$@\"; do echo \"    $m\"; done
        echo \"hidden-modules: GHC.Internal.X\" ;;
      ghc-prim)
        echo \"exposed-modules: GHC.CString from $deps:GHC.Internal.CString,\"
        echo \"    GHC.Prim from $deps:GHC.Internal.Prim\"
        echo \"hidden-modules: Dummy\" ;;
      base)
        echo \"exposed-modules: Prelude Data.Y\"
        echo \"hidden-modules: Base.H\" ;;
    esac
    echo \"depends: $deps\"
  } > \"$f\"
  exit 0
fi
# configure: it needs the packages in need registered in the
# --package-db (as Cabal), and records their ids in setup-config.
if [ \"${1:-}\" = configure ]; then
  [ \"${GHC_ENVIRONMENT:-}\" = - ] || exit 3
  for v in CFLAGS CXXFLAGS CPPFLAGS CPP CC LDFLAGS GHCRTS; do
    eval \"[ -z \\\"\\${$v+x}\\\" ]\" || { echo \"fake Setup: $v is set\"; exit 4; }
  done
  bd=; id=; db=
  for a in \"$@\"; do
    case $a in
      --builddir=*) bd=${a#--builddir=} ;;
      --ipid=*) id=${a#--ipid=} ;;
      --package-db=clear) ;;
      --package-db=*) db=${a#--package-db=} ;;
    esac
  done
  deps=
  for n in $need; do
    c=$(ls \"$db\"/\"$n\"-[0-9]*.conf 2>/dev/null)
    [ -n \"$c\" ] || { echo \"fake configure: no $n in $db\"; exit 7; }
    deps=\"$deps $(sed -n 's/^id: //p' \"$c\")\"
  done
  mkdir -p \"$bd/build/include\" || exit 1
  { pwd; for a in \"$@\"; do echo \"$a\"; done; } > \"$bd/args\"
  { echo \"config ${FAKE_SETUP_ID:-$id}\"; echo \"deps${deps}\"; } > \"$bd/setup-config\"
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

;; The fake ghc. Any call fails if CFLAGS and friends are set. --make
;; copies fake-exe to the exe and writes a file into -outputdir (like .o
;; files). With FAKE_FAIL set, --make fails. -E copies the input.
(define fake-ghc (abs-path (string-append work "/fake-ghc.sh")))
(call-with-output-file fake-ghc
  (lambda (p)
    (display (string-append "#!/bin/sh
# Every call: the driver unset these (init).
for v in CFLAGS CXXFLAGS CPPFLAGS CPP CC LDFLAGS GHCRTS; do
  eval \"[ -z \\\"\\${$v+x}\\\" ]\" || { echo \"fake ghc: $v is set\" >&2; exit 4; }
done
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

;; The fake ghc-pkg: --version (FAKE_PKG_VER), the global fields, init,
;; recache and list. With
;; --global-package-db=DB --no-user-package-db (DB alone): register F
;; (fails if DB has the id already or lacks a depends, as the real one),
;; check (exits FAKE_CHECK) and field PKG id, exposed-modules or
;; hidden-modules (a value may go on over indented lines).
(define fake-pkg (abs-path (string-append work "/fake-ghc-pkg.sh")))
(call-with-output-file fake-pkg
  (lambda (p)
    (display "#!/bin/sh
case \"$*\" in
  --version) echo \"GHC package manager version ${FAKE_PKG_VER:-9.14.1}\" ;;
  '--global field ghc-internal id --simple-output')
    echo \"${FAKE_IPID:-ghc-internal-9.1401.0-20f5}\" ;;
  '--global field ghc-internal version --simple-output')
    echo \"${FAKE_VERSION:-9.1401.0}\" ;;
  '--global field ghc-prim id --simple-output')
    echo \"${FAKE_GHC_PRIM_ID:-ghc-prim-0.13.1-60a4}\" ;;
  '--global field ghc-prim version --simple-output')
    echo \"${FAKE_PRIM_VERSION:-0.13.1}\" ;;
  '--global field base id --simple-output')
    echo \"${FAKE_BASE_ID:-base-4.22.0.0-2cc2}\" ;;
  '--global field base version --simple-output') echo 4.22.0.0 ;;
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
        for d in $(sed -n 's/^depends: //p' \"$2\"); do
          [ -e \"$db/$d.conf\" ] || { echo \"fake ghc-pkg: no $d for $id\" >&2; exit 1; }
        done
        cp \"$2\" \"$db/$id.conf\" ;;
      check) exit \"${FAKE_CHECK:-0}\" ;;
      'list --simple-output')
        for c in \"$db\"/*.conf; do b=${c##*/}; echo \"${b%.conf}\"; done ;;
      'field '*' --simple-output')
        awk -v f=\"$3\" '/^[a-z-]+:/ { on = (index($0, f \":\") == 1)
                                     if (on) { sub(/^[^:]*:[ ]*/, \"\"); print }
                                     next }
                       on { sub(/^[ ]*/, \"\"); print }' \"$db\"/\"$2\"-[0-9]*.conf ;;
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
  (run-capture (string-append clean-env " BOOT_DIR=" boot " GHC=" fake-ghc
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

;; boot-source.sh in tree mode writes the stamp the driver reads.
(let-values ([(status out err)
              (run-capture (string-append clean-env " VHC_GHC_SRC=" tree
                                          " sh tools/boot-source.sh " boot))])
  (check-equal! "boot-source tree: status 0" 0 status))
(check-equal! "boot-source tree: stamp" (string-append "tree " tree "\n")
              (slurp (string-append boot "/src/.done")))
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

;; An output is gone. CFLAGS and friends don't reach ghc (the fake
;; fails if they do).
(setup! (string-append "rm " (gen "Prim.hs")))
(let-values ([(status out err)
              (run-export "genprim" (string-append "CFLAGS=x CXXFLAGS=x CPPFLAGS=x"
                                                   " CPP=x CC=x LDFLAGS=x GHCRTS=x"))])
  (check-equal! "output gone: status 0" 0 status)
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

;; A ghc-pkg of another GHC is refused before anything runs.
(let-values ([(status out err) (run-export "genprim" "FAKE_PKG_VER=9.12.2")])
  (check-equal! "wrong ghc-pkg: status 1" 1 status)
  (check! "wrong ghc-pkg: message" (contains? err "version 9.12.2"))
  (check! "wrong ghc-pkg: nothing ran" (not (contains? out "running"))))

;; GHC_PKG's default: the ghc-pkg next to GHC, with GHC's suffix, else
;; plain ghc-pkg. Make's default is the same function.
(define bin (abs-path (string-append work "/bin")))
(setup! (string-append "mkdir -p " bin " && cp " fake-ghc " " bin "/ghc-9.14.1"
                       " && cp " fake-pkg " " bin "/ghc-pkg-9.14.1"
                       " && cp " fake-ghc " " bin "/ghc"))
(define (ghc-pkg-of ghc)
  (let-values ([(status out err)
                (run-capture (string-append ". tools/boot-lib.sh && ghc_pkg_of " ghc))])
    out))
(check-equal! "ghc_pkg_of: next to GHC" (string-append bin "/ghc-pkg-9.14.1\n")
              (ghc-pkg-of (string-append bin "/ghc-9.14.1")))
(check-equal! "ghc_pkg_of: none next to GHC" "ghc-pkg\n"
              (ghc-pkg-of (string-append bin "/ghc")))
(check-equal! "ghc_pkg_of: no GHC" "ghc-pkg\n" (ghc-pkg-of "/nope/ghc"))
;; ghcup's case: a bare ghc on PATH, ghc-pkg next to it.
(define bin2 (abs-path (string-append work "/bin2")))
(setup! (string-append "mkdir -p " bin2 " && cp " fake-ghc " " bin2 "/ghc"
                       " && cp " fake-pkg " " bin2 "/ghc-pkg"))
(let-values ([(status out err)
              (run-capture (string-append "PATH=" bin2 ":$PATH && . tools/boot-lib.sh"
                                          " && ghc_pkg_of ghc"))])
  (check-equal! "ghc_pkg_of: bare ghc on PATH" (string-append bin2 "/ghc-pkg\n") out))
(let-values ([(status out err)
              (run-capture (string-append
                            "printf 'show:\\n\\t@echo $(GHC_PKG)\\n' | "
                            "env -u MAKEFLAGS -u MAKELEVEL -u MFLAGS -u GHC_PKG "
                            "make -s -f Makefile -f - show GHC=" bin "/ghc-9.14.1"))])
  (check-equal! "make GHC_PKG: next to GHC" (string-append bin "/ghc-pkg-9.14.1\n") out))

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

;;; ghc-prim and base

(define prim-id "ghc-prim-0.13.1-60a4")
(define base-id "base-4.22.0.0-2cc2")
(define prim-store (in-boot (string-append "core/" prim-id)))
(define base-store (in-boot (string-append "core/" base-id)))
(define (in-base m) (string-append base-store "/" m))
(define prim-stamp (in-boot "stamps/ghc-prim"))
(define base-stamp (in-boot "stamps/base"))
(define base-log (in-boot "logs/base.log"))

;; Runs a step (all by default) with the fake plugin.
(define (run-all env) (run-export "all" (string-append "VHC_PLUGIN=" plugin " " env)))

;; Do the step lines of OUT say "running" for exactly the RUN steps and
;; "up to date" for the others?
(define all-steps '("genprim" "ghc-internal-configure" "ghc-internal" "ghc-prim" "base"))
(define (ran-only? out run)
  (for-all (lambda (s)
             (contains? out (string-append "\n" s (if (member s run)
                                                       ": running"
                                                       ": up to date"))))
           all-steps))
;; run-capture's out has no newline before the first line.
(define (nl s) (string-append "\n" s))

(let-values ([(status out err) (run-all "BOOT_JOBS=4")])
  (check-equal! "all: status 0" 0 status)
  (check! "all: ghc-prim and base run" (ran-only? (nl out) '("ghc-prim" "base"))))

;; ghc-prim: the re-exports are not its modules, Dummy is.
(check! "prim: Dummy.vcore" (file-exists? (string-append prim-store "/Dummy.vcore")))
(check! "prim: counts" (contains? (slurp (in-boot "logs/ghc-prim.log"))
                                  "modules: 1 (vcore 1, error 0)"))
(check! "prim: .cabal as it is"
        (string=? (slurp (string-append prim-dir "/ghc-prim.cabal"))
                  (slurp (in-boot "pkg/ghc-prim/ghc-prim.cabal"))))
(check! "prim: Setup.hs is defaultMain"
        (contains? (slurp (in-boot "setup/ghc-prim/Setup.hs")) "main = defaultMain"))
(check! "base: own Setup.hs"
        (contains? (slurp (in-boot "setup/base/Setup.hs")) "main = defaultMain"))
(let ([args (slurp (in-boot "dist/ghc-prim/args"))])
  (check! "prim configure: cwd"
          (starts-with? args (string-append (in-boot "pkg/ghc-prim") "\n")))
  (for-each
   (lambda (a)
     (check! (string-append "prim configure: arg " a)
             (contains? args (string-append "\n" a "\n"))))
   (list "configure" (string-append "--ipid=" prim-id) "--package-db=clear"
         (string-append "--package-db=" boot "/db") "--enable-optimization=2"
         (string-append "--builddir=" boot "/dist/ghc-prim")
         (string-append "--with-compiler=" fake-ghc)
         (string-append "--with-hc-pkg=" fake-pkg)))
  (check! "prim configure: no bignum, no CPPFLAGS"
          (not (or (contains? args "bignum") (contains? args "CPPFLAGS")))))
(let ([args (slurp (in-boot "dist/ghc-prim/build-args"))])
  (for-each
   (lambda (a)
     (check! (string-append "prim build: arg " a)
             (contains? args (string-append "\n" a "\n"))))
   (list "build" "-j4"
         (string-append "--ghc-option=-fplugin-library=" plugin
                        ";vhc-export;VHC.Export.Plugin;[\"" boot
                        "/core\",\"externals\",\"keep-going\"]")
         "--ghc-option=-fplugin-trustworthy")))

;; base: .cabal from .cabal.in, three modules, depends on both in db/.
(let ([c (slurp (in-boot "pkg/base/base.cabal"))])
  (check! "base: .cabal written"
          (and (contains? c "ghc-internal == 9.1401.*") (not (contains? c "@Project"))))
  (check! "base: e-mail kept" (contains? c "<c@haskell.org>")))
(check! "base: counts" (contains? (slurp base-log) "modules: 3 (vcore 3, error 0)"))
(check! "base: header unit"
        (starts-with? (slurp (in-base "Prelude.vcore"))
                      (string-append "(header \"" base-id "\"")))
(check! "base: ipid" (contains? (slurp (in-boot "dist/base/args"))
                                (string-append "\n--ipid=" base-id "\n")))
(check! "base: depends on both"
        (contains? (slurp (in-boot (string-append "db/" base-id ".conf")))
                   (string-append "depends: ghc-internal-9.1401.0-20f5 " prim-id)))
(let-values ([(status out err)
              (run-capture (string-append fake-pkg " --global-package-db=" boot "/db"
                                          " --no-user-package-db list --simple-output"))])
  (check-equal! "db: four units"
                (string-append base-id "\nghc-internal-9.1401.0-20f5\n"
                               prim-id "\nrts-1.0.3\n")
                out))

;; Up to date for all, also with another BOOT_JOBS.
(let-values ([(status out err) (run-all "BOOT_JOBS=2")])
  (check-equal! "all again: status 0" 0 status)
  (check! "all again: all up to date" (ran-only? (nl out) '())))
(let-values ([(status out err) (run-export "base" (string-append "VHC_PLUGIN=" plugin))])
  (check! "base step: all up to date" (ran-only? (nl out) '())))

;; A new plugin runs the three package steps only.
(plugin! "v3")
(let-values ([(status out err) (run-all "")])
  (check-equal! "all new plugin: status 0" 0 status)
  (check! "all new plugin: three run"
          (ran-only? (nl out) '("ghc-internal" "ghc-prim" "base"))))

;; ghc-internal alone runs (db/ back to rts and it): both run after it.
(rm-gi-stamp!)
(let-values ([(status out err) (run-gi "")])
  (check-equal! "gi alone: status 0" 0 status))
(let-values ([(status out err) (run-all "")])
  (check! "after gi: two run" (ran-only? (nl out) '("ghc-prim" "base"))))

;; ghc-prim runs again: base too. base alone: only base.
(setup! (string-append "rm " prim-stamp))
(let-values ([(status out err) (run-all "")])
  (check! "prim stamp gone: two run" (ran-only? (nl out) '("ghc-prim" "base"))))
(setup! (string-append "rm " base-stamp))
(let-values ([(status out err) (run-all "")])
  (check! "base stamp gone: base runs" (ran-only? (nl out) '("base"))))

;; ghc-prim's db/ entry gone: both run (base can't configure without it).
(setup! (string-append "rm " (in-boot (string-append "db/" prim-id ".conf"))))
(let-values ([(status out err) (run-all "")])
  (check-equal! "prim conf gone: status 0" 0 status)
  (check! "prim conf gone: two run" (ran-only? (nl out) '("ghc-prim" "base"))))

;; A stale store file goes. A .error is fine.
(setup! (string-append "echo old > " (in-base "Old.vcore") " && rm " base-stamp))
(let-values ([(status out err) (run-all "FAKE_ERRORS=Data.Y")])
  (check-equal! "base .error: status 0" 0 status))
(check! "base stale: gone" (not (file-exists? (in-base "Old.vcore"))))
(check! "base .error: counted" (contains? (slurp base-log) "(vcore 2, error 1)"))

;; The module set by names: a hidden module with no file, an extra file.
(setup! (string-append "rm " base-stamp))
(let-values ([(status out err) (run-all "FAKE_SKIP=Base.H")])
  (check-equal! "base skip: status 1" 1 status)
  (check! "base skip: log names it"
          (contains? (slurp base-log) "no .vcore or .error for:\nBase.H"))
  (check! "base skip: no stamp" (not (file-exists? base-stamp))))
(let-values ([(status out err) (run-all "FAKE_EXTRA=1")])
  (check-equal! "base extra: status 1" 1 status)
  (check! "base extra: log names it"
          (contains? (slurp base-log) "not a registered module:\nGHC.Internal.Extra")))
;; ghc-prim: a re-export is not a module of its own. base good first,
;; so its db/ entry is there.
(let-values ([(status out err) (run-all "")])
  (check-equal! "base good: status 0" 0 status))
(check! "base good: db/ entry"
        (file-exists? (in-boot (string-append "db/" base-id ".conf"))))
(setup! (string-append "rm " prim-stamp))
(let-values ([(status out err) (run-all "FAKE_SKIP=Dummy")])
  (check-equal! "prim skip: status 1" 1 status)
  (check! "prim skip: base not run" (not (contains? out "base: running")))
  (check! "prim skip: log names it"
          (contains? (slurp (in-boot "logs/ghc-prim.log"))
                     "no .vcore or .error for:\nDummy")))
;; ghc-prim's run removed base's db/ entry (base depends on it).
(check! "prim skip: base's db/ entry gone"
        (not (file-exists? (in-boot (string-append "db/" base-id ".conf")))))

;; A wrong .cabal version fails. A left @Name@ in base's .cabal.in too.
(let-values ([(status out err) (run-all "FAKE_PRIM_VERSION=0.13.2")])
  (check-equal! "prim version: status 1" 1 status)
  (check! "prim version: log says so"
          (contains? (slurp (in-boot "logs/ghc-prim.log"))
                     "version 0.13.1, installed 0.13.2")))
(setup! (string-append "echo 'x: @Foo@' >> " base-in))
(let-values ([(status out err) (run-all "")])
  (check-equal! "base @Name@: status 1" 1 status)
  (check! "base @Name@: log names it" (contains? (slurp base-log) "@Foo@")))
(setup! (string-append "printf '" base-text "' > " base-in))

;; An id that is not NAME-VERSION-...: refused before anything runs.
;; So is --run all.
(let-values ([(status out err) (run-all "FAKE_BASE_ID=other-1")])
  (check-equal! "base id: status 1" 1 status)
  (check! "base id: message" (contains? err "unexpected base id"))
  (check! "base id: nothing ran" (not (contains? out "running"))))
(let-values ([(status out err) (run-all "FAKE_GHC_PRIM_ID=ghc-prim")])
  (check-equal! "prim id: status 1" 1 status)
  (check! "prim id: message" (contains? err "unexpected ghc-prim id"))
  (check! "prim id: nothing ran" (not (contains? out "running"))))
(let-values ([(status out err) (run-export "--run all" "")])
  (check-equal! "--run all: status 2" 2 status))

;; Good again: CFLAGS and friends don't reach the Simple Setup either.
;; base failed last, so remove ghc-prim's stamp for both to run.
(setup! (string-append "rm " prim-stamp))
(let-values ([(status out err)
              (run-all "CFLAGS=x CXXFLAGS=x CPPFLAGS=x CPP=x CC=x LDFLAGS=x GHCRTS=x")])
  (check-equal! "all CFLAGS set: status 0" 0 status)
  (check! "all CFLAGS set: two run" (ran-only? (nl out) '("ghc-prim" "base"))))
(check-equal! "all: tree still untouched" before (let-values ([(s o e) (tree-files)]) o))

;;; verify

(define (run-verify) (run-export "verify" (string-append "VHC_PLUGIN=" plugin)))

;; Runs verify and wants exit 1 with msg on stderr.
(define (verify-fails! name msg)
  (let-values ([(status out err) (run-verify)])
    (check-equal! (string-append name ": status 1") 1 status)
    (check! (string-append name ": message") (contains? err msg))))

;; Every path under BOOT_DIR with its size and mtime (ns), to see that
;; verify writes nothing.
(define (boot-files)
  (let-values ([(s o e) (run-capture (string-append "find " boot
                                                    " -printf '%p %s %T@\\n' | sort"))])
    o))

(define boot-before (boot-files))
(let-values ([(status out err) (run-verify)])
  (check-equal! "verify: status 0" 0 status)
  (check! "verify: says ok" (contains? out "verify: ok"))
  (check! "verify: nothing ran" (not (contains? out "running")))
  (check-equal! "verify: no stderr" "" err))
(check-equal! "verify: writes nothing" boot-before (boot-files))

;; A stale stamp: another key in ghc-prim's stamp.
(define prim-stamp-text (slurp prim-stamp))
(call-with-output-file prim-stamp (lambda (p) (display "old\nrun 1 1\n" p)) 'replace)
(verify-fails! "verify stale" "ghc-prim is not up to date: an input changed")
(call-with-output-file prim-stamp (lambda (p) (display prim-stamp-text p)) 'replace)

;; A missing unit dir (moved away and back).
(setup! (string-append "mv " base-store " " work "/base-away"))
(verify-fails! "verify no unit" (string-append "no " base-store))
(setup! (string-append "mv " work "/base-away " base-store))

;; An extra dir in core/.
(setup! (string-append "mkdir " (in-boot "core/old-1")))
(verify-fails! "verify extra unit" "core/old-1 is not one of the units")
(setup! (string-append "rmdir " (in-boot "core/old-1")))

;; A file for no registered module (the outputs don't see it).
(setup! (string-append "echo x > " (in-store "GHC.Internal.Extra.vcore")))
(verify-fails! "verify extra file" "does not match")
(verify-fails! "verify extra file names it" "\nGHC.Internal.Extra\n")
(setup! (string-append "rm " (in-store "GHC.Internal.Extra.vcore")))

(let-values ([(status out err) (run-verify)])
  (check-equal! "verify again: status 0" 0 status))

;;; boot-prune

;; Runs tools/boot-prune.sh on the store, with ARGS before BOOT_DIR.
;; ENV is a string of VAR=value assignments.
(define (run-prune-env env args)
  (run-capture (string-append clean-env " GHC=" fake-ghc " GHC_PKG=" fake-pkg
                              " VHC_PLUGIN=" plugin " " env " sh tools/boot-prune.sh "
                              args " " boot)))
(define (run-prune args) (run-prune-env "" args))

;; Every path under BOOT_DIR but the dirs, with size and mtime: a
;; prune changes the mtimes of the dirs it removes from.
(define (store-files)
  (let-values ([(s o e) (run-capture (string-append "find " boot
                                                    " ! -type d -printf '%p %s %T@\\n'"
                                                    " | LC_ALL=C sort"))])
    (split-lines o)))

;; Writes "x" to each file under BOOT_DIR, making its dir.
(define (put-files! fs)
  (for-each (lambda (f)
              (setup! (string-append "mkdir -p $(dirname " (in-boot f) ") && echo x > "
                                     (in-boot f))))
            fs))

;; Objects that go, and files next to them that stay: GHC reads the
;; .hi files, and the C library key hashes the headers. The three
;; objects that verify checks stay too.
(define gone-objs
  '("dist/ghc-internal/build/GHC/Internal/X.o"
    "dist/ghc-internal/build/GHC/Internal/X.o-boot"
    "dist/ghc-internal/build/GHC/Internal/X.dyn_o"
    "dist/ghc-internal/build/GHC/Internal/X.p_o"
    "dist/ghc-internal/build/cbits/x.o"
    "dist/base/build/Data/Y.o"))
(define kept-files
  '("dist/ghc-internal/build/GHC/Internal/X.hi"
    "dist/ghc-internal/build/GHC/Internal/X.hi-boot"
    "dist/ghc-internal/build/GHC/Internal/X.dyn_hi"
    "dist/ghc-internal/build/autogen/cabal_macros.h"
    "dist/base/build/Data/Y.hi"
    "dist/ghc-internal/build/GHC/Internal/Base.o"
    "dist/ghc-prim/build/Dummy.o"
    "dist/base/build/Prelude.o"))

;; Usage: exit 2.
(let-values ([(status out err) (run-capture "sh tools/boot-prune.sh")])
  (check-equal! "prune no args: status 2" 2 status))
(let-values ([(status out err) (run-capture "sh tools/boot-prune.sh -x /tmp")])
  (check-equal! "prune bad flag: status 2" 2 status))
(let-values ([(status out err) (run-capture "sh tools/boot-prune.sh build/x")])
  (check-equal! "prune relative dir: status 2" 2 status))
(let-values ([(status out err) (run-capture "sh tools/boot-prune.sh '/tmp/a&b'")])
  (check-equal! "prune odd char: status 2" 2 status)
  (check! "prune odd char: says so" (contains? err "may only have")))

;; A failed verify refuses: nothing goes.
(put-files! (append gone-objs kept-files))
(call-with-output-file prim-stamp (lambda (p) (display "old\nrun 1 1\n" p)) 'replace)
(let ([files (store-files)])
  (let-values ([(status out err) (run-prune "")])
    (check-equal! "prune stale: status 1" 1 status)
    (check! "prune stale: verify says why" (contains? err "ghc-prim is not up to date"))
    (check! "prune stale: refused" (contains? err "nothing removed")))
  (check-equal! "prune stale: nothing removed" files (store-files)))
(call-with-output-file prim-stamp (lambda (p) (display prim-stamp-text p)) 'replace)

;; A tree stamp: an old src/ghc-9.14.1 stays, the objects go.
(setup! (string-append "mkdir -p " boot "/src/ghc-9.14.1 && echo x > "
                       boot "/src/ghc-9.14.1/old"))
(let-values ([(status out err) (run-prune "")])
  (check-equal! "prune tree: status 0" 0 status)
  (check! "prune tree: says the src dir stays" (contains? out "tree stamp"))
  (check! "prune tree: verify ok after" (contains? out "verify ok after")))
(check! "prune tree: src kept" (file-exists? (in-boot "src/ghc-9.14.1/old")))
(check! "prune tree: objects gone"
        (for-all (lambda (f) (not (file-exists? (in-boot f)))) gone-objs))
(check! "prune tree: the rest kept"
        (for-all (lambda (f) (file-exists? (in-boot f))) kept-files))

;; A sha stamp: boot-source extracts a fake tarball (its sha is the
;; pin) kept in src/, as a download leaves it. Every step runs again
;; (the source id is in the keys).
(define tar-dir (abs-path (string-append work "/tar")))
(define tarball (in-boot "src/ghc-9.14.1-src.tar.xz"))
(define pin (abs-path (string-append work "/pin")))
(setup! (string-append "rm -rf " tar-dir " " boot "/src/ghc-9.14.1 " boot "/src/.done"
                       " && mkdir -p " tar-dir " && cp -R " tree " " tar-dir "/ghc-9.14.1"
                       " && tar -cJf " tarball " -C " tar-dir " ghc-9.14.1"
                       " && sha256sum " tarball " | cut -d ' ' -f 1 > " pin))
(define (run-source)
  (run-capture (string-append clean-env " GHC_SRC_SHA256_FILE=" pin
                              " GHC_SRC_URL=file:///nonexistent"
                              " sh tools/boot-source.sh " boot)))
(let-values ([(status out err) (run-source)])
  (check-equal! "sha source: status 0" 0 status)
  (check! "sha source: extracted" (contains? out "extracted")))
(define done-text (slurp (in-boot "src/.done")))
(check-equal! "sha source: stamp is the sha" (slurp pin) done-text)
(let-values ([(status out err) (run-all "")])
  (check-equal! "sha all: status 0" 0 status))
(let-values ([(status out err) (run-verify)])
  (check-equal! "sha verify: status 0" 0 status))

(define key-work (abs-path (string-append work "/keys")))
(setup! (string-append "mkdir -p " key-work))

;; The vcores and errors of a unit dir, as package-key-input wants them.
(define (unit-vcores dir)
  (map (lambda (m) (list m "store" (string-append dir "/" m ".vcore")))
       (names-with-ext dir ".vcore")))
(define (unit-errors dir)
  (map (lambda (m) (cons m (string-append dir "/" m ".error")))
       (names-with-ext dir ".error")))

;; The keys trunk-build and trunk-check compute from the store: each
;; unit's package key, and ghc-internal's C library key (it hashes the
;; headers of the include dirs and cbits).
(define (store-keys)
  (let* ([common (current-key-common key-work)]
         [units (list-sort string<? (directory-list (in-boot "core")))]
         [pkg-keys
          (map (lambda (u)
                 (let ([dir (in-boot (string-append "core/" u))])
                   (key-text (package-key-input key-work common key-work
                                                (unit-vcores dir) (unit-errors dir)
                                                '() #f))))
               units)]
         [pdir (in-boot "pkg/ghc-internal")]
         [lib-key (library-key key-work fake-cc "cc" #f
                               (list (string-append pdir "/include")
                                     (in-boot "dist/ghc-internal/build/include")
                                     (in-boot "dist/ghc-internal/build/autogen"))
                               pdir (find-files (string-append pdir "/cbits") "*.c")
                               key-work '())])
    (cons lib-key pkg-keys)))

;; The extra files again (the steps cleared dist/), then the state
;; before the prune.
(put-files! (append gone-objs kept-files))
(define src-tree (in-boot "src/ghc-9.14.1"))
(define tree-entries (list-sort string<? (directory-list src-tree)))
(define keys-before (store-keys))
(define files-before (store-files))
(check! "sha: the keys hash some headers" (contains? (car keys-before) "HsBaseConfig.h"))

;; Does -n's output list path?
(define (listed? out path)
  (contains? out (string-append "would remove " path " (")))

;; -n lists, removes nothing. The tree is one entry: its contents.
(let-values ([(status out err) (run-prune "-n")])
  (check-equal! "prune -n: status 0" 0 status)
  (check! "prune -n: lists the tree" (listed? out (string-append src-tree "/*")))
  (check! "prune -n: lists the objects"
          (for-all (lambda (f) (listed? out (in-boot f))) gone-objs))
  (check! "prune -n: not the kept files"
          (not (exists (lambda (f) (contains? out (in-boot f))) kept-files)))
  (check! "prune -n: the total"
          (contains? out (string-append "would remove "
                                        (number->string (+ 1 (length gone-objs)))
                                        " entries, "))))
(check-equal! "prune -n: nothing removed" files-before (store-files))

;; A prune removes exactly those.
(let-values ([(status out err) (run-prune "")])
  (check-equal! "prune sha: status 0" 0 status)
  (check! "prune sha: MB freed" (contains? out " MB freed"))
  (check! "prune sha: verify ok after" (contains? out "verify ok after")))
;; Is the store-files line one of a removed file?
(define (gone? line)
  (or (starts-with? line (string-append src-tree "/"))
      (exists (lambda (f) (starts-with? line (string-append (in-boot f) " ")))
              gone-objs)))
(check-equal! "prune sha: exactly the candidates go"
              (filter (lambda (l) (not (gone? l))) files-before) (store-files))
(check! "prune sha: the src dir stays, empty"
        (and (file-directory? src-tree) (null? (directory-list src-tree))))
(check! "prune sha: tarball and stamp kept"
        (and (file-exists? tarball) (string=? done-text (slurp (in-boot "src/.done")))))
(let-values ([(status out err) (run-verify)])
  (check-equal! "prune sha: verify ok" 0 status))
(check-equal! "prune sha: the keys don't change" keys-before (store-keys))

;; A second prune does nothing.
(define files-pruned (store-files))
(let-values ([(status out err) (run-prune "")])
  (check-equal! "prune again: status 0" 0 status)
  (check! "prune again: nothing" (contains? out "nothing to remove")))
(check-equal! "prune again: nothing removed" files-pruned (store-files))

;; boot-source extracts the tree again, with the same stamp.
(let-values ([(status out err) (run-source)])
  (check-equal! "source after prune: status 0" 0 status)
  (check! "source after prune: extracted" (contains? out "extracted")))
(check-equal! "source after prune: the tree is back" tree-entries
              (list-sort string<? (directory-list src-tree)))
(check-equal! "source after prune: same stamp" done-text (slurp (in-boot "src/.done")))
(let-values ([(status out err) (run-verify)])
  (check-equal! "source after prune: verify ok" 0 status))

;; No tarball: the tree stays.
(setup! (string-append "mv " tarball " " work "/tarball-away"))
(let-values ([(status out err) (run-prune "-n")])
  (check-equal! "prune no tarball: status 0" 0 status)
  (check! "prune no tarball: says so" (contains? out "the src tree stays"))
  (check! "prune no tarball: tree not listed"
          (not (listed? out (string-append src-tree "/*")))))
(setup! (string-append "mv " work "/tarball-away " tarball))

;; A tarball with another sha: the tree stays.
(setup! (string-append "mv " tarball " " work "/tarball-away && echo other > " tarball))
(let-values ([(status out err) (run-prune "-n")])
  (check-equal! "prune other sha: status 0" 0 status)
  (check! "prune other sha: says so" (contains? out "is not src/.done's"))
  (check! "prune other sha: tree not listed"
          (not (listed? out (string-append src-tree "/*")))))
(setup! (string-append "mv " work "/tarball-away " tarball))

;; Symlinks: a symlinked tree and a symlinked dist/base/build stay, and
;; so do their targets.
(define real-tree (abs-path (string-append work "/real-tree")))
(define base-build (in-boot "dist/base/build"))
(define real-build (abs-path (string-append work "/real-build")))
(setup! (string-append "rm -rf " real-tree " " real-build
                       " && mv " src-tree " " real-tree
                       " && ln -s " real-tree " " src-tree
                       " && mv " base-build " " real-build " && ln -s " real-build " "
                       base-build))
(put-files! (append gone-objs kept-files))
(let-values ([(status out err) (run-prune "")])
  (check-equal! "prune links: status 0" 0 status)
  (check! "prune links: says the tree stays"
          (contains? out (string-append src-tree " is a symlink: it stays")))
  (check! "prune links: says the build dir stays"
          (contains? out (string-append base-build " is a symlink: it stays"))))
(check-equal! "prune links: the tree's target is whole" tree-entries
              (list-sort string<? (directory-list real-tree)))
(check! "prune links: the build dir's target is whole"
        (file-exists? (string-append real-build "/Data/Y.o")))
(check! "prune links: other objects gone"
        (not (file-exists? (in-boot "dist/ghc-internal/build/GHC/Internal/X.o"))))
(setup! (string-append "rm " src-tree " " base-build " && mv " real-tree " " src-tree
                       " && mv " real-build " " base-build))

;; A symlinked src and a symlinked dist/base: their targets stay whole.
;; Without these checks the tree in the target and the objects under
;; the link would go.
(define boot-src (in-boot "src"))
(define real-src (abs-path (string-append work "/real-src")))
(define base-dist (in-boot "dist/base"))
(define real-base (abs-path (string-append work "/real-base")))
(setup! (string-append "rm -rf " real-src " " real-base
                       " && mv " boot-src " " real-src " && ln -s " real-src " " boot-src
                       " && mv " base-dist " " real-base " && ln -s " real-base " "
                       base-dist))
(put-files! gone-objs)
(let-values ([(status out err) (run-prune "")])
  (check-equal! "prune src link: status 0" 0 status)
  (check! "prune src link: says src stays"
          (contains? out (string-append boot-src " is a symlink: it stays")))
  (check! "prune dist/base link: says it stays"
          (contains? out (string-append base-dist " is a symlink: it stays"))))
(check-equal! "prune src link: the target's tree is whole" tree-entries
              (list-sort string<? (directory-list (string-append real-src
                                                                 "/ghc-9.14.1"))))
(check! "prune dist/base link: the target's object stays"
        (file-exists? (string-append real-base "/build/Data/Y.o")))
(setup! (string-append "rm " boot-src " " base-dist " && mv " real-src " " boot-src
                       " && mv " real-base " " base-dist))

;; A symlinked dist: no object in its target goes.
(define boot-dist (in-boot "dist"))
(define real-dist (abs-path (string-append work "/real-dist")))
(setup! (string-append "rm -rf " real-dist " && mv " boot-dist " " real-dist
                       " && ln -s " real-dist " " boot-dist))
(put-files! gone-objs)
(let-values ([(status out err) (run-prune "")])
  (check-equal! "prune dist link: status 0" 0 status)
  (check! "prune dist link: says so"
          (contains? out (string-append boot-dist " is a symlink: it stays"))))
(check! "prune dist link: the target's objects stay"
        (file-exists? (string-append real-dist "/ghc-internal/build/GHC/Internal/X.o")))
(setup! (string-append "rm " boot-dist " && mv " real-dist " " boot-dist))

;; A space in an object's name: it goes, its .hi stays.
(define spaced-o (in-boot "dist/ghc-internal/build/GHC/Internal/A B.o"))
(define spaced-hi (in-boot "dist/ghc-internal/build/GHC/Internal/A B.hi"))
(setup! (string-append "echo x > '" spaced-o "' && echo x > '" spaced-hi "'"))
(let-values ([(status out err) (run-prune "-n")])
  (check! "prune space -n: listed" (listed? out spaced-o)))
(let-values ([(status out err) (run-prune "")])
  (check-equal! "prune space: status 0" 0 status))
(check! "prune space: the object goes" (not (file-exists? spaced-o)))
(check! "prune space: the .hi stays" (file-exists? spaced-hi))

;; The tree back for the tests below.
(let-values ([(status out err) (run-source)])
  (check-equal! "source again: status 0" 0 status))

;; A fake rm: FAKE_RM_FAIL fails every call, FAKE_RM_BREAK=FILE runs the
;; real rm and then writes a stale key to FILE.
(define rm-bin (abs-path (string-append work "/rm-bin")))
(define real-rm
  (let-values ([(s o e) (run-capture "command -v rm")]) (car (split-lines o))))
(setup! (string-append "mkdir -p " rm-bin))
(call-with-output-file (string-append rm-bin "/rm")
  (lambda (p)
    (display (string-append "#!/bin/sh
[ -z \"${FAKE_RM_FAIL:-}\" ] || exit 1
" real-rm " \"$@\" || exit
[ -z \"${FAKE_RM_BREAK:-}\" ] || printf 'old\\nrun 1 1\\n' > \"$FAKE_RM_BREAK\"
") p))
  'replace)
(setup! (string-append "chmod +x " rm-bin "/rm"))
(define rm-path (string-append "PATH=" rm-bin ":$PATH"))
(define prune-old (in-boot "src/.prune-old"))

;; rm fails: the tree was moved first, so it is whole in src/.prune-old
;; and src/ghc-9.14.1 is empty. Never half a tree in place.
(let-values ([(status out err)
              (run-prune-env (string-append rm-path " FAKE_RM_FAIL=1") "")])
  (check-equal! "prune rm fails: status 1" 1 status)
  (check! "prune rm fails: says run again" (contains? err "run boot-prune again")))
(check! "prune rm fails: the tree is empty"
        (and (file-directory? src-tree) (null? (directory-list src-tree))))
(check-equal! "prune rm fails: the old tree is whole" tree-entries
              (list-sort string<? (directory-list prune-old)))

;; The next prune lists and removes the leftover.
(let-values ([(status out err) (run-prune "-n")])
  (check! "prune leftover -n: listed" (listed? out prune-old)))
(let-values ([(status out err) (run-prune "")])
  (check-equal! "prune leftover: status 0" 0 status))
(check! "prune leftover: gone" (not (file-exists? prune-old)))
(let-values ([(status out err) (run-verify)])
  (check-equal! "prune leftover: verify ok" 0 status))

;; A verify that fails after the prune: exit 1. The stamps changed when
;; every step ran for the sha stamp, so ghc-prim's is read again here.
(define prim-stamp-sha (slurp prim-stamp))
(put-files! gone-objs)
(let-values ([(status out err)
              (run-prune-env (string-append rm-path " FAKE_RM_BREAK=" prim-stamp) "")])
  (check-equal! "prune verify after fails: status 1" 1 status)
  (check! "prune verify after fails: says so" (contains? err "verify failed after")))
(call-with-output-file prim-stamp (lambda (p) (display prim-stamp-sha p)) 'replace)
(let-values ([(status out err) (run-verify)])
  (check-equal! "prune end: verify ok" 0 status))
