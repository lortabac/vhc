#!/bin/sh
# Builds the C libraries of the trunk (spec §5.5, D246). Linux only
# in M3.
#
# Usage:
#   native-lib.sh seed -o OUT.so
#   native-lib.sh lib --seed SEED.so [--pkg PKGDIR] [-I DIR]...
#                 [--rts-include DIR] -o OUT.so [--] [FILE.c]...
#   native-lib.sh sources --pkg PKGDIR
#
# seed: compiles the C seed vhc/runtime/c/vhcrts.c to OUT, which must
#   be named libvhcrts.so (it is the SONAME).
# lib: builds a package's libvhc-<unit>.so from PKGDIR/cbits/*.c (minus
#   the skip list below) and the FILE.c given (the unit's .capi.c
#   stubs). It links against SEED (DT_NEEDED, with a RUNPATH to SEED's
#   dir), since Chez's load-shared-object is RTLD_LOCAL.
#   Include dirs, in order: PKGDIR/include, each -I, then GHC's rts
#   include dir (--rts-include, else `${GHC_PKG:-ghc-pkg} field rts
#   include-dirs`). Each file also gets -fno-strict-aliasing and
#   -include ghcversion.h, as GHC compiles C.
# sources: prints the PKGDIR/cbits files that lib compiles, one per
#   line, in order (tools/trunk-build.ss uses it). Nothing when there
#   are none.
#
# OUT is replaced by a rename, and only when everything worked. Every
# run rebuilds everything. Quiet on success. Exit 1 when cc fails,
# 2 on a usage error.
set -u
LC_ALL=C
export LC_ALL

prog=native-lib.sh
cc=${CC:-cc}
nl='
'

usage() {
  echo "usage: $prog seed -o OUT.so" >&2
  echo "       $prog lib --seed SEED.so [--pkg PKGDIR] [-I DIR]..." >&2
  echo "           [--rts-include DIR] -o OUT.so [--] [FILE.c]..." >&2
  echo "       $prog sources --pkg PKGDIR" >&2
  exit 2
}

usage_error() { echo "$prog: $1" >&2; exit 2; }
fail() { echo "$prog: $1" >&2; exit 1; }

script_dir=$(CDPATH= cd -- "$(dirname "$0")" && pwd) || exit 1

# Where the seed is and how a package library links it. Keep it all
# here (D246): if the seed ever goes into ghc-internal's library, only
# this changes.
seed_src=$script_dir/../vhc/runtime/c/vhcrts.c
seed_name=libvhcrts.so
# Sets seed_arg and seed_rpath from $seed. The seed goes in by path,
# so DT_NEEDED is its SONAME. ld.so treats : and $ in a RUNPATH as
# special, and -Wl, splits at commas: such a dir is refused.
seed_link_setup() {
  seed_dir_abs=$(CDPATH= cd -- "$(dirname "$seed")" && pwd) || exit 1
  case $seed_dir_abs in
    *[,:\$]*) usage_error "the seed's dir must not have , : or \$: $seed_dir_abs";;
  esac
  seed_arg=$seed_dir_abs/$seed_name
  seed_rpath=-Wl,-rpath,$seed_dir_abs
}

# Skip list, by basename. GHC-specific; revisit for Hackage cbits (M5).
skipped() {
  case $1 in
    consUtils.c|Win32Utils.c|IOutils.c) return 0;;  # Windows
    DarwinUtils.c) return 0;;                        # macOS
    Stack_c.c) return 0;;      # GHC stack decoding: a non-goal (§11)
    RtsIface.c) return 0;;     # GHC's RTS->ghc-internal closure table (§5.5)
    gmp_wrappers.c) return 0;; # the gmp bignum backend is not used (D30)
  esac
  return 1
}

