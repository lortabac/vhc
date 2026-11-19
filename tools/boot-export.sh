#!/bin/sh
# Boot package export driver. A call runs STEP and the steps it needs.
# Usage: boot-export.sh STEP
#   genprim  build genprimopcode, make primops.txt, PrimopWrappers.hs
#            and Prim.hs under BOOT_DIR/gen (D110).
#   ghc-internal-configure  runs genprim, then copies ghc-internal to
#            BOOT_DIR/pkg, writes its .cabal, adds fs.c/fs.h and the
#            generated modules, compiles its Setup, makes BOOT_DIR/db
#            with rts only and runs Setup configure (D173).
#   ghc-internal  runs ghc-internal-configure, then Setup build with the
#            plugin into BOOT_DIR/core/ghc-internal, registers it in
#            BOOT_DIR/db and checks the module set (D173).
#   ghc-prim  runs ghc-internal, then copies, configures (a defaultMain
#            Setup), builds with the plugin into
#            BOOT_DIR/core/ghc-prim-ID, registers and checks the same way.
#   base     runs ghc-prim, then the same for base (.cabal from
#            .cabal.in), into BOOT_DIR/core/base-ID.
#   all      the same as base: every step, each up to date or run.
#   verify   builds nothing. Exit 0 when every step is up to date (the
#            same test as "STEP: up to date") and each core/<unit> has
#            exactly the files of dist/<pkg>/vhc-modules, for the three
#            units, with no other entry in core/. Else it says why on
#            stderr and exits 1. make boot-check runs it first.
# Environment:
#   BOOT_DIR  absolute dir for the export (default: build/boot here).
#             No space, quote, colon, semicolon or backslash
#             (check_path in boot-lib.sh).
#   GHC       the 9.14.1 compiler (default: ghc)
#   GHC_PKG   its ghc-pkg (default: the one next to GHC, else ghc-pkg).
#             It must say the same version as GHC.
#   VHC_PLUGIN  absolute path of the plugin .so (default:
#             build/plugin/libvhc-export.so here, from make plugin).
#             Same path rule as BOOT_DIR.
#   BOOT_JOBS  Setup build -j (default 8). Not in the stamp.
# The source comes from BOOT_DIR/src/.done (run boot-source.sh first):
# either a sha (tarball, BOOT_DIR/src/ghc-9.14.1) or "tree PATH".
# A source tree is only read. We copy what we compile into BOOT_DIR.
# A step writes BOOT_DIR/logs/STEP.log and STEP.time (wall time and max
# RSS if /usr/bin/time exists, else wall time), and the stamp
# BOOT_DIR/stamps/STEP. The stamp holds a sha256 of a key: source id,
# GHC version, ghc-internal unit id, this script, boot-lib.sh, and
# extra args. Same key and outputs in place: "STEP: up to date". A step
# that needs an earlier one runs it first (its "up to date" or
# "running" shows too).
# The stamp's second line is a run id (time and pid), so a rerun with
# the same key still changes the stamp, and steps keyed on it run too.
# In tree mode the key holds the tree's path, not its files: after
# editing the tree, remove the stamps.
# GHC_PACKAGE_PATH must not be set (Cabal refuses it).
# Step names have "-". Their functions use "_" (step_ghc_internal_configure).
# Make's boot-export runs boot-source first. This script needs
# BOOT_DIR/src/.done, so it never gets the source itself.
# Internal: "boot-export.sh --run STEP" runs the step body (so that
# /usr/bin/time can wrap it).
set -u

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(dirname "$here")
. "$here/boot-lib.sh"
GHC=${GHC:-ghc}
GHC_PKG=${GHC_PKG:-$(ghc_pkg_of "$GHC")}
BOOT_DIR=${BOOT_DIR:-$root/build/boot}
BOOT_JOBS=${BOOT_JOBS:-8}
PLUGIN=${VHC_PLUGIN:-$root/build/plugin/libvhc-export.so}
# No user package env can leak into any GHC call.
GHC_ENVIRONMENT=-
# For the "--run STEP" re-exec: it gets the same tools (init makes them
# absolute) and BOOT_JOBS. Setup gets the tools as args.
export GHC_ENVIRONMENT GHC GHC_PKG BOOT_JOBS

die() {
  echo "boot-export: $*" >&2
  exit 1
}

# The steps. Each has a step_NAME and an outputs_NAME (files that must
# exist and be non-empty for the stamp to count).
steps="genprim ghc-internal-configure ghc-internal ghc-prim base"

usage() {
  echo "usage: boot-export.sh STEP   (steps: $steps all verify)" >&2
  exit 2
}

