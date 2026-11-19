#!/bin/sh
# Plugin cost (S07.T03 number 2). Throwaway: not in the build, not in ci.
# Usage: run.sh SRC_BOOT_DIR SCRATCH
#   Builds ghc-internal and base with "Setup build -jN", with the two
#   plugin --ghc-options and without, ROUNDS times each, alternating the
#   order (round 1: with first, round 2: without first, ...).
#   SRC_BOOT_DIR: a finished BOOT_DIR (read only here).
#   SCRATCH: absolute, new or empty dir (not under build/). We write only
#   there. We copy pkg/NAME, setup/NAME and db/ as db-NAME (with the
#   packages before NAME, without NAME and the later ones), and run
#   Setup configure again with --builddir in SCRATCH, as
#   tools/boot-export.sh does. We do NOT copy
#   dist/NAME/setup-config: it keeps SRC's absolute builddir, so Setup
#   build wrote into SRC (seen in the first try). Each round removes
#   dist/NAME/build and puts back the configure outputs (ghc-internal
#   needs config.log, the .buildinfo and include/: Setup build reads
#   them).
#   Setup is the copied setup/NAME/Setup.
# Environment:
#   NAMES       packages to measure (default "ghc-internal base")
#   ROUNDS      rounds per mode (default 3)
#   BOOT_JOBS   Setup build -j (default 8)
#   VHC_PLUGIN  the plugin .so (default build/plugin/libvhc-export.so)
#   GHC, GHC_PKG  as for boot-export (default: ghc, the one next to it)
# stdout: a TSV summary. Tags in the first column:
#   H  header (host, date, ...)
#   R  one run: name mode round wall_s user_s sys_s cpu_s rss_kb vcore_files
#   M  medians: name mode n wall_s cpu_s rss_kb
#   D  with/without ratio of the medians: name wall_ratio cpu_ratio
#   W  warning
# Raw rows and build logs stay in SCRATCH. Numbers are sandbox numbers,
# good for before/after only (D117).
# Libraries of the already built packages are read from SRC (the db confs
# name SRC/dist/*/build); nothing is written there. The last H row counts
# the files in SRC newer than the start (must be 0).
set -u

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(dirname "$(dirname "$here")")
[ $# -eq 2 ] || { echo "usage: run.sh SRC_BOOT_DIR SCRATCH" >&2; exit 2; }
SRC=$1
SCRATCH=$2
NAMES=${NAMES:-"ghc-internal base"}
ROUNDS=${ROUNDS:-3}
JOBS=${BOOT_JOBS:-8}
PLUGIN=${VHC_PLUGIN:-$root/build/plugin/libvhc-export.so}

die() { echo "run.sh: $*" >&2; exit 1; }

case $SRC in /*) ;; *) die "SRC_BOOT_DIR must be absolute" ;; esac
case $SCRATCH in /*) ;; *) die "SCRATCH must be absolute" ;; esac
# SCRATCH and PLUGIN go into the plugin option string.
case $SCRATCH$PLUGIN in
  *[\ \'\":\;\\]*) die "no space, quote, colon, semicolon or backslash in SCRATCH or the plugin path" ;;
esac
case $SCRATCH in
  */build/*|*/build) die "SCRATCH must not be under build/" ;;
esac
[ -s "$PLUGIN" ] || die "no plugin $PLUGIN"
[ -x /usr/bin/time ] || die "no /usr/bin/time"
[ -d "$SRC/db" ] || die "no $SRC/db"
mkdir -p "$SCRATCH" || die "cannot make $SCRATCH"
[ -z "$(ls -A "$SCRATCH")" ] || [ -f "$SCRATCH/run-rows.tsv" ] \
  || die "SCRATCH is not empty"
# Same env cleaning as tools/boot-export.sh.
unset CFLAGS CXXFLAGS CPPFLAGS CPP LDFLAGS LIBS CC CXX CONFIG_SITE GHCRTS
GHC_ENVIRONMENT=-
export GHC_ENVIRONMENT

