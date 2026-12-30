#!/bin/sh
# cabal build for the trunk (D251, docs/backend.md "trunk-cabal"):
# builds one executable of a cabal project with the plugin against the
# boot db, then compiles the exported Core with vhc-backend against
# TRUNK_OBJ and links it with vhc-link. So
#   trunk-cabal.sh tests/run/cabal/hello build/hello-work hello
# gives a runnable build/hello-work/hello.
#
# Usage: trunk-cabal.sh PROJECT-DIR WORK-DIR EXE-NAME [CABAL-ARG...]
#
# The CABAL-ARGs go to cabal build, before the target exe:EXE-NAME.
#
# Environment: as trunk-hc.sh (BOOT_DIR, TRUNK_OBJ, VHC_PLUGIN,
# VHC_OVERLAY_DIR, GHC, SCHEME, VHC_TRUNK_DB), and
#   GHC_PKG   GHC's ghc-pkg (default: the one next to GHC)
#   CABAL     cabal-install (default cabal)
#
# WORK-DIR holds all we write. It has the file .trunk-cabal: an
# existing WORK-DIR without it is exit 2, never wiped. On each run:
# 1. Wipe WORK-DIR's dist, vhc, hc, cabal, store and old EXE-NAME
#    (a failed run leaves no exe). cabal gets
#    CABAL_DIR=WORK-DIR/cabal (a config with no repository) and
#    --store-dir WORK-DIR/store: it never sees the user's cabal files.
# 2. Check the store: stamps and C libraries (tools/trunk-native.ss).
# 3. Write the shims WORK-DIR/hc/ghc and WORK-DIR/hc/ghc-pkg: GHC and
#    ghc-pkg with the boot db as the global db. cabal's own
#    --package-db flags can't build a library against it.
# 4. cabal build --offline, static, with -no-link and the plugin. GHC
#    never links: the boot libHS*.a may be gone. The .vcore files go
#    to WORK-DIR/vhc/core/<unit>/.
# 5. Find the root: the one .vcore that defines :Main.main.
# 6. vhc-backend compile of every .vcore into WORK-DIR/vhc/obj.
# 7. Build the C stubs vhc-backend wrote (WORK-DIR/vhc/obj/<unit>/
#    *.capi.c, if any) into WORK-DIR/vhc/lib/libvhc-main.so, then
#    vhc-link into WORK-DIR/EXE-NAME, with WORK-DIR/vhc/obj first,
#    then TRUNK_OBJ, and the --native libraries: the stub library
#    first. The exe needs WORK-DIR/vhc/lib and TRUNK_OBJ at run time.
#
# Limits: dependencies are the boot packages only (a Hackage package
# would not get the plugin); one exe per run; no c-sources or other C
# of the project's own (the generated stubs are fine, but they get no
# include-dirs or cc-options); no Template Haskell; no shared
# libraries. Each run builds all from scratch, and cabal's compile and
# link calls each export the exe's modules.
#
# stdout is cabal's. Our messages and those of the VHC tools go to
# stderr. Exit status: 0 done; 1 cabal failed or a vhc-backend diag; 2
# bad usage, a WORK-DIR that is not ours, a missing or stale store,
# OBJ or plugin, no root or more than one, a vhc-link failure, any
# other tool failure. A cabal status above 128 is passed on.
set -u

prog=trunk-cabal
die() { echo "$prog: $1" >&2; exit 2; }
usage() {
  echo "$prog: $1" >&2
  echo "usage: trunk-cabal.sh PROJECT-DIR WORK-DIR EXE-NAME [CABAL-ARG...]" >&2
  exit 2
}

# trunk-hc's GHC set to this script would run a VHC build inside
# trunk-hc's.
[ -z "${VHC_TRUNK_HC:-}" ] || die "run from trunk-hc: set GHC to the real GHC"

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd) || exit 2
root=$(dirname "$here")
. "$here/boot-lib.sh"
. "$here/trunk-lib.sh"

[ $# -ge 3 ] || usage "want PROJECT-DIR WORK-DIR EXE-NAME"
project=$1
work=$2
name=$3
shift 3
case $name in
  ''|.|..|-*|*[!A-Za-z0-9._-]*) usage "not an exe name: $name" ;;
  # WORK-DIR's own entries.
  cabal|dist|hc|store|vhc|.trunk-cabal) usage "EXE-NAME $name is taken in WORK-DIR" ;;
esac
[ -n "$work" ] || usage "empty WORK-DIR"
[ -d "$project" ] || die "no project dir: $project"
project=$(CDPATH= cd -- "$project" && pwd) || exit 2