# The step name comes first, before anything is created.
run_mode=0
if [ $# -eq 2 ] && [ "$1" = --run ]; then
  run_mode=1
  shift
fi
[ $# -eq 1 ] || usage
step=$1
# "all" and "verify" are not step bodies: no --run all.
step_ok=0
if { [ "$step" = all ] || [ "$step" = verify ]; } && [ $run_mode = 0 ]; then
  step_ok=1
fi
verify=0
[ "$step" != verify ] || verify=1
case " $steps " in
  *" $step "*) step_ok=1 ;;
esac
[ $step_ok = 1 ] || { echo "boot-export: unknown step $step" >&2; usage; }

# abs_tool NAME: NAME as an absolute path (a step cds, and Setup gets
# the tools too). A bare name is looked up in PATH.
abs_tool() {
  case $1 in
    /*) echo "$1" ;;
    */*) echo "$PWD/$1" ;;
    *) command -v "$1" || echo "$1" ;;
  esac
}

# init: checks BOOT_DIR, GHC and GHC_PKG, finds the source dir. Sets B,
# S, done_line, ghc_ver and ipid. Every step starts with it, and so does
# the parent (its ghc and ghc-pkg calls go into the keys).
init() {
  # Cabal adds the environment's CFLAGS and CXXFLAGS to configure's, an
  # outer CC or LDFLAGS would leak in too, and configure runs $CPP.
  # GHCRTS would change GHC's own RTS. Gone for every call, here and in
  # the re-exec.
  unset CFLAGS CXXFLAGS CPPFLAGS CPP LDFLAGS LIBS CC CXX CONFIG_SITE GHCRTS
  check_path BOOT_DIR "$BOOT_DIR"
  B=$BOOT_DIR
  [ -z "${GHC_PACKAGE_PATH+x}" ] || die "unset GHC_PACKAGE_PATH first (Cabal refuses it)"
  GHC=$(abs_tool "$GHC")
  GHC_PKG=$(abs_tool "$GHC_PKG")
  # The compiler must be 9.14.1, and ghc-pkg the same version.
  ghc_ver=$("$GHC" --numeric-version 2>/dev/null) || die "cannot run $GHC"
  [ "$ghc_ver" = 9.14.1 ] || die "need GHC 9.14.1, $GHC is $ghc_ver"
  pkg_ver=$("$GHC_PKG" --version 2>/dev/null) || die "cannot run $GHC_PKG"
  case $pkg_ver in
    *" version $ghc_ver") ;;
    *) die "$GHC_PKG is not GHC $ghc_ver's ghc-pkg: $pkg_ver (set GHC_PKG)" ;;
  esac
  # The source dir, from the boot-source stamp.
  [ -f "$B/src/.done" ] || die "no $B/src/.done: run boot-source first"
  done_line=$(cat "$B/src/.done")
  case $done_line in
    "tree "*) S=${done_line#tree }; check_path "the tree in $B/src/.done" "$S" ;;
    *) S=$B/src/ghc-9.14.1 ;;
  esac
  [ -d "$S" ] || die "source dir missing: $S"
  # The installed ghc-internal id. The boot build uses it too (D173).
  ipid=$("$GHC_PKG" --global field ghc-internal id --simple-output 2>/dev/null) || ipid=none
  # Only x86_64-linux is tested (D173): warn, don't refuse.
  if [ $run_mode = 0 ] && { [ "$(uname -m)" != x86_64 ] || [ "$(uname -s)" != Linux ]; }; then
    echo "boot-export: warning: only x86_64-linux is tested, this is $(uname -m)-$(uname -s)" >&2
  fi
}

# check_ipid: ghc-internal's id must be one line, 9.1401.0 (9.14.1).
check_ipid() {
  case $ipid in
    *'
'*) die "more than one ghc-internal in the global DB: $ipid" ;;
    ghc-internal-9.1401.0-*) ;;
    *) die "unexpected ghc-internal id: $ipid" ;;
  esac
}

# check_plugin: the plugin .so and BOOT_JOBS, for the package steps
# only (genprim and configure don't need the plugin). The path goes into
# the -fplugin-library string, so the same rule as BOOT_DIR.
check_plugin() {
  check_path VHC_PLUGIN "$PLUGIN"
  [ -s "$PLUGIN" ] || die "no plugin $PLUGIN: run make plugin"
  case $BOOT_JOBS in
    ''|*[!0-9]*) die "BOOT_JOBS must be a positive integer: $BOOT_JOBS" ;;
  esac
  [ "$BOOT_JOBS" -gt 0 ] || die "BOOT_JOBS must be a positive integer: $BOOT_JOBS"
}