cd "$SCRATCH" || exit 1
rm -rf pkg setup dist db db-* keep core logs run-rows.tsv
: > run-rows.tsv
mkdir -p pkg setup dist keep logs || exit 1
# What was in SRC before we started: to see if anything wrote there.
touch start.stamp
GHC=${GHC:-ghc}
GHC_PKG=${GHC_PKG:-$(sh -c ". '$root/tools/boot-lib.sh' && ghc_pkg_of '$GHC'")}
for n in $NAMES; do
  [ -d "$SRC/pkg/$n" ] && [ -x "$SRC/setup/$n/Setup" ] \
    || die "$SRC has no finished $n (pkg, setup)"
  # The unit id of the finished build (its conf in SRC/db).
  pid=$(ls "$SRC/db" | sed -n "s/^\($n-[0-9][0-9.]*-[0-9a-f]*\)\.conf$/\1/p")
  case $pid in ''|*[!-.0-9a-z]*) die "no single $n conf in $SRC/db: $pid" ;; esac
  # A db per package: the earlier packages stay, itself and the later
  # ones go (as in the boot export), so configure does not see them.
  cp -pR "$SRC/db" "db-$n" || die "copy db for $n"
  case $n in
    ghc-internal) later="ghc-internal ghc-prim base" ;;
    ghc-prim) later="ghc-prim base" ;;
    *) later=$n ;;
  esac
  for l in $later; do rm -f "db-$n/$l"-[0-9]*.conf; done
  "$GHC_PKG" --package-db="$SCRATCH/db-$n" recache || die "recache db-$n"
  cp -pR "$SRC/pkg/$n" pkg/ || die "copy pkg/$n"
  cp -pR "$SRC/setup/$n" setup/ || die "copy setup/$n"
  # The copied setup-config keeps the absolute builddir of SRC, and Setup
  # build writes there: no copy. Configure again, in SCRATCH, with the
  # args of tools/boot-export.sh (step_ghc_internal_configure and
  # step_simple).
  if [ "$n" = ghc-internal ]; then
    extra="-f bignum-native --configure-option=CPPFLAGS=-I$SCRATCH/pkg/$n"
  else
    extra=
  fi
  (
    cd "pkg/$n" || exit 1
    # shellcheck disable=SC2086
    "$SCRATCH/setup/$n/Setup" configure --builddir="$SCRATCH/dist/$n" \
      --with-compiler="$GHC" --with-hc-pkg="$GHC_PKG" \
      --package-db=clear --package-db="$SCRATCH/db-$n" --ipid="$pid" \
      $extra --enable-optimization=2 \
      --disable-shared --disable-library-profiling --disable-library-for-ghci
  ) > "logs/configure-$n.log" 2>&1 \
    || { tail -n 15 "logs/configure-$n.log" >&2; die "configure of $n failed"; }
  # The config must not point at SRC's build dir.
  if grep -q -F "$SRC/dist/$n" "dist/$n/setup-config"; then
    die "$n: setup-config names $SRC/dist/$n"
  fi
  # The configure outputs (ghc-internal: config.log, .buildinfo,
  # include/) stay; each round restores them.
  mkdir -p "keep/$n"
  cp -pR "dist/$n/build" "keep/$n/build" || die "keep $n"
done

{
  echo "H	sandbox, relative only (D117)"
  echo "H	date	$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "H	host	$(uname -m)-$(uname -s), $(nproc) cpus"
  echo "H	src	$SRC"
  echo "H	scratch	$SCRATCH"
  echo "H	plugin	$PLUGIN	$(sha256sum < "$PLUGIN" | cut -d ' ' -f 1)"
  echo "H	jobs	$JOBS	rounds	$ROUNDS	names	$NAMES"
  echo "H	free_mb	$(free -m | awk '/^Mem:/ { print "total " $2 " available " $7 }')"
}

# one NAME MODE ROUND: a clean Setup build, timed. Prints an R row.
one() {
  pn=$1 pm=$2 pr=$3
  # Objects gone, configure outputs back.
  rm -rf "dist/$pn/build" core
  mkdir -p "dist/$pn/build" || die "mkdir dist/$pn/build"
  cp -pR "keep/$pn/build/." "dist/$pn/build/" || die "restore keep/$pn"
  tf=logs/$pn-$pm-$pr.time
  lf=logs/$pn-$pm-$pr.log
  cd "pkg/$pn" || exit 1
  if [ "$pm" = with ]; then
    set -- "--ghc-option=-fplugin-library=$PLUGIN;vhc-export;VHC.Export.Plugin;[\"$SCRATCH/core\",\"externals\",\"keep-going\"]" \
      --ghc-option=-fplugin-trustworthy
  else
    set --
  fi
  /usr/bin/time -f '%e %U %S %M' -o "$SCRATCH/$tf" \
    "$SCRATCH/setup/$pn/Setup" build --builddir="$SCRATCH/dist/$pn" -j"$JOBS" "$@" \
    > "$SCRATCH/$lf" 2>&1
  st=$?
  cd "$SCRATCH" || exit 1
  if [ $st -ne 0 ]; then
    echo "run.sh: Setup build of $pn ($pm, round $pr) failed, status $st; see $SCRATCH/$lf" >&2
    tail -n 15 "$lf" >&2
    exit 1
  fi
  set -- "dist/$pn/build"/libHS*.a
  [ -f "$1" ] || die "$pn ($pm): no library built"
  nv=0
  [ ! -d core ] || nv=$(find core -name '*.vcore' | wc -l)
  if [ "$pm" = with ] && [ "$nv" -eq 0 ]; then die "$pn (with): no .vcore files"; fi
  # The time line is the last one (a failed run adds a first line).
  tail -n 1 "$tf" | awk -v n="$pn" -v m="$pm" -v r="$pr" -v v="$nv" \
    '{ printf "R\t%s\t%s\t%s\t%s\t%s\t%s\t%.2f\t%s\t%s\n", n, m, r, $1, $2, $3, $2 + $3, $4, v }'
}

r=1
while [ "$r" -le "$ROUNDS" ]; do
  if [ $((r % 2)) -eq 1 ]; then order="with without"; else order="without with"; fi
  for n in $NAMES; do
    for mode in $order; do
      one "$n" "$mode" "$r" || exit 1
    done
  done > "round-$r.tsv"
  cat "round-$r.tsv"
  cat "round-$r.tsv" >> run-rows.tsv
  r=$((r + 1))
done

# Medians. R columns: 1 R, 2 name, 3 mode, 4 round, 5 wall, 6 user,
# 7 sys, 8 cpu, 9 rss, 10 vcore.
awk -F '\t' -f "$here/median.awk" -f "$here/run-summary.awk" run-rows.tsv \
  || die "summary failed"

# Did a build write into SRC? Must be 0.
t=$(find "$SRC" -newer start.stamp | wc -l)
echo "H	src_files_newer_than_start	$t"
[ "$t" -eq 0 ] || die "SRC was written: $t files"
exit 0
