#!/bin/sh
# The default overlay export hook of tools/trunk-build.ss (D249,
# overlay/README.md). Exports one overlay module with the plugin
# against the boot store, as boot-export.sh's Setup build did.
#
# Usage:
#   overlay-export.sh OUTDIR UNIT NAME MODULE SRC [DEP-ID]...
#
# OUTDIR  where the plugin writes: OUTDIR/UNIT/MODULE.vcore
# UNIT    the store's unit (ghc-internal, base-4.22.0.0-2cc2)
# NAME    the package name (ghc-internal, base)
# MODULE  the module name (GHC.Internal.Foo)
# SRC     the overlay's .hs
# DEP-ID  the ids of the package's direct deps, from its conf
#
# Environment:
#   BOOT_DIR    the boot store (absolute): db/, dist/NAME/build (the
#               .hi of the other modules), pkg/NAME/include
#   VHC_PLUGIN  the plugin .so (absolute)
#   GHC         the 9.14.1 compiler (default ghc)
#
# GHC writes its .o and .hi into a temp dir under OUTDIR, never into
# the store. Flags: those of the store's export (-O2, Haskell2010,
# NoImplicitPrelude, -this-unit-id UNIT, the cabal macros), then one
# flag per line from SRC's dir/ghc-options, if there is one. Exit 0
# when the .vcore is there, 1 when GHC or the plugin fails, 2 on a
# usage error or when the script itself fails (a mkdir, cp or cd).
# A GHC status above 128 is passed on: a signal, or one of the GHC
# RTS's own exits (251-254); trunk-build says killed, exit 2 either way.
set -u
LC_ALL=C
export LC_ALL

prog=overlay-export.sh
usage_error() { echo "$prog: $1" >&2; exit 2; }

[ $# -ge 5 ] || usage_error "usage: $prog OUTDIR UNIT NAME MODULE SRC [DEP-ID]..."
outdir=$1 unit=$2 name=$3 module=$4 src=$5
shift 5

boot=${BOOT_DIR:-}
plugin=${VHC_PLUGIN:-}
ghc=${GHC:-ghc}
# The compile runs in a temp dir: paths must be absolute.
case $boot in /*) ;; *) usage_error "BOOT_DIR must be set and absolute: $boot";; esac
case $plugin in
  /*) ;;
  *) usage_error "VHC_PLUGIN must be set and absolute: $plugin";;
esac
# -fplugin-library splits at ;, and its options are JSON.
case $plugin in *\;*) usage_error "VHC_PLUGIN must not have ;: $plugin";; esac
case $ghc in
  */*) case $ghc in /*) ;; *) usage_error "GHC must be absolute or a name: $ghc";; esac;;
esac
[ -f "$src" ] || usage_error "no source: $src"
[ -s "$plugin" ] || usage_error "no plugin: $plugin"
build=$boot/dist/$name/build
[ -d "$build" ] || usage_error "no build dir: $build"
mkdir -p "$outdir" || exit 2
outdir=$(CDPATH= cd -- "$outdir" && pwd) || exit 2
case $outdir in
  *[\"\\\;]*) usage_error "OUTDIR must not have \", \\ or ;: $outdir";;
esac
# trunk-build wipes OUTDIR each run; still, no old file may pass the
# check below.
rm -f "$outdir/$unit/$module.vcore" || exit 2

tmp=$(mktemp -d "$outdir/.overlay-export.XXXXXX") || exit 2
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM

# The flags, in "$@": the deps first, then the rest.
for d in "$@"; do
  set -- "$@" -package-id "$d"
  shift
done
[ -d "$boot/pkg/$name/include" ] && set -- "$@" -I"$boot/pkg/$name/include"
[ -d "$build/include" ] && set -- "$@" -I"$build/include"
[ -f "$build/autogen/cabal_macros.h" ] &&
  set -- "$@" -optP-include "-optP$build/autogen/cabal_macros.h"
# ghc-internal's bignum flag (boot-export.sh's configure).
[ "$name" = ghc-internal ] && set -- "$@" -optP-DBIGNUM_NATIVE
opts=$(dirname "$src")/ghc-options
if [ -f "$opts" ]; then
  while IFS= read -r o || [ -n "$o" ]; do
    [ -n "$o" ] && set -- "$@" "$o"
  done < "$opts"
fi

# GHC puts the source path into the Core (call stacks, pattern match
# errors), and the store's is src/<path>.hs: compile a copy there.
rel=src/$(echo "$module" | tr . /).hs
mkdir -p "$tmp/$(dirname "$rel")" || exit 2
cp "$src" "$tmp/$rel" || exit 2
# A module with an hs-boot file checks it against the .hi-boot next
# to its -ohi.
hib=$build/${rel#src/}
hib=${hib%.hs}.hi-boot
if [ -f "$hib" ]; then
  cp "$hib" "$tmp/out.hi-boot" || exit 2
fi

# No user package env and no GHCRTS, as in boot-export.sh.
unset GHC_ENVIRONMENT GHCRTS
cd "$tmp" || exit 2
"$ghc" -package-env - -c -O2 -XHaskell2010 -XNoImplicitPrelude \
  -this-unit-id "$unit" -clear-package-db -package-db "$boot/db" \
  -hide-all-packages -i -i"$build" -i"$build/autogen" -I"$build" \
  -I"$build/autogen" -o "$tmp/out.o" -ohi "$tmp/out.hi" -stubdir "$tmp" \
  "-fplugin-library=$plugin;vhc-export;VHC.Export.Plugin;[\"$outdir\",\"externals\"]" \
  -fplugin-trustworthy "$@" "$rel" >&2
st=$?
# Above 128: a signal or a GHC RTS exit (251-254). Passed on as is.
if [ "$st" -gt 128 ]; then
  exit "$st"
elif [ "$st" != 0 ]; then
  exit 1
fi
[ -s "$outdir/$unit/$module.vcore" ] || {
  echo "$prog: GHC wrote no $outdir/$unit/$module.vcore" >&2
  exit 1
}
exit 0