# find_gdb: sets GDB, the global package DB dir, and checks it has the
# rts conf (the name is fixed by 9.14.1).
find_gdb() {
  GDB=$("$GHC" --print-global-package-db) || die "cannot run $GHC --print-global-package-db"
  [ -s "$GDB/rts-1.0.3.conf" ] || die "no rts-1.0.3.conf in $GDB"
}

# stamp_key EXTRA...: what a stamp must match, as a sha256. The parts:
# source id, GHC version, ghc-internal unit id, this script and
# boot-lib.sh, and the extra args (later steps pass earlier stamps and
# the plugin .so sha).
stamp_key() {
  {
    echo "$done_line"
    echo "$ghc_ver"
    echo "$ipid"
    sha256sum < "$here/boot-export.sh"
    sha256sum < "$here/boot-lib.sh"
    for e in "$@"; do
      echo "$e"
    done
  } | sha256sum | cut -d ' ' -f 1
}

# must CMD...: runs it, and ends the step (the subshell) on failure.
must() {
  "$@" || { echo "failed: $*"; exit 1; }
}

# ipkg ARGS...: ghc-pkg on db/ alone. db/ is the global DB here, so the
# real global DB (it has a ghc-internal with the same id) is not read.
ipkg() {
  "$GHC_PKG" --global-package-db="$B/db" --no-user-package-db "$@"
}