trunk_env
unset GHC_ENVIRONMENT GHCRTS GHC_PACKAGE_PATH CABAL_CONFIG
cabal=$(command -v "${CABAL:-cabal}") || die "no cabal: ${CABAL:-cabal}"
# GHC set to trunk-hc.sh would run a second VHC build inside cabal's.
# With VHC_TRUNK_HC set, trunk-hc stops with a "trunk-hc:" message:
# try it before the version check, which would only say "not 9.14.1".
case $(VHC_TRUNK_HC=1 "$trunk_ghc" --numeric-version 2>&1) in
  *trunk-hc:*) die "GHC $trunk_ghc runs trunk-hc: set GHC to the real GHC" ;;
esac
VHC_TRUNK_HC=1
export VHC_TRUNK_HC
trunk_store
case $trunk_db in
  /*) ;;
  *) die "VHC_TRUNK_DB must be absolute: $trunk_db" ;;
esac
ghc=$(command -v "$trunk_ghc") || die "no GHC: $trunk_ghc"
case $ghc in
  /*) ;;
  *) die "GHC is not a file: $trunk_ghc" ;;
esac
pkg=$(command -v "${GHC_PKG:-$(ghc_pkg_of "$ghc")}") || die "no ghc-pkg: set GHC_PKG"
case $pkg in
  /*) ;;
  *) die "ghc-pkg is not a file: $pkg (set GHC_PKG)" ;;
esac
case $("$pkg" --version 2>/dev/null) in
  *" 9.14.1") ;;
  *) die "$pkg is not GHC 9.14.1's ghc-pkg (set GHC_PKG)" ;;
esac
# The shims quote the paths with '.
case $ghc$pkg$trunk_db in
  *"'"*) die "a ' in the GHC, ghc-pkg or db path" ;;
esac

case $work in
  /*) ;;
  *) work=$PWD/$work ;;
esac
# The plugin's dir is JSON inside cabal's quotes, and a shim path is
# inside '.
case $work in
  *[\"\\\;\']*) die "WORK-DIR must not have \", \\, ; or ': $work" ;;
esac
# Wipe only a WORK-DIR that trunk-cabal made: it has our marker.
if [ -e "$work" ] || [ -L "$work" ]; then
  [ -d "$work" ] && [ -f "$work/.trunk-cabal" ] ||
    die "$work exists and is not ours (no .trunk-cabal in it): remove it or use another dir"
else
  mkdir -p "$work" && : > "$work/.trunk-cabal" || exit 2
fi
work=$(CDPATH= cd -- "$work" && pwd) || exit 2
rm -rf "$work/dist" "$work/vhc" "$work/hc" "$work/cabal" "$work/store" "$work/$name" \
  "$work/$name.tmp" || exit 2
mkdir -p "$work/dist" "$work/vhc/core" "$work/vhc/obj" "$work/vhc/work" "$work/hc" \
  "$work/cabal" "$work/store" || exit 2
echo "-- trunk-cabal: no repository, the boot packages only" > "$work/cabal/config" || exit 2
trunk_check "$work/vhc/work"

printf '%s\n' '#!/bin/sh' \
  "exec '$ghc' -clear-package-db -package-db '$trunk_db' \"\$@\"" > "$work/hc/ghc" &&
printf '%s\n' '#!/bin/sh' \
  "exec '$pkg' '--global-package-db=$trunk_db' \"\$@\"" > "$work/hc/ghc-pkg" &&
chmod +x "$work/hc/ghc" "$work/hc/ghc-pkg" || exit 2

# cabal splits --ghc-options at spaces, as sh words: inside "...", \"
# is a ".
popt="-fplugin-library=$trunk_plugin;vhc-export;VHC.Export.Plugin"
popt="$popt;[\\\"$work/vhc/core\\\",\\\"externals\\\"]"
(cd "$project" && CABAL_DIR=$work/cabal && export CABAL_DIR &&
  exec "$cabal" --store-dir="$work/store" build --offline --builddir="$work/dist" \
    --with-compiler="$work/hc/ghc" --with-hc-pkg="$work/hc/ghc-pkg" \
    --disable-shared --disable-executable-dynamic --disable-library-profiling \
    --disable-tests --disable-benchmarks \
    --ghc-options=-no-link --ghc-options=-fplugin-trustworthy \
    "--ghc-options=\"$popt\"" \
    "$@" "exe:$name")
st=$?
if [ $st -gt 128 ]; then
  exit $st
elif [ $st != 0 ]; then
  exit 1
fi

trunk_root "$work/vhc/core"
case $trunk_roots in
  0) die "no module defines :Main.main under $work/vhc/core" ;;
  1) ;;
  *) die "$trunk_roots modules define :Main.main under $work/vhc/core" ;;
esac
trunk_compile "$work/vhc/core" "$work/vhc/obj"
trunk_stubs "$work/vhc/obj" "$work/vhc/lib" "$work/vhc/work"
trunk_link "$work/vhc/obj" "$work/$name" "$trunk_main"
exit 0