# Sets pkg_srcs to the sources of package dir $1, one per line: its
# cbits/*.c minus the skip list, in C order. C++ or assembly is a usage
# error.
pkg_sources() {
  pkg_srcs=
  [ -d "$1" ] || usage_error "no package dir: $1"
  [ -d "$1/cbits" ] || return 0
  for f in "$1"/cbits/*.cpp "$1"/cbits/*.cc "$1"/cbits/*.cxx \
           "$1"/cbits/*.C "$1"/cbits/*.S "$1"/cbits/*.s; do
    [ -e "$f" ] && usage_error "C++/assembly sources are not supported yet: $f"
  done
  for f in "$1"/cbits/*.c; do
    [ -e "$f" ] || continue
    skipped "$(basename "$f")" && continue
    case $f in *"$nl"*) usage_error "no newlines in file names: $f";; esac
    pkg_srcs=$pkg_srcs$f$nl
  done
}

# Checks OUT and sets out_dir. $1 is OUT.
check_out() {
  case $1 in
    *.so) ;;
    *) usage_error "OUT must end in .so: $1";;
  esac
  out_dir=$(dirname "$1")
  [ -d "$out_dir" ] || usage_error "no dir for OUT: $out_dir"
}

# A temp dir next to OUT (same filesystem, for the rename).
make_tmp() {
  tmp=$(mktemp -d "$out_dir/.native-lib.XXXXXX") || exit 1
  trap 'rm -rf "$tmp"' EXIT
  trap 'exit 1' HUP INT TERM
}

[ $# -ge 1 ] || usage
cmd=$1
shift

case $cmd in
  seed)
    out=
    while [ $# -gt 0 ]; do
      case $1 in
        -o) [ $# -ge 2 ] || usage; out=$2; shift 2;;
        *) usage;;
      esac
    done
    [ -n "$out" ] || usage
    [ "$(basename "$out")" = "$seed_name" ] ||
      usage_error "the seed must be named $seed_name: $out"
    check_out "$out"
    make_tmp
    # No -Werror: a new compiler's warning must not break a build.
    # tests/unit/native-lib.ss checks that there is none.
    "$cc" -shared -fPIC -O2 -Wall -Wextra -Wl,--no-undefined \
      "-Wl,-soname,$seed_name" -o "$tmp/out.so" "$seed_src" ||
      fail "cc failed on $seed_src"
    mv -f "$tmp/out.so" "$out" || exit 1
    exit 0
    ;;
  sources)
    [ $# = 2 ] && [ "$1" = --pkg ] || usage
    pkg_sources "$2"
    printf '%s' "$pkg_srcs"
    exit 0
    ;;
  lib) ;;
  *) usage;;
esac

# lib
seed=
pkg=
rts_inc=
out=
incs=   # -I dirs, one per line
srcs=   # sources, one per line
add_src() {
  case $1 in
    *"$nl"*) usage_error "no newlines in file names: $1";;
  esac
  srcs=$srcs$1$nl
}
while [ $# -gt 0 ]; do
  case $1 in
    --seed) [ $# -ge 2 ] || usage; seed=$2; shift 2;;
    --pkg) [ $# -ge 2 ] || usage; pkg=$2; shift 2;;
    --rts-include)
      [ $# -ge 2 ] || usage
      [ -d "$2" ] || usage_error "no rts include dir: $2"
      rts_inc=$2
      shift 2;;
    -I)
      [ $# -ge 2 ] || usage
      [ -d "$2" ] || usage_error "no include dir: $2"
      case $2 in *"$nl"*) usage_error "no newlines in dir names: $2";; esac
      incs=$incs$2$nl
      shift 2;;
    -o) [ $# -ge 2 ] || usage; out=$2; shift 2;;
    --) shift; for f in "$@"; do add_src "$f"; done; break;;
    -*) usage;;
    *) add_src "$1"; shift;;
  esac
done

[ -n "$out" ] || usage
[ -n "$seed" ] || usage_error "--seed is required"
[ "$(basename "$seed")" = "$seed_name" ] ||
  usage_error "the seed must be named $seed_name: $seed"
[ -f "$seed" ] || usage_error "no seed: $seed"
seed_link_setup
check_out "$out"

# The package's sources go first, in C order.
pkg_srcs=
if [ -n "$pkg" ]; then
  pkg_sources "$pkg"
fi
srcs=$pkg_srcs$srcs
[ -n "$srcs" ] || usage_error "no sources"

# No --rts-include: ask ghc-pkg. A failure there is not a usage error.
if [ -z "$rts_inc" ]; then
  rts_inc=$(${GHC_PKG:-ghc-pkg} field rts include-dirs --simple-output 2>/dev/null |
            head -n 1)
  [ -n "$rts_inc" ] || fail "no rts include dir (ghc-pkg failed; use --rts-include)"
  [ -d "$rts_inc" ] || fail "no rts include dir: $rts_inc"
fi

# The include flags, in "$@": the package, the -I dirs, the rts. set -f:
# the unquoted lists below must not be globbed.
set --
if [ -n "$pkg" ] && [ -d "$pkg/include" ]; then
  set -- "$@" -I "$pkg/include"
fi
old_ifs=$IFS
set -f
IFS=$nl
for d in $incs; do
  set -- "$@" -I "$d"
done
IFS=$old_ifs
set -- "$@" -I "$rts_inc" -include "$rts_inc/ghcversion.h"

make_tmp
n=0
IFS=$nl
for f in $srcs; do
  IFS=$old_ifs
  n=$((n + 1))
  "$cc" -fPIC -O2 -fno-strict-aliasing "$@" -c "$f" \
    -o "$tmp/$n-$(basename "$f" .c).o" ||
    fail "cc failed on $f"
done
IFS=$old_ifs
set +f

# The objects, then the seed. -lm: ghc-internal's extra-libraries.
# --enable-new-dtags: RUNPATH, not the old RPATH.
"$cc" -shared -Wl,--no-undefined "-Wl,-soname,$(basename "$out")" \
  -Wl,--enable-new-dtags \
  -o "$tmp/out.so" "$tmp"/*.o "$seed_arg" "$seed_rpath" -lm ||
  fail "link failed: $out"
mv -f "$tmp/out.so" "$out" || exit 1