# genprim: after THC's generatePrimitiveWrappers (THC/Driver/Wired.hs,
# lines 719-732), plus Hadrian's Prim.hs
# (Settings/Builders/GenPrimopCode.hs:7-8).
outputs_genprim() {
  echo "$B/gen/genprimopcode/genprimopcode"
  echo "$B/gen/primops.txt"
  echo "$B/gen/PrimopWrappers.hs"
  echo "$B/gen/Prim.hs"
}
step_genprim() {
  g=$B/gen
  rm -rf "$g"
  must mkdir -p "$g/genprimopcode/src" "$g/genprimopcode/obj"
  # The release has Lexer.hs and Parser.hs: no alex or happy.
  must cp "$S"/utils/genprimopcode/*.hs "$g/genprimopcode/src/"
  must "$GHC" -package-env - --make -O0 -i"$g/genprimopcode/src" \
    -outputdir "$g/genprimopcode/obj" "$g/genprimopcode/src/Main.hs" \
    -o "$g/genprimopcode/genprimopcode"
  # Preprocess primops.txt.pp. The output dir is ours, not the tree's.
  must cp "$S/compiler/GHC/Builtin/primops.txt.pp" "$g/primops.txt.pp"
  must "$GHC" -package-env - -E -cpp -optP-P -x hs \
    "$g/primops.txt.pp" -o "$g/primops.txt.raw"
  # Drop the LINE pragmas.
  grep -v '^{-# LINE ' "$g/primops.txt.raw" > "$g/primops.txt" || true
  must test -s "$g/primops.txt"
  must "$g/genprimopcode/genprimopcode" --make-haskell-wrappers \
    < "$g/primops.txt" > "$g/PrimopWrappers.hs"
  must "$g/genprimopcode/genprimopcode" --make-haskell-source \
    < "$g/primops.txt" > "$g/Prim.hs"
}

# write_cabal IN OUT: writes the .cabal from .cabal.in, with THC's
# substitutions (THC/Driver/Wired.hs:551-553). No @Name@ may be left.
# Autoconf names are capitalised. Lower case @x@ (Haddock @base@) and
# the e-mail stay.
write_cabal() {
  sed -e 's/@ProjectVersionForLib@/9.1401/g' \
    -e 's/@ProjectVersionMunged@/9.14.1/g' \
    -e 's/@ProjectVersion@/9.14.1/g' \
    -e 's/@SourceRoot@/./g' \
    -e 's/@Suffix@//g' "$1" > "$2" || { echo "failed: sed on $1"; exit 1; }
  if grep -nE '@[A-Z][A-Za-z0-9_]*@' "$2"; then
    echo "failed: $2 still has the @Name@ above"
    exit 1
  fi
}

# ghc-internal-configure: after THC (THC/Driver/Wired.hs:540-600), but
# with our own package DB (D173). Cabal runs ./configure from
# dist/ghc-internal/build, so configure's outputs (config.log,
# ghc-internal.buildinfo, include/*.h) land there, not in pkg/.
# They are this machine's: they follow its libc and kernel headers
# (EFTYPE is 134 here, -1 in the installed GHC). The stamp does not
# cover those headers, only gcc's version.
outputs_ghc_internal_configure() {
  p=$B/pkg/ghc-internal
  d=$B/dist/ghc-internal
  echo "$B/setup/ghc-internal/Setup"
  echo "$p/ghc-internal.cabal"
  echo "$p/cbits/fs.c"
  echo "$p/include/fs.h"
  echo "$p/src/GHC/Internal/PrimopWrappers.hs"
  echo "$p/src/GHC/Internal/Prim.hs"
  echo "$B/db/rts-1.0.3.conf"
  echo "$B/db/package.cache"
  echo "$d/setup-config"
  echo "$d/build/config.log"
  echo "$d/build/ghc-internal.buildinfo"
  echo "$d/build/include/HsBaseConfig.h"
  echo "$d/build/include/EventConfig.h"
}
step_ghc_internal_configure() {
  p=$B/pkg/ghc-internal
  d=$B/dist/ghc-internal
  su=$B/setup/ghc-internal
  # db/ starts again too: all that is registered later depends on this.
  # This removes later steps' work (dist/ghc-internal, db/), so they
  # must key on this step's stamp, which changes on every run.
  must rm -rf "$p" "$d" "$su" "$B/db"
  must mkdir -p "$B/pkg"
  must cp -R "$S/libraries/ghc-internal" "$p"
  # The source tree may be read only.
  must chmod -R u+w "$p"
  write_cabal "$p/ghc-internal.cabal.in" "$p/ghc-internal.cabal"
  # Same check as THC (Wired.hs:557): the version is the installed one.
  v=$(sed -n 's/^version:[[:space:]]*//p' "$p/ghc-internal.cabal")
  iv=$("$GHC_PKG" --global field ghc-internal version --simple-output)
  [ "$v" = "$iv" ] || { echo "failed: .cabal version $v, installed $iv"; exit 1; }
  # GHC's top-level configure copies these in (Wired.hs:560-564).
  must cp "$S/utils/fs/fs.c" "$p/cbits/fs.c"
  must cp "$S/utils/fs/fs.h" "$p/include/fs.h"
  # The two autogen-modules, from genprim.
  must cp "$B/gen/PrimopWrappers.hs" "$B/gen/Prim.hs" "$p/src/GHC/Internal/"
  # ghc-internal's own Setup.hs (autoconfUserHooks), against the
  # global DB's Cabal. base and ghc-prim get a defaultMain one.
  must mkdir -p "$su/obj"
  must "$GHC" -package-env - --make -package Cabal -outputdir "$su/obj" \
    "$p/Setup.hs" -o "$su/Setup"
  # Our DB: rts only, from the global DB, with ${pkgroot} made absolute
  # (it would point at BOOT_DIR otherwise).
  find_gdb
  must "$GHC_PKG" init "$B/db"
  sed "s|\${pkgroot}|$(dirname "$GDB")|g" "$GDB/rts-1.0.3.conf" \
    > "$B/db/rts-1.0.3.conf" || { echo "failed: rts conf"; exit 1; }
  if grep -q pkgroot "$B/db/rts-1.0.3.conf"; then
    echo "failed: pkgroot left in $B/db/rts-1.0.3.conf"
    exit 1
  fi
  must "$GHC_PKG" --package-db="$B/db" recache
  l=$(ipkg list --simple-output)
  [ "$l" = rts-1.0.3 ] || { echo "failed: $B/db has: $l"; exit 1; }
  # BOOT_DIR has no space (init), so the CPPFLAGS word is safe.
  # configure includes "include/md5.h" from the build dir: it needs -I
  # the package (THC's -I../../source).
  cd "$p" || exit 1
  must "$su/Setup" configure --builddir="$d" \
    --with-compiler="$GHC" --with-hc-pkg="$GHC_PKG" \
    --package-db=clear --package-db="$B/db" --ipid="$ipid" \
    -f bignum-native --enable-optimization=2 \
    --disable-shared --disable-library-profiling --disable-library-for-ghci \
    --configure-option=CPPFLAGS=-I"$p"
  # Cabal took our unit id (D173; THC checks the same, Wired.hs:592-597).
  grep -q -F "$ipid" "$d/setup-config" \
    || { echo "failed: $d/setup-config does not name $ipid"; exit 1; }
}

# pkg_id NAME: NAME's id in the global DB (ghc-pkg field NAME id). It
# must be one line, NAME-VERSION-HASH. base and ghc-prim keep it: their
# names in the boot Core are then the ones user Core uses (D173).
pkg_id() {
  i=$("$GHC_PKG" --global field "$1" id --simple-output 2>/dev/null) \
    || die "no $1 in the global DB"
  case $i in
    *'
'*) die "more than one $1 in the global DB: $i" ;;
    "$1"-[0-9]*) echo "$i" ;;
    *) die "unexpected $1 id: $i" ;;
  esac
}

# mods NAME: NAME's registered modules in db/ (exposed and hidden), one
# per line, sorted. A re-export shows in exposed-modules as
# "A from UNIT:B," (all of ghc-prim's are): it is not NAME's, so it goes.
mods() {
  ex=$(ipkg field "$1" exposed-modules --simple-output) \
    || { echo "failed: ghc-pkg field $1 exposed-modules"; exit 1; }
  hi=$(ipkg field "$1" hidden-modules --simple-output) \
    || { echo "failed: ghc-pkg field $1 hidden-modules"; exit 1; }
  printf '%s\n%s\n' "$ex" "$hi" | tr ',\n\t' '   ' \
    | awk '{ for (i = 1; i <= NF; i++) if ($(i + 1) == "from") i += 2; else print $i }' \
    | LC_ALL=C sort
}

# build_pkg NAME: the part all three packages share. Setup build with
# the plugin, register, then the module set check (D173). The caller
# sets p (package dir), d (builddir), su (Setup dir), out (store dir),
# pid (unit id), obj (an object under d/build that must be new) and
# excl (a registered module with no file, or empty). It has run
# configure, and db/ has no entry for NAME. vhc-modules (the expected
# modules, written last) says the step finished.
build_pkg() {
  name=$1
  # An empty store, so no stale file stays. The plugin makes the dir.
  must rm -rf "$out" "$d/vhc-modules" "$d/vhc-modules.tmp" "$d/vhc-register.conf"
  must mkdir -p "$B/core"
  # The plugin flags go to build, not configure: setup-config doesn't
  # keep them. Cabal passes each --ghc-option as one argument.
  # dist/ may hold an earlier build's objects: the marker (this second,
  # so older than all that follows) shows they are new.
  must touch -t "$(date +%Y%m%d%H%M.%S)" "$d/vhc-build.marker"
  cd "$p" || exit 1
  t=$(date +%s)
  must "$su/Setup" build --builddir="$d" -j"$BOOT_JOBS" \
    "--ghc-option=-fplugin-library=$PLUGIN;vhc-export;VHC.Export.Plugin;[\"$B/core\",\"externals\",\"keep-going\"]" \
    --ghc-option=-fplugin-trustworthy
  echo "setup build: $(($(date +%s) - t)) s"
  # The real backend ran (D114).
  for f in "$d/build/$obj" "$d/build/libHS$pid.a"; do
    must test -s "$f"
    [ -n "$(find "$f" -newer "$d/vhc-build.marker")" ] \
      || { echo "failed: $f is not newer than this build's start"; exit 1; }
  done
  # Setup register refuses a DB stack without the global DB, so it only
  # writes the conf, and ghc-pkg registers it in db/ (D173).
  must "$su/Setup" register --builddir="$d" --inplace \
    --gen-pkg-config="$d/vhc-register.conf"
  must ipkg register "$d/vhc-register.conf"
  must ipkg check
  got=$(ipkg field "$name" id --simple-output) \
    || { echo "failed: ghc-pkg field $name id"; exit 1; }
  [ "$got" = "$pid" ] || { echo "failed: registered id is $got, want $pid"; exit 1; }
  # The module set: the registered modules but excl, one file each.
  # Compare names, not only counts.
  mods "$name" > "$d/vhc-modules.all"
  must test -d "$out"
  # excl is registered once, has no file, and is not expected.
  if [ -n "$excl" ]; then
    n=$(grep -c -x -F "$excl" "$d/vhc-modules.all")
    [ "$n" = 1 ] || { echo "failed: $excl is registered $n times, want 1"; exit 1; }
    for f in "$excl.vcore" "$excl.error"; do
      [ ! -e "$out/$f" ] || { echo "failed: $out/$f exists"; exit 1; }
    done
    grep -v -x -F "$excl" "$d/vhc-modules.all" > "$d/vhc-modules.tmp"
  else
    must cp "$d/vhc-modules.all" "$d/vhc-modules.tmp"
  fi
  must test -s "$d/vhc-modules.tmp"
  # Only .vcore and .error files (no .tmp left): ls | wc -l is the count.
  other=$(ls -A "$out" | grep -v -e '\.vcore$' -e '\.error$')
  [ -z "$other" ] || { echo "failed: other files in $out:"; echo "$other" | head -n 20; exit 1; }
  ls -A "$out" | sed -e 's/\.vcore$//' -e 's/\.error$//' | LC_ALL=C sort > "$d/vhc-modules.have"
  both=$(uniq -d "$d/vhc-modules.have")
  [ -z "$both" ] || { echo "failed: both .vcore and .error:"; echo "$both" | head -n 20; exit 1; }
  missing=$(LC_ALL=C comm -23 "$d/vhc-modules.tmp" "$d/vhc-modules.have")
  extra=$(LC_ALL=C comm -13 "$d/vhc-modules.tmp" "$d/vhc-modules.have")
  if [ -n "$missing$extra" ]; then
    [ -z "$missing" ] || { echo "failed: no .vcore or .error for:"; echo "$missing" | head -n 20; }
    [ -z "$extra" ] || { echo "failed: not a registered module:"; echo "$extra" | head -n 20; }
    exit 1
  fi
  v=$(ls -A "$out" | grep -c '\.vcore$')
  e=$(ls -A "$out" | grep -c '\.error$')
  echo "modules: $(wc -l < "$d/vhc-modules.tmp") (vcore $v, error $e)"
  echo "spec: $(cat "$out"/*.vcore 2>/dev/null | grep -c '^(spec ')"
  must rm -f "$d/vhc-modules.all" "$d/vhc-modules.have"
  must mv "$d/vhc-modules.tmp" "$d/vhc-modules"
}

# outputs_pkg: build_pkg's outputs (same variables). Each module needs
# its .error if it has one, else its .vcore.
outputs_pkg() {
  echo "$d/vhc-modules"
  echo "$B/db/$pid.conf"
  echo "$d/build/libHS$pid.a"
  echo "$d/build/$obj"
  if [ -f "$d/vhc-modules" ]; then
    while read -r m; do
      if [ -e "$out/$m.error" ]; then
        echo "$out/$m.error"
      else
        echo "$out/$m.vcore"
      fi
    done < "$d/vhc-modules"
  fi
}

# ghc-internal: Setup build with the plugin, register, module set check
# (D173). dist/ is cleared by configure. GHC.Internal.Prim has no file.
gi_vars() {
  p=$B/pkg/ghc-internal
  d=$B/dist/ghc-internal
  su=$B/setup/ghc-internal
  out=$B/core/ghc-internal
  pid=$ipid
  obj=GHC/Internal/Base.o
  excl=GHC.Internal.Prim
}
outputs_ghc_internal() {
  gi_vars
  outputs_pkg
}
step_ghc_internal() {
  gi_vars
  # db/ back to rts only, so register doesn't find an old entry. Later
  # steps' entries go too: they key on this step's stamp.
  for f in "$B"/db/*.conf; do
    case $f in
      */rts-1.0.3.conf) ;;
      *) must rm -f "$f" ;;
    esac
  done
  must "$GHC_PKG" --package-db="$B/db" recache
  build_pkg ghc-internal
}

# ghc-prim and base: build-type Simple, no Setup.hs of their own. Same
# driver: copy, .cabal, setup/NAME (a defaultMain Setup), configure
# against db/ (ghc-internal, and for base ghc-prim, registered there),
# then build_pkg. The store dir is the full unit id (not wired, D173).
# simple_vars NAME: build_pkg's variables. obj is a module of NAME.
simple_vars() {
  p=$B/pkg/$1
  d=$B/dist/$1
  su=$B/setup/$1
  pid=$(pkg_id "$1") || exit 1
  out=$B/core/$pid
  excl=
  case $1 in
    ghc-prim) obj=Dummy.o ;;
    base) obj=Prelude.o ;;
  esac
}
outputs_simple() {
  simple_vars "$1"
  echo "$su/Setup"
  echo "$p/$1.cabal"
  echo "$d/setup-config"
  outputs_pkg
}
outputs_ghc_prim() { outputs_simple ghc-prim; }
outputs_base() { outputs_simple base; }
step_simple() {
  name=$1
  simple_vars "$name"
  # Our db/ entry goes, so register doesn't find it. base's goes too
  # when ghc-prim runs (base depends on it and keys on its stamp).
  case $name in
    ghc-prim) later="ghc-prim base" ;;
    *) later=$name ;;
  esac
  for n in $later; do
    for f in "$B"/db/"$n"-[0-9]*.conf; do
      [ ! -e "$f" ] || must rm -f "$f"
    done
  done
  must "$GHC_PKG" --package-db="$B/db" recache
  must rm -rf "$p" "$d"
  must mkdir -p "$B/pkg"
  must cp -R "$S/libraries/$name" "$p"
  # The source tree may be read only.
  must chmod -R u+w "$p"
  # base has a .cabal.in (only @ProjectVersionForLib@), ghc-prim a
  # .cabal as it is.
  if [ -f "$p/$name.cabal.in" ]; then
    write_cabal "$p/$name.cabal.in" "$p/$name.cabal"
  fi
  must test -s "$p/$name.cabal"
  # The version is the installed one (as for ghc-internal).
  v=$(sed -n 's/^version:[[:space:]]*//p' "$p/$name.cabal")
  iv=$("$GHC_PKG" --global field "$name" version --simple-output)
  [ "$v" = "$iv" ] || { echo "failed: .cabal version $v, installed $iv"; exit 1; }
  # A defaultMain Setup, against the global DB's Cabal. Each package has
  # its own (a few seconds), so neither needs the other's.
  must rm -rf "$su"
  must mkdir -p "$su/obj"
  printf 'import Distribution.Simple\nmain = defaultMain\n' > "$su/Setup.hs" \
    || { echo "failed: write $su/Setup.hs"; exit 1; }
  must "$GHC" -package-env - --make -package Cabal -outputdir "$su/obj" \
    "$su/Setup.hs" -o "$su/Setup"
  # As ghc-internal's, without the bignum flag and CPPFLAGS.
  cd "$p" || exit 1
  must "$su/Setup" configure --builddir="$d" \
    --with-compiler="$GHC" --with-hc-pkg="$GHC_PKG" \
    --package-db=clear --package-db="$B/db" --ipid="$pid" \
    --enable-optimization=2 \
    --disable-shared --disable-library-profiling --disable-library-for-ghci
  grep -q -F "$pid" "$d/setup-config" \
    || { echo "failed: $d/setup-config does not name $pid"; exit 1; }
  build_pkg "$name"
}
step_ghc_prim() { step_simple ghc-prim; }
step_base() { step_simple base; }

# stale_why NAME FN KEY: why the step is not up to date (a missing or
# empty output, no stamp, another key), or nothing when it is.
stale_why() {
  for o in $("outputs_$2"); do
    [ -s "$o" ] || { echo "no output $o"; return 0; }
  done
  if [ ! -f "$B/stamps/$1" ]; then
    echo "no stamp $B/stamps/$1"
  elif [ "$(head -n 1 "$B/stamps/$1")" != "$3" ]; then
    echo "an input changed (the stamp has another key)"
  fi
}

# run_step NAME EXTRA...: runs the step unless its stamp is current and
# the outputs exist. Logs to logs/NAME.log, time to logs/NAME.time. The
# stamp is written only on success. A failed run removes the stamp and
# the old .time. In verify mode it runs nothing: a step that is not up
# to date is an error.
run_step() {
  name=$1
  fn=$(printf %s "$name" | tr - _)
  shift
  key=$(stamp_key "$@")
  why=$(stale_why "$name" "$fn" "$key")
  if [ -z "$why" ]; then
    [ $verify = 1 ] || echo "$name: up to date"
    return 0
  fi
  if [ $verify = 1 ]; then
    echo "boot-export: verify: $name is not up to date: $why" >&2
    return 1
  fi
  rm -f "$B/stamps/$name" "$B/logs/$name.time"
  echo "$name: running (log $B/logs/$name.log, host $(uname -m)-$(uname -s))"
  t0=$(date +%s)
  # The step body runs in a re-exec of this script, so /usr/bin/time can
  # wrap it, and its "exit 1" ends only the body.
  if [ -x /usr/bin/time ]; then
    /usr/bin/time -f "wall %e s, max rss %M KB" -o "$B/logs/$name.time" \
      sh "$0" --run "$name" > "$B/logs/$name.log" 2>&1
  else
    sh "$0" --run "$name" > "$B/logs/$name.log" 2>&1
  fi
  st=$?
  if [ $st -eq 0 ]; then
    [ -s "$B/logs/$name.time" ] || echo "wall $(($(date +%s) - t0)) s" > "$B/logs/$name.time"
    printf '%s\nrun %s %s\n' "$key" "$(date +%s)" "$$" > "$B/stamps/$name"
    echo "$name: done"
  else
    rm -f "$B/logs/$name.time"
    echo "$name: FAILED, see $B/logs/$name.log" >&2
    tail -n 20 "$B/logs/$name.log" >&2
    return 1
  fi
}

# configure_ghc_internal: genprim, then ghc-internal-configure (each
# up to date or run). Used by both ghc-internal steps.
configure_ghc_internal() {
  check_ipid
  find_gdb
  cabal_id=$("$GHC_PKG" --global field Cabal id --simple-output 2>/dev/null) || cabal_id=none
  # The C compiler configure uses is GHC's, not PATH's gcc.
  cc=$("$GHC" --info | sed -n 's/^.*("C compiler command","\(.*\)")$/\1/p')
  [ -n "$cc" ] || die "no C compiler command in $GHC --info"
  run_step genprim || exit 1
  # The key adds: genprim's stamp, ghc --info (C compiler and its
  # flags), the Cabal that Setup is built with, the rts conf, the C
  # compiler's version.
  run_step ghc-internal-configure "genprim $(cat "$B/stamps/genprim")" \
    "info $("$GHC" --info | sha256sum)" "cabal $cabal_id" \
    "rts $(sha256sum < "$GDB/rts-1.0.3.conf")" \
    "cc $cc $("$cc" -dumpfullversion 2>/dev/null)"
}

init
if [ $run_mode = 1 ]; then
  "step_$(printf %s "$step" | tr - _)"
  exit $?
fi
# verify writes nothing.
[ $verify = 1 ] || mkdir -p "$B/logs" "$B/stamps" || die "cannot create dirs in $B"

# build_ghc_internal: configure, then ghc-internal. The key adds
# configure's stamp (its run id changes on every run, and a run clears
# dist/ and db/) and the plugin's sha. Not in the key: BOOT_JOBS, the
# plugin's path.
build_ghc_internal() {
  configure_ghc_internal || exit 1
  run_step ghc-internal \
    "configure $(cat "$B/stamps/ghc-internal-configure")" \
    "plugin $plugin_sha"
}

# build_ghc_prim: ghc-internal, then ghc-prim. It keys on ghc-internal's
# stamp: that step resets db/ to rts, so ghc-prim must register again.
build_ghc_prim() {
  build_ghc_internal || exit 1
  run_step ghc-prim "ghc-internal $(cat "$B/stamps/ghc-internal")" \
    "plugin $plugin_sha" "id $(pkg_id ghc-prim)"
}

# build_base: ghc-prim, then base. It keys on both stamps (base depends
# on both packages, and each run clears base's db/ entry).
build_base() {
  build_ghc_prim || exit 1
  run_step base "ghc-internal $(cat "$B/stamps/ghc-internal")" \
    "ghc-prim $(cat "$B/stamps/ghc-prim")" \
    "plugin $plugin_sha" "id $(pkg_id base)"
}

# check_store: verify's file check. core/ has the three unit dirs and
# nothing else. Each has a .vcore or .error for every line of its
# dist/<pkg>/vhc-modules (sorted, written by build_pkg) and no other
# file. The step's outputs only say that the files exist.
check_store() {
  units=
  for n in ghc-internal ghc-prim base; do
    case $n in
      ghc-internal) gi_vars ;;
      *) simple_vars "$n" ;;
    esac
    units="$units ${out##*/}"
    [ -d "$out" ] || die "verify: no $out"
    [ -s "$d/vhc-modules" ] || die "verify: no $d/vhc-modules"
    other=$(ls -A "$out" | grep -v -e '\.vcore$' -e '\.error$')
    [ -z "$other" ] \
      || die "verify: other files in $out: $(printf '%s\n' "$other" | head -n 5)"
    # comm -3: a file with no module at the left, a module with no file
    # after a tab.
    diff=$(ls -A "$out" | sed -e 's/\.vcore$//' -e 's/\.error$//' | LC_ALL=C sort \
      | LC_ALL=C comm -3 - "$d/vhc-modules")
    if [ -n "$diff" ]; then
      echo "boot-export: verify: $out does not match $d/vhc-modules" \
        "(left: a file for no module, after a tab: a module with no file):" >&2
      printf '%s\n' "$diff" | head -n 20 >&2
      exit 1
    fi
  done
  [ -d "$B/core" ] || die "verify: no $B/core"
  # One entry per line, no globbing or splitting. The loop is a
  # subshell, so its exit 1 goes out through the pipe's status.
  ls -A "$B/core" | while IFS= read -r e; do
    case " $units " in
      *" $e "*) ;;
      *) die "verify: $B/core/$e is not one of the units:$units" ;;
    esac
  done || exit 1
}

case $step in
  genprim) run_step genprim ;;
  ghc-internal-configure) configure_ghc_internal ;;
  ghc-internal|ghc-prim|base|all|verify)
    check_plugin
    # The ids are checked before anything runs.
    if [ "$step" != ghc-internal ]; then
      pkg_id ghc-prim > /dev/null
      pkg_id base > /dev/null
    fi
    plugin_sha=$(sha256sum < "$PLUGIN" | cut -d ' ' -f 1)
    case $step in
      ghc-internal) build_ghc_internal ;;
      ghc-prim) build_ghc_prim ;;
      verify)
        check_store
        build_base || exit 1
        echo "boot-export: verify: ok, every step up to date, the store matches"
        ;;
      *) build_base ;;
    esac
    ;;
esac
