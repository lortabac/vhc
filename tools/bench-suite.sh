#!/bin/sh
# The benchmark suite's dispatcher (bench/README.md, spec §2.4).
# Usage: bench-suite.sh VERB GROUP [PROG...]
#   VERB   list fetch build run record step0 report lint
#   GROUP  a dir under bench/ (a, b, c, smoke); all: report only
#   PROG   programs of the group (default: all, in C name order). Each
#          arg is split on white space (make passes PROGS as one arg).
#          A name given twice is an error.
# Environment (make sets them all; defaults are the Makefile's):
#   BENCH_HC          the compiler (GHC, else ghc). A relative path
#                     with a / is taken from the repo root.
#   BENCH_HC_OPTS     its flags (-O1)
#   BENCH_BUILD_RUNS  timed builds per program (3)
#   BENCH_RUNS        timed runs per program (5)
#   BENCH_MODE        norm or slow; empty: each program's measured
#                     mode, the first line of its args (empty)
#   BENCH_TIMEOUT     seconds, cap on each build, run or gen.sh (900)
#   BENCH_OUT         TSV files (build/bench/out)
#   BENCH_CABAL_DIR   cabal's dir for cabal projects (build/bench/cabal).
#                     Made absolute. cabal gets it as CABAL_DIR, with
#                     CABAL_CONFIG unset.
#   BENCH_JOBS        N: each build is also timed with -jN; empty: not
#                     (empty)
#   BENCH_FETCH_TIMEOUT seconds, cap on each step of fetch (3600)
#   BENCH_OFFLINE     1: fetch refuses to run; else empty (empty)
#   BENCH_REF         report: a dir with reference group files (empty)
#   BENCH_RUN_PREFIX  see the README
#   CABAL             cabal-install, for cabal projects (cabal)
#   GHC               GHC's build (ghc): record and step0 refuse another
#                     BENCH_HC
#   BENCH_TIMEOUT_CMD the timeout command (timeout -k 10)
#   BENCH_ROOT        the dir that holds the groups (bench). For tests
#                     only. Not BENCH_DIR: bench-check uses that name.
#   BENCH_BUILD_DIR   where builds go (build/bench). For tests only.
#   YCHR_DIR          the YCHR clone, for fetch's import of git rows
#                     (bench-import-b.sh)
# A program dir with cabal.project is a cabal project (group B): its
# workload is the executable named like the program.
# A program dir with compile-only is only compiled (group c: all of
# them). The file's one line is the root source file. gen.sh, if there,
# makes all the sources in the build dir. check_shapes refuses a bad
# one (exit 2). build writes <prog>.build.tsv; run and record skip it.
# fetch, build, run, record and step0 set LC_ALL=C.UTF-8 and unset
# GHCRTS, for themselves and for the compiler and the programs.
# A group with no programs says so on stderr and exits 0.
# An imported group (a) is checked first by bench-import.sh check:
# missing, not imported or stale is exit 2 (not for report).
# Group b (fetch, build, run, record): check_b first, exit 2 if a pin
# is wrong (bench/README.md, "Group B"). fetch also gets the upstream
# tarballs and imports them.
# lint b [PROG...]: check_b's pins and the upstream.tsv rows only (no
# markers, no cabal, no network), then exit. For tests.
# step0: timing builds (-j1, -ddump-timings), BENCH_BUILD_RUNS rounds,
# in their own build root BENCH_BUILD_DIR/step0/<group>/<prog>. Writes
# I, TB, TL and TT rows to BENCH_OUT/step0/<group>/<prog>.tsv and
# BENCH_OUT/step0/<group>.tsv, never B rows or the normal files. TT:
# child tool times, from the wrappers in .wrap (tools/bench-wrap.sh).
# Then prints the phase table and writes BENCH_OUT/step0/<group>.phases.tsv
# (tools/bench-step0.awk, with the labels in tools/bench-phases.tsv).
# build, cabal shape: every cabal call gets --with-compiler=<build
# root>/.hc/ghc, a shim of the real compiler (tools/bench-hc.sh). The
# -j1 build logs each compiler call to $bd/hc.log: the B row's hc_s,
# cabal_s and probe_s (D190).
# Exit codes: 0 ok, 1 a program failed, 2 usage or setup error.
set -u
set -f # no globbing of PROGS; names have no glob characters

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(dirname "$here")
cd "$root" || exit 2

die() {
  echo "bench-suite: $*" >&2
  exit 2
}

[ $# -ge 2 ] || { echo "usage: bench-suite.sh VERB GROUP [PROG...]" >&2; exit 2; }
verb=$1
group=$2
shift 2
case $verb in
  list|fetch|build|run|record|step0|report|lint) ;;
  *) die "unknown verb: $verb" ;;
esac
# The wrappers' markers and logs (bench-hc.sh, bench-wrap.sh): never
# inherited.
unset VHC_HC_IN VHC_HC_LOG VHC_STEP0_IN VHC_STEP0_LOG
# fetch is the only step that uses the network.
if [ "$verb" = fetch ] && [ "${BENCH_OFFLINE-}" = 1 ]; then
  die "fetch: BENCH_OFFLINE=1: the coordinator runs bench-fetch"
fi

# check_name WHAT NAME: a group or program name.
check_name() {
  case $2 in
    ''|-*|*[!a-z0-9_-]*) die "bad $1 name: '$2'" ;;
  esac
}

if [ -z "$group" ]; then
  die "GROUP is needed (a, b, c or smoke; all for report)"
fi
check_name group "$group"
case $group in
  out|cabal|obj|results|nofib|import|step0) die "$group is not a group name" ;;
esac
[ "$group" != all ] || [ "$verb" = report ] || die "$verb: all is for report only"
[ "$verb" != lint ] || [ "$group" = b ] || die "lint: group b only"

BENCH_ROOT=${BENCH_ROOT:-bench}
BENCH_HC=${BENCH_HC:-${GHC:-ghc}}
BENCH_HC_OPTS=${BENCH_HC_OPTS--O1}
BENCH_BUILD_RUNS=${BENCH_BUILD_RUNS-3}
BENCH_RUNS=${BENCH_RUNS-5}
BENCH_MODE=${BENCH_MODE-}
BENCH_TIMEOUT=${BENCH_TIMEOUT-900}
BENCH_OUT=${BENCH_OUT-build/bench/out}
BENCH_CABAL_DIR=${BENCH_CABAL_DIR-$root/build/bench/cabal}
BENCH_JOBS=${BENCH_JOBS-}
BENCH_FETCH_TIMEOUT=${BENCH_FETCH_TIMEOUT-3600}
BENCH_OFFLINE=${BENCH_OFFLINE-}
BENCH_RUN_PREFIX=${BENCH_RUN_PREFIX-}
BENCH_BUILD_DIR=${BENCH_BUILD_DIR-build/bench}
BENCH_TIMEOUT_CMD=${BENCH_TIMEOUT_CMD:-timeout -k 10}
CABAL=${CABAL:-cabal}
GHC=${GHC:-ghc}

# abs DIR: DIR as an absolute path (relative ones are under $root).
abs() {
  case $1 in
    /*) printf '%s\n' "$1" ;;
    *) printf '%s\n' "$root/$1" ;;
  esac
}
BENCH_CABAL_DIR=$(abs "$BENCH_CABAL_DIR")

# from_root CMD: CMD, absolute if it is a relative path with a /.
from_root() {
  case $1 in
    /*) printf "%s\n" "$1" ;;
    */*) printf "%s\n" "$root/$1" ;;
    *) printf "%s\n" "$1" ;;
  esac
}
BENCH_HC=$(from_root "$BENCH_HC")
GHC=$(from_root "$GHC")
CABAL=$(from_root "$CABAL")

# check_num NAME VALUE: a positive integer, no leading zero.
check_num() {
  case $2 in
    ''|0*|*[!0-9]*) die "$1 must be a positive integer: '$2'" ;;
  esac
}
check_num BENCH_RUNS "$BENCH_RUNS"
check_num BENCH_BUILD_RUNS "$BENCH_BUILD_RUNS"
check_num BENCH_TIMEOUT "$BENCH_TIMEOUT"
check_num BENCH_FETCH_TIMEOUT "$BENCH_FETCH_TIMEOUT"
[ -z "$BENCH_JOBS" ] || check_num BENCH_JOBS "$BENCH_JOBS"
case $BENCH_OFFLINE in
  ''|1) ;;
  *) die "BENCH_OFFLINE must be 1 or empty: '$BENCH_OFFLINE'" ;;
esac
case $BENCH_MODE in
  ''|norm|slow) ;;
  *) die "BENCH_MODE must be norm, slow or empty: '$BENCH_MODE'" ;;
esac

# check_dir NAME VALUE: no space, quote, colon, semicolon or backslash.
check_dir() {
  case $2 in
    *[\ \'\":\;\\]*) die "$1 has a space, quote, colon, semicolon or backslash" ;;
  esac
}
check_dir BENCH_OUT "$BENCH_OUT"
check_dir BENCH_CABAL_DIR "$BENCH_CABAL_DIR"
check_dir BENCH_BUILD_DIR "$BENCH_BUILD_DIR"

# expected/ comes from GHC's build only. step0 times GHC's phases.
if [ "$verb" = record ]; then
  [ -z "$BENCH_RUN_PREFIX" ] ||
    die "record: BENCH_RUN_PREFIX must be empty (expected/ is GHC's output)"
fi
if [ "$verb" = record ] || [ "$verb" = step0 ]; then
  [ "$(command -v "$BENCH_HC")" = "$(command -v "$GHC")" ] ||
    die "$verb: BENCH_HC ($BENCH_HC) is not GHC ($GHC)"
fi

# check_prog NAME: a program name. dist, obj and run would clash with
# the files in its build dir.
check_prog() {
  check_name program "$1"
  case $1 in
    dist|obj|run) die "$1 is not a program name" ;;
  esac
}

# programs [PROG...]: prints the program names, one per line. It runs
# in a subshell, so the C locale (glob order) stays inside.
programs() {
  if [ $# -gt 0 ]; then
    seen=' '
    for p in "$@"; do
      check_prog "$p"
      case $seen in
        *" $p "*) die "$p: PROG given twice" ;;
      esac
      seen="$seen$p "
      [ -f "$BENCH_ROOT/$group/$p/SOURCE" ] || die "no program $group/$p"
      echo "$p"
    done
    return 0
  fi
  [ -d "$BENCH_ROOT/$group" ] || return 0
  LC_ALL=C
  export LC_ALL
  set +f
  for d in "$BENCH_ROOT/$group"/*/; do
    [ -d "$d" ] || continue
    d=${d%/}
    check_prog "${d##*/}"
    [ -f "$d/SOURCE" ] || die "$d: no SOURCE file"
    echo "${d##*/}"
  done
}

# report: Markdown tables from the group files (no program lookup: a
# group file is enough). GROUP=all: every group file that is there.
if [ "$verb" = report ]; then
  [ -z "$*" ] || die "report: PROGS is not used (the report is per group)"
  rout=$(abs "$BENCH_OUT")
  suffix=${BENCH_MODE:+.$BENCH_MODE}.tsv
  files=
  if [ "$group" = all ]; then
    # C locale: the glob sorts in name order.
    LC_ALL=C
    export LC_ALL
    set +f
    for f in "$rout"/*"$suffix"; do
      [ -f "$f" ] || continue
      n=${f##*/}
      n=${n%"$suffix"}
      case $n in
        *.*) continue ;; # a mode file
        ''|*[!a-z0-9_-]*|-*)
          echo "bench-report: skipping $f: not a group file name" >&2
          continue ;;
      esac
      files="$files $f"
    done
    set -f
    [ -n "$files" ] || die "report: no group file in $rout"
  else
    files=$rout/$group$suffix
    [ -f "$files" ] || die "report: no group file: $files"
  fi
  refopt=
  if [ -n "${BENCH_REF-}" ]; then
    check_dir BENCH_REF "$BENCH_REF"
    [ -d "$BENCH_REF" ] || die "report: BENCH_REF is not a dir: $BENCH_REF"
    refopt=$(abs "$BENCH_REF")
  fi
  LC_ALL=C.UTF-8
  export LC_ALL
  awk -v refdir="$refopt" -f "$here/bench-report.awk" $files
  exit $?
fi

# An imported group (bench/a) must be there and match bench/nofib/.
# Group b: check_b, below, for the given programs only.
if [ "$group" != b ]; then
  BENCH_ROOT=$BENCH_ROOT sh "$here/bench-import.sh" check "$group" || exit 2
fi

# $* splits every arg on white space (set -f: no globbing).
progs=$(programs $*) || exit 2
if [ -z "$progs" ]; then
  echo "bench-suite: no programs in $BENCH_ROOT/$group" >&2
  exit 0
fi

case $verb in
  list) printf '%s\n' $progs; exit 0 ;;
esac

# freeze_t FILE: T of the freeze's one line
# "index-state: hackage.haskell.org T" (cabal freeze's form), else empty.
freeze_t() {
  [ "$(grep -ci '^[[:space:]]*index-state[[:space:]]*:' "$1")" = 1 ] &&
    sed -n 's/^index-state: hackage\.haskell\.org \(....-..-..T..:..:..Z\)[[:space:]]*$/\1/p' "$1"
}

# epoch T: T in seconds, empty if date can't read it.
epoch() {
  [ -z "$1" ] || date -u -d "$1" +%s 2>/dev/null
}

# check_b: group b's pins, before any cabal call. Exit 2 on a problem.
# bench/b/index-state holds S. Each program's cabal.project has
# index-state: S, and its freeze the index-state T that cabal freeze
# wrote: cabal uses T (the freeze is read after cabal.project), so T
# must be at most S and less than a day before it (else the freeze is
# from another S). No cabal.project.local: it is read after the freeze.
# Then the upstream/ markers (not for fetch: it imports; lint: only
# the upstream.tsv rows).
check_b() {
  isf=$BENCH_ROOT/b/index-state
  pin_s=
  [ ! -f "$isf" ] || [ "$(wc -l < "$isf")" -ne 1 ] || pin_s=$(cat "$isf")
  case $pin_s in
    [0-9][0-9][0-9][0-9]-[01][0-9]-[0-3][0-9]T[0-2][0-9]:[0-5][0-9]:[0-5][0-9]Z) ;;
    *) pin_s= ;;
  esac
  se=$(epoch "$pin_s")
  [ -n "$se" ] || die "$isf: want one line YYYY-MM-DDTHH:MM:SSZ"
  for p in $progs; do
    d=$BENCH_ROOT/b/$p
    [ -f "$d/cabal.project" ] || die "$d: no cabal.project: group b programs are cabal projects"
    [ ! -e "$d/cabal.project.local" ] ||
      die "$d/cabal.project.local: not allowed in group b (it overrides the freeze):\
 put it in cabal.project"
    [ "$(grep -ci '^[[:space:]]*index-state[[:space:]]*:' "$d/cabal.project")" = 1 ] &&
      grep -qx "index-state:[[:space:]]*$pin_s[[:space:]]*" "$d/cabal.project" ||
      die "$d/cabal.project: want one line 'index-state: $pin_s' (from $isf)"
    f=$d/cabal.project.freeze
    [ -f "$f" ] || die "$f is missing: run cabal freeze (bench/b/README.md)"
    te=$(epoch "$(freeze_t "$f")")
    [ -n "$te" ] && [ "$te" -le "$se" ] && [ "$te" -gt $((se - 86400)) ] || {
      n=$(grep -ci '^[[:space:]]*index-state[[:space:]]*:' "$f")
      [ "$n" -le 1 ] || die "$f: $n index-state lines, want one: run cabal freeze again"
      l=$(grep -i '^[[:space:]]*index-state[[:space:]]*:' "$f")
      die "$f: index-state is '${l:-none}', want 'hackage.haskell.org T' with T at\
 most $pin_s and less than a day before it: run cabal freeze again"
    }
  done
  case $verb in
    fetch) ;;
    lint) BENCH_ROOT=$BENCH_ROOT sh "$here/bench-import-b.sh" lint $progs || exit 2 ;;
    *) BENCH_ROOT=$BENCH_ROOT sh "$here/bench-import.sh" check b $progs || exit 2 ;;
  esac
}
[ "$group" != b ] || check_b
[ "$verb" != lint ] || exit 0

# check_shapes: the compile-only dirs of $progs, exit 2 naming the
# file. The marker is one line, a file name (no /, no leading -) ending
# in .hs or .lhs. Not with cabal.project, args or expected/. Without
# gen.sh the root is there; with gen.sh no sources are (gen.sh makes
# them all). gen.sh needs the marker, and group c needs it.
check_shapes() {
  for p in $progs; do
    d=$BENCH_ROOT/$group/$p
    if [ ! -f "$d/compile-only" ]; then
      [ ! -e "$d/gen.sh" ] || die "$d/gen.sh: only for compile-only programs"
      [ "$group" != c ] ||
        die "$d: no compile-only marker: group c programs are compile only"
      continue
    fi
    for f in cabal.project args expected; do
      [ ! -e "$d/$f" ] || die "$d/$f: not allowed with compile-only"
    done
    [ "$(awk 'END { print NR }' "$d/compile-only")" = 1 ] &&
      sed -n 1p "$d/compile-only" |
        LC_ALL=C grep -Eqx '[A-Za-z0-9_][A-Za-z0-9_.-]*\.(hs|lhs)' ||
      die "$d/compile-only: want one line, the root file (like Top.hs)"
    r=$(sed -n 1p "$d/compile-only")
    if [ ! -f "$d/gen.sh" ]; then
      [ -f "$d/$r" ] || die "$d/compile-only: no $r in $d"
      continue
    fi
    set +f
    for f in "$d"/*.hs "$d"/*.lhs; do
      [ ! -e "$f" ] || die "$f: gen.sh makes all the sources, so none in $d"
    done
    set -f
  done
}
check_shapes

# b_pins: group b, $pdir's pins for the I rows: pin_s (check_b),
# pin_t (the freeze's T), pin_up (pkg-ver per hackage row,
# name@commit per git row) and pin_dg (the marker's digest: it also
# covers patches and FILES). Both - without upstream.tsv.
b_pins() {
  pin_t=$(freeze_t "$pdir/cabal.project.freeze")
  u=/dev/null
  pin_dg=-
  if [ -f "$pdir/upstream.tsv" ]; then
    u=$pdir/upstream.tsv
    pin_dg=$(sed -n 's/^digest //p' "$pdir/upstream/.import")
  fi
  pin_up=$(awk -F '\t' '$1 == "hackage" { printf "%s%s-%s", s, $2, $3; s = " " }
    $1 == "git" { printf "%s%s@%s", s, $4, $3; s = " " }
    END { if (s == "") printf "-" }' "$u")
}

# Setup for fetch, build, run, record and step0.
[ -x /usr/bin/time ] || die "no /usr/bin/time (install the time package)"
[ "$(LC_ALL=C.UTF-8 locale charmap 2>/dev/null)" = UTF-8 ] ||
  die "no C.UTF-8 locale"
LC_ALL=C.UTF-8
export LC_ALL
unset GHCRTS
hc=$(command -v "$BENCH_HC") || die "no compiler: $BENCH_HC"
# An hc shim (bench-hc.sh) as BENCH_HC: refused for every verb.
! grep -qF bench-hc.sh "$hc" 2>/dev/null || die "$verb: $hc is an hc wrapper"
hcv=$($BENCH_TIMEOUT_CMD 60 "$hc" --numeric-version 2>/dev/null) || hcv=unknown
groot=$(abs "$BENCH_ROOT")/$group
broot=$(abs "$BENCH_BUILD_DIR")/$group
out=$(abs "$BENCH_OUT")
tab=$(printf '\t')
stats="$here/bench-stats.awk"
# The CPUs this process may run on (Linux), and the machine's CPU count
# (not nproc: under taskset that is the pin set's size). unknown if we
# can't tell.
aff=$(sed -n 's/^Cpus_allowed_list:[[:space:]]*//p' /proc/self/status 2>/dev/null)
case $aff in
  ''|*[!0-9,-]*) aff=unknown ;;
esac
ncpu=$(nproc --all 2>/dev/null) || ncpu=$(getconf _NPROCESSORS_CONF 2>/dev/null)
case $ncpu in
  ''|*[!0-9]*) ncpu=unknown ;;
esac

# cabal never sees the caller's dir or config (as make plugin).
unset CABAL_CONFIG GHC_ENVIRONMENT
CABAL_DIR=$BENCH_CABAL_DIR
export CABAL_DIR
cabal=
updated=
# step0's dump flags, for the timed build only. Empty for build.
s0opts=
if [ "$verb" = fetch ] || [ "$verb" = build ] || [ "$verb" = step0 ]; then
  for p in $progs; do
    [ -f "$groot/$p/cabal.project" ] || continue
    cabal=$(command -v "$CABAL") || die "no cabal: $CABAL"
    cabalv=$($BENCH_TIMEOUT_CMD 60 "$cabal" --numeric-version 2>/dev/null) ||
      cabalv=unknown
    break
  done
fi

# hc_near T P: the first of cabal's guesses for tool T near compiler P
# that is a file: D/T-ghcSUF, D/TSUF, D/T. SUF is the [0-9.-] end of
# P's name; without one, only D/T. Fails if none.
hc_near() {
  d=${2%/*}
  n=${2##*/}
  suf=${n##*[!0-9.-]}
  if [ -n "$suf" ]; then
    for g in "$d/$1-ghc$suf" "$d/$1$suf"; do
      [ ! -f "$g" ] || { printf '%s\n' "$g"; return 0; }
    done
  fi
  [ -f "$d/$1" ] && printf '%s\n' "$d/$1"
}

# hc_guess T: tool T as cabal finds it near $hc (guessToolFromGhcPath):
# near $hc's canonical path first (if it differs), then near $hc, then
# on PATH. Fails if none.
hc_guess() {
  rp=$(readlink -f -- "$hc") || rp=$hc
  { [ "$rp" != "$hc" ] && hc_near "$1" "$rp"; } || hc_near "$1" "$hc" ||
    command -v "$1"
}

# hc_shim TOOL REAL FILE: writes the shim FILE for REAL. TOOL is ghc or
# pkg. Without VHC_HC_LOG, or inside a logged call, it just execs REAL.
# REAL can't be a shim: no loop.
hc_shim() {
  case $2 in
    *"'"*) die "build: a ' in $2" ;;
    /*) ;;
    *) die "build: $2 is not an absolute path" ;;
  esac
  ! grep -qF bench-hc.sh "$2" 2>/dev/null || die "build: $2 is an hc wrapper"
  printf '%s\n' '#!/bin/sh' \
    "[ -n \"\${VHC_HC_LOG-}\" ] && [ -z \"\${VHC_HC_IN-}\" ] || exec '$2' \"\$@\"" \
    "tool=$1 real='$2'" ". '$here/bench-hc.sh'" > "$3" && chmod +x "$3" ||
    die "cannot write $3"
}

# The hc shims (D190): build only, with a cabal program. cabal_run
# passes $hcw. The dir has ghc and ghc-pkg (timed shims) and links to
# hsc2hs, haddock, hpc and runghc: what cabal would find near $hc. cabal
# finds them next to the shim by the same rule. hcpkg: the real
# ghc-pkg, - if none.
hcw=$hc
hcpkg=-
if [ "$verb" = build ] && [ -n "$cabal" ]; then
  hcdir=$broot/.hc
  case $hc in
    "$hcdir"/*) die "build: $hc is an hc wrapper (in $hcdir)" ;;
  esac
  case $here$hcdir in *"'"*) die "build: a ' in $here or $hcdir" ;; esac
  rm -rf "$hcdir" && mkdir -p "$hcdir" || die "cannot make $hcdir"
  hc_shim ghc "$hc" "$hcdir/ghc"
  if p=$(hc_guess ghc-pkg); then
    hcpkg=$p
    hc_shim pkg "$p" "$hcdir/ghc-pkg"
  fi
  for t in hsc2hs haddock hpc runghc; do
    p=$(hc_guess $t) || continue
    case $p in
      /*) ln -s "$p" "$hcdir/$t" || die "cannot write $hcdir/$t" ;;
    esac
  done
  hcw=$hcdir/ghc
fi

# fail PROG REASON: says why the program failed; returns 1.
fail() {
  echo "$group/$1: FAIL ($2)" >&2
  return 1
}

# info KEY VALUE: an I row of the current program.
info() {
  printf 'I\t%s\t%s\t%s\t%s\n' "$group" "$prog" "$1" "$2"
}

# timed FILE CMD...: runs CMD under the timeout, times to FILE.
# /usr/bin/time is outside the timeout: else timeout's TERM kills time
# first, and timeout never sends KILL to a program that ignores TERM.
# Returns CMD's status.
timed() {
  tfile=$1
  shift
  /usr/bin/time -f '%e %U %S %M' -o "$tfile" $BENCH_TIMEOUT_CMD "$BENCH_TIMEOUT" "$@"
}

# timed_out STATUS FILE: did the command time out? 124: timeout sent
# TERM; 137: it had to send KILL too (then wall >= BENCH_TIMEOUT).
timed_out() {
  [ "$1" -eq 124 ] && return 0
  [ "$1" -eq 137 ] || return 1
  tail -n 1 "$2" | awk -v cap="$BENCH_TIMEOUT" '{ exit !($1 + 0 >= cap) }'
}

# measured_mode PDIR: the first word of the program's args file. build
# for a compile-only program: its file is <prog>.build.tsv, only in
# <group>.tsv.
measured_mode() {
  [ ! -f "$1/compile-only" ] || { echo build; return; }
  [ ! -f "$1/args" ] || awk 'NR == 1 { print $1; exit }' "$1/args"
}

# cabal_run TIMEFILE CAP SUB JOBS ARG...: cabal SUB ARG... in $pdir.
# Not for update or fetch: the project flags, -jJOBS (all: -j, and none to
# GHC), the build dir $bd/dist, one way (static, no shared libs).
# Under timed TIMEFILE, or without one, under the timeout CAP.
# These flags reach the project's own packages only, not the store
# (except --with-compiler, which all packages need). The compiler is
# $hcw: the shim in build, else $hc.
cabal_run() {
  ct=$1
  cap=$2
  sub=$3
  jobs=$4
  shift 4
  if [ "$jobs" = all ]; then
    set -- "$@" -j
  else
    set -- "$@" "-j$jobs" "--ghc-options=-j$jobs"
  fi
  set -- "$@" --with-compiler="$hcw" --builddir="$bd/dist" --disable-shared \
    --disable-executable-dynamic --ghc-options=-rtsopts
  [ -z "$BENCH_HC_OPTS" ] || set -- "$@" --ghc-options="$BENCH_HC_OPTS"
  if [ -n "$ct" ]; then
    (cd "$pdir" && timed "$ct" "$cabal" "$sub" "$@")
  else
    (cd "$pdir" && $BENCH_TIMEOUT_CMD "$cap" "$cabal" "$sub" "$@")
  fi
}

# cabal_build JOBS [ARG...]: a timed offline build of the workload.
cabal_build() {
  j=$1
  shift
  cabal_run "$bd/build.time" "" build "$j" --offline "$@" ${s0opts:+"--ghc-options=$s0opts"} \
    "exe:$prog"
}

# ghc_build JOBS: a timed ghc --make of the program, -jJOBS.
ghc_build() {
  (cd "$pdir" && timed "$bd/build.time" "$hc" -package-env - $BENCH_HC_OPTS "-j$1" \
     -rtsopts $popts $s0opts --make "$main" -outputdir "$bd/obj" -o "$bd/$prog")
}

# co_build JOBS: a timed ghc --make of a compile-only program in $cwd,
# -jJOBS. -no-link: else GHC links a headerless main into $cwd.
# -outputdir: GHC's files go to $bd/obj. No -o, no -rtsopts.
co_build() {
  (cd "$cwd" && timed "$bd/build.time" "$hc" -package-env - $BENCH_HC_OPTS "-j$1" \
     $popts $s0opts --make "$croot" -no-link -outputdir "$bd/obj")
}

# inputs_sum DIR: sha256 of the sha256sum lines of DIR's sources, in C
# order. Names must have no blanks or quotes: xargs splits on them.
# Not checked (T03 covers the real names).
inputs_sum() {
  (cd "$1" && find . -type f \( -name '*.hs' -o -name '*.lhs' -o -name '*.hs-boot' \
     -o -name '*.lhs-boot' \) | LC_ALL=C sort | xargs sha256sum) | sha256sum | cut -c 1-64
}

# co_prep: fresh, then with gen.sh the sources in $cwd ($bd/src): not
# timed, under the timeout, output to $bd/gen.log. Sets $isum, the
# inputs_sum of $cwd. Each round must make the same sources.
co_prep() {
  fresh || return 1
  if [ "$gen" = yes ]; then
    mkdir -p "$cwd" || { fail "$prog" "cannot make $cwd"; return 1; }
    (cd "$cwd" && $BENCH_TIMEOUT_CMD "$BENCH_TIMEOUT" sh "$pdir/gen.sh") \
      < /dev/null > "$bd/gen.log" 2>&1
    st=$?
    if untimed_out $st; then
      fail "$prog" "generator timed out after $BENCH_TIMEOUT s"
      return 1
    elif [ $st -ne 0 ]; then
      tail -n 30 "$bd/gen.log" >&2
      fail "$prog" "generator failed, see $bd/gen.log"
      return 1
    fi
    [ -f "$cwd/$croot" ] || { fail "$prog" "no $croot after gen.sh"; return 1; }
  elif [ -n "$isum" ]; then
    return 0
  fi
  s=$(inputs_sum "$cwd")
  if [ -z "$isum" ]; then
    isum=$s
  elif [ "$s" != "$isum" ]; then
    fail "$prog" "gen.sh output differs between rounds"
    return 1
  fi
}

# deps_build [ARG...]: cabal build ARG... --only-dependencies all, -j,
# capped by BENCH_FETCH_TIMEOUT. Target all, not exe:$prog:
# --only-dependencies only drops the targets from the plan, so with
# exe:$prog, a local lib it needs (group b's upstream/) is built too.
# With all, every local package is a target: only the store deps stay
# (also those of other local components, e.g. other exes: more untimed
# store work, nothing else). Upstream packages must be leaves of the
# plan (no Hackage dep in the plan depends on them), else cabal fails
# with CannotPruneDependencies: check with --dry-run when adding one.
# The first all is cabal_run's JOBS (-j), the last one the target.
deps_build() {
  cabal_run "" "$BENCH_FETCH_TIMEOUT" build all "$@" --only-dependencies all
}

# cabal_deps: the deps step, offline, not timed (a setup step), output
# to $bd/deps.log. It does nothing when the dependencies are in the
# store. Returns cabal's status.
cabal_deps() {
  deps_build --offline < /dev/null > "$bd/deps.log" 2>&1
}

# hc_build: the timed -j1 cabal build, with the shims logging to
# $bd/hc.log (new each round). A subshell: POSIX leaves "VAR=x func"
# unspecified.
hc_build() {
  : > "$bd/hc.log" || { fail "$prog" "cannot write $bd/hc.log"; return 1; }
  (
    VHC_HC_LOG=$bd/hc.log
    export VHC_HC_LOG
    step "$bd/build.log" build cabal_build 1
  )
}

# hc_sums WALL: "hc cabal probe" of the round, from $bd/hc.log. hc: the
# sum of the logged walls; cabal: WALL - hc (not clamped); probe: the
# probe and pkg part of hc. At -j1 calls never overlap: an overlap or a
# bad line fails the program. So does an empty log: cabal always calls
# the compiler, so the shim was bypassed.
hc_sums() {
  [ -s "$bd/hc.log" ] ||
    { fail "$prog" "no compiler call in $bd/hc.log: the hc shim was bypassed"; return 1; }
  awk -F '\t' -v w="$1" -v f="$bd/hc.log" '
    function num(s) { gsub(",", ".", s); return s + 0 }
    function t(s) { return s ~ /^[0-9]+([.,][0-9]+)?$/ }
    NF != 3 || $1 !~ /^(make|probe|pkg)$/ || !t($2) || !t($3) || num($3) < num($2) {
      print "bench-suite: " f ":" FNR ": bad line: " $0 > "/dev/stderr"; bad = 1; exit 1 }
    { n++; a[n] = num($2); b[n] = num($3); p[n] = $1 != "make" }
    END {
      if (bad) exit 1
      for (i = 2; i <= n; i++)
        for (j = i; j > 1 && a[j] < a[j - 1]; j--) {
          x = a[j]; a[j] = a[j - 1]; a[j - 1] = x
          x = b[j]; b[j] = b[j - 1]; b[j - 1] = x
          x = p[j]; p[j] = p[j - 1]; p[j - 1] = x
        }
      for (i = 1; i <= n; i++) {
        if (i > 1 && a[i] < e) {
          print "bench-suite: " f ": compiler calls overlap (not -j1?)" > "/dev/stderr"
          exit 1
        }
        if (i == 1 || b[i] > e) e = b[i]
        h += b[i] - a[i]
        if (p[i]) pr += b[i] - a[i]
      }
      printf "%.3f %.3f %.3f\n", h, w - h, pr
    }' "$bd/hc.log" || { fail "$prog" "bad compiler calls, see $bd/hc.log"; return 1; }
}

# untimed_out STATUS: did a command under the timeout alone time out?
# 137 may also be a KILL from outside (the OOM killer): there is no
# time file to tell them apart.
untimed_out() {
  [ "$1" -eq 124 ] || [ "$1" -eq 137 ]
}

# check_project: refuses what a cabal project can't have here. hc-opts:
# flags go in cabal.project. source-repository-package: cabal clones
# it into the build dir, which each build removes. import: the file
# could hold one, or be a URL cabal fetches into the build dir.
check_project() {
  if [ -f "$pdir/hc-opts" ]; then
    fail "$prog" "hc-opts next to cabal.project: put the flags in cabal.project"
  elif grep -qis '^[[:space:]]*source-repository-package' "$pdir/cabal.project" \
       "$pdir/cabal.project.local"; then
    fail "$prog" "no source-repository-package: use a tarball or a local repo"
  elif grep -qis '^[[:space:]]*import[[:space:]]*:' "$pdir/cabal.project" \
       "$pdir/cabal.project.local"; then
    fail "$prog" "no import: in cabal.project: put it all in one file"
  fi
}

# pick_main: sets $main, Main.hs or Main.lhs.
pick_main() {
  if [ -f "$pdir/Main.hs" ] && [ -f "$pdir/Main.lhs" ]; then
    fail "$prog" "both Main.hs and Main.lhs"
  elif [ -f "$pdir/Main.hs" ]; then
    main=Main.hs
  elif [ -f "$pdir/Main.lhs" ]; then
    main=Main.lhs
  else
    fail "$prog" "no Main.hs"
  fi
}

# store_list: the store's package dirs, one per line. Not package.db
# and incoming: cabal makes them on the first build that uses the
# store, and the deps step builds nothing when the store has it all.
store_list() {
  find "$CABAL_DIR/store" -mindepth 2 -maxdepth 2 ! -name package.db \
    ! -name incoming 2>/dev/null | sort
}

# fresh: an empty $bd.
fresh() {
  rm -rf "${bd:?}" && mkdir -p "$bd" || { fail "$prog" "cannot make $bd"; return 1; }
}

# step LOG WHAT CMD...: runs CMD, which times to $bd/build.time, output
# to LOG. Fails the program (WHAT says which step) on a timeout, an
# error, or (cabal) a store that grew. Else sets $wall.
step() {
  log=$1
  what=$2
  shift 2
  "$@" < /dev/null > "$log" 2>&1
  st=$?
  if timed_out $st "$bd/build.time"; then
    fail "$prog" "$what timed out after $BENCH_TIMEOUT s"
    return 1
  elif [ $st -ne 0 ]; then
    tail -n 30 "$log" >&2
    fail "$prog" "$what failed, see $log"
    return 1
  fi
  if [ "$shape" = cabal ] && [ "$(store_list)" != "$store" ]; then
    fail "$prog" "$what added to the store: dependencies were not prebuilt"
    return 1
  fi
  wall=$(tail -n 1 "$bd/build.time" | cut -d ' ' -f 1)
}

# prog_setup: $bd removed, then the shape's settings: popts, prep,
# shape, builder; compile-only: croot, gen, cwd, isum. A cabal project
# also gets its deps step (fresh $bd) and $store. For build and step0.
prog_setup() {
  rm -rf "${bd:?}"
  popts=
  prep=fresh
  if [ -f "$pdir/compile-only" ]; then
    shape=compile-only
    builder=co_build
    prep=co_prep
    croot=$(sed -n 1p "$pdir/compile-only")
    gen=no
    cwd=$pdir
    if [ -f "$pdir/gen.sh" ]; then
      gen=yes
      cwd=$bd/src
    fi
    isum=
  elif [ -f "$pdir/cabal.project" ]; then
    shape=cabal
    builder=cabal_build
    check_project || return 1
    fresh || return 1
    cabal_deps
    st=$?
    if untimed_out $st; then
      fail "$prog" "dependencies: timed out after $BENCH_FETCH_TIMEOUT s"
      return 1
    elif [ $st -ne 0 ]; then
      tail -n 30 "$bd/deps.log" >&2
      fail "$prog" "dependencies not in the store (see $bd/deps.log):\
 make bench-fetch (coordinator)"
      return 1
    fi
    store=$(store_list)
  else
    shape=ghc
    builder=ghc_build
    pick_main || return 1
  fi
  if [ $shape != cabal ]; then
    set --
    [ ! -f "$pdir/hc-opts" ] || set -- $(cat "$pdir/hc-opts")
    popts="$*"
  fi
}

# build_info WAY JOBS: the I rows of a build, rts_way WAY and jobs JOBS.
build_info() {
  info hc "$hc"
  info hc_version "$hcv"
  info hc_opts "$BENCH_HC_OPTS"
  info prog_hc_opts "$popts"
  info shape "$shape"
  if [ $shape = compile-only ]; then
    info root "$croot"
    info gen "$gen"
    info inputs_sha256 "$isum"
  fi
  if [ $shape = cabal ]; then
    info cabal "$cabal"
    info cabal_version "$cabalv"
    [ "$verb" != build ] || info hc_pkg "$hcpkg"
  fi
  info rts_way "$1"
  info build_runs "$BENCH_BUILD_RUNS"
  info jobs "$2"
  if [ "$group" = b ]; then
    b_pins
    info index_state "$pin_s"
    info freeze_index_state "$pin_t"
    info upstream "$pin_up"
    info upstream_digest "$pin_dg"
  fi
  info build_affinity "$aff"
}

# do_build PROG: builds PROG from clean BENCH_BUILD_RUNS times. Writes
# the stamp build.tsv and prints the B row. build.tsv also has a BS row
# per round, after B: the raw values the medians come from. Its old TSV files and
# build dir go first, so a failed build leaves nothing to run.
# A cabal project: first, not timed, the deps step (cabal_deps). It
# fails offline unless the store already has them all: cabal 3.16
# --offline refuses any Hackage package to build, even a cached one. Each
# round: the -jN build (BENCH_JOBS), the --dry-run (plan), the -j1
# build, the no-op build; all but the no-op from clean. The -j1 build
# comes last, so its executable is kept.
# A compile-only program: co_prep before each timed step, no executable
# and no rts_way probe. It also writes $out/$group/$prog.build.tsv.
# A cabal project's -j1 build also gives hc, cabal and probe (hc_build,
# hc_sums); else they are -.
do_build() {
  prog=$1
  pdir=$groot/$prog
  bd=$broot/$prog
  set +f
  rm -f "${out:?}/${group:?}/${prog:?}".*.tsv
  set -f
  prog_setup || return 1
  samples=
  i=0
  while [ $i -lt "$BENCH_BUILD_RUNS" ]; do
    i=$((i + 1))
    jn=-
    plan=-
    noop=-
    if [ -n "$BENCH_JOBS" ]; then
      "$prep" || return 1
      step "$bd/build-jn.log" "-j$BENCH_JOBS build" "$builder" "$BENCH_JOBS" ||
        return 1
      jn=$wall
    fi
    if [ $shape = cabal ]; then
      fresh || return 1
      step "$bd/plan.log" "dry run" cabal_build 1 --dry-run || return 1
      plan=$wall
    fi
    "$prep" || return 1
    if [ $shape = cabal ]; then
      hc_build || return 1
    else
      step "$bd/build.log" build "$builder" 1 || return 1
    fi
    main_t=$(tail -n 1 "$bd/build.time")
    hcs='- - -'
    if [ $shape = cabal ]; then
      hcs=$(hc_sums "${main_t%% *}") || return 1
    fi
    if [ $shape = cabal ]; then
      step "$bd/noop.log" "no-op build" cabal_build 1 || return 1
      noop=$wall
    elif [ $shape = ghc ] && [ ! -x "$bd/$prog" ]; then
      fail "$prog" "no executable, see $bd/build.log"
      return 1
    fi
    samples="$samples$main_t $noop $plan $jn $hcs
"
  done
  if [ $shape = cabal ]; then
    cabal_run "" 60 list-bin 1 -v0 --offline "exe:$prog" \
      < /dev/null > "$bd/list-bin.out" 2> "$bd/list-bin.log"
    st=$?
    exe=$(tail -n 1 "$bd/list-bin.out")
    case $exe in
      "$bd/dist/"*) ;;
      *) exe= ;;
    esac
    if [ $st -ne 0 ] || [ -z "$exe" ] || [ ! -x "$exe" ]; then
      cat "$bd/list-bin.log" >&2
      fail "$prog" "no executable from cabal list-bin exe:$prog"
      return 1
    fi
    cp "$exe" "$bd/$prog" || { fail "$prog" "cannot copy $exe"; return 1; }
  fi
  b=$(printf '%s' "$samples" | awk -v kind=B -f "$stats" -f "$here/bench-rows.awk")
  way=-
  [ $shape = compile-only ] ||
    way=$($BENCH_TIMEOUT_CMD 60 "$bd/$prog" +RTS --info -RTS < /dev/null 2>/dev/null |
            sed -n 's/^ *[[,] *("RTS way", *"\([^"]*\)").*/\1/p')
  {
    build_info "${way:-unknown}" "${BENCH_JOBS:--}"
    printf 'B\t%s\t%s\t%s\n' "$group" "$prog" "$b"
    printf '%s' "$samples" | awk -v OFS="$tab" -v g="$group" -v p="$prog" \
      'NF { $1 = $1; print "BS", g, p, ++i, $0 }'
  } > "$bd/build.tsv"
  if [ $shape = compile-only ]; then
    pfile=$out/$group/$prog.build.tsv
    mkdir -p "$out/$group" && {
      cat "$bd/build.tsv"
      when_rows
    } > "$pfile.tmp" && mv "$pfile.tmp" "$pfile" ||
      { fail "$prog" "cannot write $pfile"; return 1; }
    co_built=1
  fi
  grep "^B$tab" "$bd/build.tsv"
}

# when_rows: the I rows date, git, host and cpus_all.
when_rows() {
  git=$(git -c safe.directory="$root" -C "$root" describe --always --dirty 2>/dev/null) ||
    git=unknown
  info date "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  info git "$git"
  info host "$(uname -m), $(nproc) cpus"
  info cpus_all "$ncpu"
}

# fetch_step WHAT CMD...: runs CMD, output to the terminal. Fails the
# program on an error or a timeout.
fetch_step() {
  what=$1
  shift
  "$@" < /dev/null
  st=$?
  if untimed_out $st; then
    fail "$prog" "$what timed out after $BENCH_FETCH_TIMEOUT s"
  elif [ $st -ne 0 ]; then
    fail "$prog" "$what failed"
  fi
}

# cabal_update: in $bd, so cabal reads no project and writes nothing
# in the program dir.
cabal_update() {
  (cd "$bd" && $BENCH_TIMEOUT_CMD "$BENCH_FETCH_TIMEOUT" "$cabal" update)
}

# need_update: cabal update, once per call.
need_update() {
  [ -z "$updated" ] || return 0
  fetch_step "cabal update" cabal_update || return 1
  updated=1
}

# cabal_fetch PKG-VER...: their tarballs into the cache. fetch is the
# old command: no project flags, and it takes the ghc on PATH. Run in
# $bd, away from the project.
cabal_fetch() {
  (cd "$bd" && PATH=$(dirname "$hc"):$PATH &&
     $BENCH_TIMEOUT_CMD "$BENCH_FETCH_TIMEOUT" "$cabal" fetch --no-dependencies "$@")
}

# fetch_upstream: group b. The row check first (no network for a bad
# row), then cabal fetch of each hackage row's tarball that is not in
# the cache, then the import if the marker is missing or stale. The
# deps step needs upstream/: its dirs are in packages:.
fetch_upstream() {
  BENCH_ROOT=$BENCH_ROOT sh "$here/bench-import-b.sh" lint "$prog" ||
    { fail "$prog" "bad upstream.tsv"; return 1; }
  missing=
  while IFS=$tab read -r kind pk v rest; do
    [ "$kind" = hackage ] || continue
    [ -f "$CABAL_DIR/packages/hackage.haskell.org/$pk/$v/$pk-$v.tar.gz" ] ||
      missing="$missing $pk-$v"
  done < "$pdir/upstream.tsv"
  if [ -n "$missing" ]; then
    need_update || return 1
    fetch_step "cabal fetch" cabal_fetch $missing || return 1
  fi
  BENCH_ROOT=$BENCH_ROOT sh "$here/bench-import-b.sh" check "$prog" 2> /dev/null && return 0
  fetch_step import env BENCH_ROOT="$BENCH_ROOT" BENCH_BUILD_DIR="$BENCH_BUILD_DIR" \
    BENCH_CABAL_DIR="$BENCH_CABAL_DIR" YCHR_DIR="${YCHR_DIR-}" \
    sh "$here/bench-import.sh" import b "$prog"
}

# do_fetch PROG: a cabal project's dependencies into the store. If the
# deps step passes offline, there is nothing to fetch. Else the deps
# step without --offline (cached tarballs and index may be enough); if
# that fails, cabal update (once per call) and the same again. Network.
# Group b: fetch_upstream first.
do_fetch() {
  prog=$1
  pdir=$groot/$prog
  bd=$broot/$prog
  if [ ! -f "$pdir/cabal.project" ]; then
    echo "$group/$prog: nothing to fetch" >&2
    return 0
  fi
  check_project || return 1
  mkdir -p "$bd" || { fail "$prog" "cannot make $bd"; return 1; }
  if [ "$group" = b ] && [ -f "$pdir/upstream.tsv" ]; then
    fetch_upstream || return 1
  fi
  cabal_deps
  st=$?
  if [ $st -eq 0 ]; then
    echo "$group/$prog: up to date offline, nothing to fetch" >&2
    return 0
  elif untimed_out $st; then
    fail "$prog" "offline deps step timed out after $BENCH_FETCH_TIMEOUT s,\
 see $bd/deps.log"
    return 1
  fi
  deps_build < /dev/null
  st=$?
  if untimed_out $st; then
    fail "$prog" "fetch timed out after $BENCH_FETCH_TIMEOUT s"
    return 1
  elif [ $st -ne 0 ]; then
    # Already updated (an earlier program): a retry is the same build.
    [ -z "$updated" ] || { fail "$prog" "fetch failed"; return 1; }
    echo "$group/$prog: deps step failed without update, cabal update and retry" >&2
    need_update || return 1
    fetch_step fetch deps_build || return 1
  fi
  echo "$group/$prog: fetched" >&2
}

# co_skip: true for a compile-only program, and says so (and if it has
# no program file, that it is not built). Its program file stays.
co_skip() {
  [ -f "$pdir/compile-only" ] || return 1
  nb=
  [ -f "$out/$group/$prog.build.tsv" ] || nb=" (not built: make bench-build)"
  echo "$group/$prog: compile only, nothing to run$nb" >&2
}

# pick_mode: sets $mode (BENCH_MODE, else the program's measured mode)
# and $expd, the dir of its expected output.
pick_mode() {
  [ -f "$pdir/args" ] || { fail "$prog" "no args file"; return 1; }
  mode=$BENCH_MODE
  [ -n "$mode" ] || mode=$(measured_mode "$pdir")
  case $mode in
    norm|slow) ;;
    *) fail "$prog" "first args line: want norm or slow, got '$mode'"; return 1 ;;
  esac
  expd=$pdir/expected/$mode
}

# stamp FILE KEY: the value of the I row KEY in FILE.
stamp() {
  awk -F "$tab" -v k="$2" '$1 == "I" && $4 == k { print $5 }' "$1"
}

# check_built: the program is built, with this BENCH_HC, its version and
# BENCH_HC_OPTS, and has one args line for $mode (its args go in $args).
# For run (not record), expected/$mode/ has stdout and exit (in $want).
check_built() {
  [ -f "$bd/build.tsv" ] && [ -x "$bd/$prog" ] ||
    { fail "$prog" "not built: make bench-build"; return 1; }
  built=$(stamp "$bd/build.tsv" hc)
  [ "$built" = "$hc" ] ||
    { fail "$prog" "built with $built: make bench-build first"; return 1; }
  # Compared in sh: awk -v would read backslashes in the values.
  [ "$(stamp "$bd/build.tsv" hc_version)" = "$hcv" ] &&
    [ "$(stamp "$bd/build.tsv" hc_opts)" = "$BENCH_HC_OPTS" ] ||
    { fail "$prog" "built with other opts/version: make bench-build"; return 1; }
  if [ "$group" = b ]; then
    b_pins
    [ "$(stamp "$bd/build.tsv" index_state)" = "$pin_s" ] &&
      [ "$(stamp "$bd/build.tsv" freeze_index_state)" = "$pin_t" ] &&
      [ "$(stamp "$bd/build.tsv" upstream)" = "$pin_up" ] &&
      [ "$(stamp "$bd/build.tsv" upstream_digest)" = "$pin_dg" ] ||
      { fail "$prog" "built with other upstream or index-state: make bench-build"; return 1; }
  fi
  n=$(awk -v m="$mode" '$1 == m { n++ } END { print n + 0 }' "$pdir/args")
  [ "$n" -eq 1 ] ||
    { fail "$prog" "want one '$mode' line in args, found $n"; return 1; }
  set -- $(awk -v m="$mode" '$1 == m { $1 = ""; print }' "$pdir/args")
  args="$*"
  [ "$verb" = record ] && return 0
  [ -f "$expd/stdout" ] && [ -f "$expd/exit" ] ||
    { fail "$prog" "no expected/$mode/: make bench-record"; return 1; }
  want=$(sed -n 1p "$expd/exit")
}

# run_once: one run of the program, files in $rd (overwritten). Sets
# $st and $init (empty: no INIT line).
run_once() {
  rd=$bd/run
  mkdir -p "$rd" || { fail "$prog" "cannot make $rd"; return 1; }
  rm -f "${rd:?}/time" "$rd/stats" "$rd/stdout" "$rd/stderr"
  # stdin.<mode>, else stdin, else nothing (nofib's rule).
  in=/dev/null
  if [ -f "$pdir/stdin.$mode" ]; then
    in=$pdir/stdin.$mode
  elif [ -f "$pdir/stdin" ]; then
    in=$pdir/stdin
  fi
  (cd "$pdir" && timed "$rd/time" $BENCH_RUN_PREFIX "$bd/$prog" "+RTS" "-s$rd/stats" \
     -RTS $args < "$in" > "$rd/stdout" 2> "$rd/stderr")
  st=$?
  init=
  [ ! -f "$rd/stats" ] || init=$(awk '/^ *INIT +time/ {
      s = $0; sub(/.*\( */, "", s); sub(/s elapsed\).*/, "", s); print s }' "$rd/stats")
  return 0
}

# check_run: is the last run right? Says what is wrong on stderr.
check_run() {
  if timed_out $st "$rd/time"; then
    echo "$group/$prog: timed out after $BENCH_TIMEOUT s" >&2
    return 1
  fi
  ok=0
  if [ "$st" != "$want" ]; then
    echo "$group/$prog: exit: expected $want, got $st" >&2
    ok=1
  fi
  if ! cmp -s "$expd/stdout" "$rd/stdout"; then
    echo "$group/$prog: stdout differs from expected/$mode/stdout:" >&2
    diff -u "$expd/stdout" "$rd/stdout" | head -n 100 >&2
    ok=1
  fi
  if [ -f "$expd/stderr" ]; then
    if ! cmp -s "$expd/stderr" "$rd/stderr"; then
      echo "$group/$prog: stderr differs from expected/$mode/stderr:" >&2
      diff -u "$expd/stderr" "$rd/stderr" | head -n 100 >&2
      ok=1
    fi
  elif [ -s "$rd/stderr" ]; then
    echo "$group/$prog: stderr is not empty:" >&2
    diff -u /dev/null "$rd/stderr" | head -n 100 >&2
    ok=1
  fi
  if [ -z "$init" ]; then
    echo "$group/$prog: no INIT line in the +RTS -s output" >&2
    ok=1
  fi
  return $ok
}

# do_run PROG: one warm-up, then BENCH_RUNS runs, each checked. Writes
# the program's TSV file and prints the R row. The file also has an RS
# row per run, after R: i 0 is the warm-up, the others give the medians. A failed program's TSV
# file is removed, so the group file has no stale row.
do_run() {
  prog=$1
  pdir=$groot/$prog
  bd=$broot/$prog
  co_skip && return 0
  pick_mode || return 1
  pfile=$out/$group/$prog.$mode.tsv
  rm -f "${pfile:?}"
  check_built || return 1
  samples=
  rs=
  i=0
  while [ $i -le "$BENCH_RUNS" ]; do
    run_once || return 1
    check_run || { fail "$prog" "wrong output or timeout"; return 1; }
    rwall=$(tail -n 1 "$rd/time" | cut -d ' ' -f 1)
    rrss=$(tail -n 1 "$rd/time" | cut -d ' ' -f 4)
    rs="$rs$i $rwall $init $rrss
"
    [ $i -eq 0 ] || samples="$samples$rwall $init $rrss
"
    i=$((i + 1))
  done
  r=$(printf '%s' "$samples" | awk -v kind=R -f "$stats" -f "$here/bench-rows.awk")
  c=$(awk -F "$tab" '$1 == "B" { print $4 }' "$bd/build.tsv")
  row=$(printf 'R\t%s\t%s\t%s\t%s\t%s' "$group" "$prog" "$mode" "$c" "$r")
  set -- $BENCH_RUN_PREFIX
  mkdir -p "$out/$group" && {
    cat "$bd/build.tsv"
    info mode "$mode"
    info args "$args"
    info runs "$BENCH_RUNS"
    info run_prefix "$*"
    when_rows
    info run_affinity "$aff"
    printf '%s\n' "$row"
    printf '%s' "$rs" | awk -v OFS="$tab" -v g="$group" -v p="$prog" -v m="$mode" \
      'NF { $1 = $1; print "RS", g, p, m, $0 }'
  } > "$pfile.tmp" && mv "$pfile.tmp" "$pfile" ||
    { fail "$prog" "cannot write $pfile"; return 1; }
  printf '%s\n' "$row"
  echo "$group/$prog: ok" >&2
}

# do_record PROG: one run, under the timeout, then writes expected/$mode/.
do_record() {
  prog=$1
  pdir=$groot/$prog
  bd=$broot/$prog
  co_skip && return 0
  pick_mode || return 1
  check_built || return 1
  run_once || return 1
  if timed_out $st "$rd/time"; then
    fail "$prog" "timed out after $BENCH_TIMEOUT s"
    return 1
  fi
  [ -n "$init" ] || { fail "$prog" "no INIT line in the +RTS -s output"; return 1; }
  mkdir -p "$expd" && cp "$rd/stdout" "$expd/stdout" &&
    printf '%s\n' "$st" > "$expd/exit" || { fail "$prog" "cannot write $expd"; return 1; }
  if [ -s "$rd/stderr" ]; then
    cp "$rd/stderr" "$expd/stderr" || { fail "$prog" "cannot write $expd"; return 1; }
  else
    rm -f "${expd:?}/stderr"
  fi
  bytes=$(wc -c < "$rd/stdout")
  [ "$st" -eq 0 ] ||
    echo "$group/$prog: warning: exit $st, recorded anyway: check expected/$mode/" >&2
  echo "$group/$prog: recorded $mode (exit $st, $((bytes)) bytes)" >&2
}

# s0_build: the timed -j1 build, with TMPDIR set to a new dir, removed
# after. Cabal's configure probes compile there, and they get the dump
# flags too: their dumps (only systool:cc, about 0 ms) are dropped. The
# tool wrappers are first on PATH and log to $bd/tools.log, only here.
# A subshell: POSIX leaves "VAR=x func" unspecified.
s0_build() {
  s0tmp=$(mktemp -d "${TMPDIR:-/tmp}/vhc-step0.XXXXXX") ||
    { fail "$prog" "cannot make a temp dir"; return 1; }
  : > "$bd/tools.log" || { fail "$prog" "cannot write $bd/tools.log"; return 1; }
  (
    TMPDIR=$s0tmp
    PATH=$wrapdir:$PATH
    VHC_STEP0_LOG=$bd/tools.log
    export TMPDIR PATH VHC_STEP0_LOG
    step "$bd/build.log" "timing build" "$builder" 1
  )
  st=$?
  s0_clean
  return $st
}

# s0_clean: removes the timed build's scratch dir, if any (the traps).
s0_clean() {
  [ -z "${s0tmp:-}" ] || rm -rf "$s0tmp"
  s0tmp=
}

# s0_dumps: TL rows of this round's dumps, added to $rows. A dump in
# $pdir, no dump at all, one outside the dump dirs or a bad line fail
# the program. The dump dir is $bd/obj (ghc, compile-only), or for
# cabal the nearest dir above the dump, under $bd/dist/build/<arch>/
# <compiler>/, with a non-module.dump-timings (each component has one).
# unit: that dir without $bd/dist/build/<arch>/<compiler>/, or - (not
# cabal). file: the dump's path in its dump dir, without .dump-timings.
s0_dumps() {
  f=$(find "$pdir" -name '*.dump-*' | head -n 1)
  [ -z "$f" ] || { fail "$prog" "dump files in $pdir, like $f"; return 1; }
  find "$bd" -name '*.dump-timings' | LC_ALL=C sort > "$bd/dumps.list"
  [ -s "$bd/dumps.list" ] || { fail "$prog" "no dump files in $bd"; return 1; }
  : > "$bd/dumps.tsv"
  while IFS= read -r f; do
    d=
    u=-
    if [ "$shape" = cabal ]; then
      x=${f%/*}
      while :; do
        case $x in
          "$bd/dist/build"/*/*/*) ;;
          *) break ;;
        esac
        if [ -f "$x/non-module.dump-timings" ]; then
          d=$x
          u=${x#"$bd/dist/build/"}
          u=${u#*/}
          u=${u#*/}
          break
        fi
        x=${x%/*}
      done
    else
      d=$bd/obj
    fi
    # An empty d would match any path.
    if [ -z "$d" ]; then
      fail "$prog" "dump outside the dump dirs: $f"
      return 1
    fi
    case $f in
      "$d"/*) ;;
      *) fail "$prog" "dump outside the dump dirs: $f"; return 1 ;;
    esac
    file=${f#"$d/"}
    printf '%s\t%s\t%s\n' "$u" "${file%.dump-timings}" "$f" >> "$bd/dumps.tsv"
  done < "$bd/dumps.list"
  awk -v g="$group" -v p="$prog" -v i="$i" -f "$here/bench-dump.awk" "$bd/dumps.tsv" \
    >> "$rows" || { fail "$prog" "bad dump line"; return 1; }
}

# do_step0 PROG: BENCH_BUILD_RUNS timing builds of PROG. Each round:
# the shape's prep as in build (fresh, gen.sh, the cabal deps were done
# by prog_setup), one -j1 build with the dump flags, its TB row, then
# its TL rows, before the next fresh. Writes $s0out/$prog.tsv and says
# ok on stderr. No B row, no -jN build, plan, no-op, list-bin or
# rts probe: I rows rts_way - and jobs -.
do_step0() {
  prog=$1
  pdir=$groot/$prog
  bd=$s0root/$prog
  sfile=$s0out/$prog.tsv
  # Outside $bd: fresh wipes it.
  rows=$s0root/$prog.rows
  rm -f "$sfile" "$rows"
  prog_setup || return 1
  st=0
  s0_rounds || st=1
  rm -f "$rows"
  [ $st -eq 0 ] || return 1
  echo "$group/$prog: step0 ok ($BENCH_BUILD_RUNS rounds)" >&2
}

# s0_rounds: do_step0's rounds, then $sfile from the I rows and $rows.
s0_rounds() {
  : > "$rows" || { fail "$prog" "cannot write $rows"; return 1; }
  i=0
  while [ $i -lt "$BENCH_BUILD_RUNS" ]; do
    i=$((i + 1))
    "$prep" || return 1
    s0_build || return 1
    tail -n 1 "$bd/build.time" | awk -v OFS="$tab" -v g="$group" -v p="$prog" -v i=$i \
      '{ print "TB", g, p, i, $1, $2, $3, $4 }' >> "$rows"
    s0_dumps || return 1
    s0_tools || return 1
  done
  {
    build_info - -
    info step0 yes
    info tools "$s0tools"
    when_rows
    cat "$rows"
  } > "$sfile.tmp" && mv "$sfile.tmp" "$sfile" ||
    { fail "$prog" "cannot write $sfile"; return 1; }
}

# s0_tools: the round's TT rows from $bd/tools.log, added to $rows: per
# role, calls and the sums of wall, user and sys (s). Roles in the order
# cpp as cc link-cc ld ld-shared merge ar other, only those seen. A bad
# line fails the program. `times` gives XmY.YYYs; a decimal comma is
# read as a dot. A round with a systool:linker TL row and no TT ld or
# ld-shared row fails too: GHC then ran a linker we didn't wrap (a full
# path in its settings). TH's .so links are ld-shared, with no ld in a
# compile-only build.
s0_tools() {
  awk -F '\t' -v OFS="$tab" -v g="$group" -v p="$prog" -v i="$i" '
    function num(s) { gsub(",", ".", s); return s + 0 }
    function cpu(s) { sub("s$", "", s); split(s, a, "m"); return num(a[1]) * 60 + num(a[2]) }
    BEGIN { nr = split("cpp as cc link-cc ld ld-shared merge ar other", order, " ")
            for (k in order) known[order[k]] = 1 }
    NF != 5 || !($1 in known) || split($4, b, " ") != 2 || split($5, e, " ") != 2 {
      print "bench-suite: " FILENAME ":" FNR ": bad line: " $0 > "/dev/stderr"; bad = 1; exit 1 }
    { n[$1]++; w[$1] += num($3) - num($2)
      u[$1] += cpu(e[1]) - cpu(b[1]); s[$1] += cpu(e[2]) - cpu(b[2]) }
    END { if (bad) exit 1
          for (k = 1; k <= nr; k++) { r = order[k]
            if (r in n) printf "TT%s%s%s%s%s%s%s%s%s%d%s%.3f%s%.3f%s%.3f\n", OFS, g, OFS, p, OFS, i,
              OFS, r, OFS, n[r], OFS, w[r], OFS, u[r], OFS, s[r] } }' "$bd/tools.log" \
    >> "$rows" || { fail "$prog" "bad tool log line"; return 1; }
  awk -F '\t' -v i="$i" '$4 == i && $1 == "TL" && $7 == "systool:linker" { l = 1 }
    $4 == i && $1 == "TT" && ($5 == "ld" || $5 == "ld-shared") { d = 1 }
    END { exit l && !d }' "$rows" ||
    { fail "$prog" "systool:linker in the dumps, but no ld call logged"; return 1; }
}

# gf_add F: adds program file F to $gfile.tmp if it is of this hc,
# hc_version and hc_opts, else says so. Compared in sh: awk -v would
# read backslashes in the values.
gf_add() {
  if [ "$(stamp "$1" hc)" = "$hc" ] && [ "$(stamp "$1" hc_version)" = "$hcv" ] &&
       [ "$(stamp "$1" hc_opts)" = "$BENCH_HC_OPTS" ]; then
    cat "$1" >> "$gfile.tmp"
  else
    echo "bench-suite: $1: another hc, hc_version or hc_opts, not in $gfile" >&2
  fi
}

# gf_done: $gfile.tmp becomes $gfile, or both go if it is empty.
gf_done() {
  if [ -s "$gfile.tmp" ]; then
    mv "$gfile.tmp" "$gfile" || die "cannot write $gfile"
  else
    rm -f "$gfile.tmp" "$gfile"
  fi
}

# s0_group_file: $out/step0/<group>.tsv, the step0 program files of the
# group in name order, only those of this hc, hc_version and hc_opts
# (as group_file). Removed if there is none.
s0_group_file() {
  gfile=$out/step0/$group.tsv
  : > "$gfile.tmp" || die "cannot write $gfile"
  for p in $(programs); do
    [ ! -f "$s0out/$p.tsv" ] || gf_add "$s0out/$p.tsv"
  done
  gf_done
}

# s0_phases: the phase table of $gfile on stdout, and its rows in
# $out/step0/<group>.phases.tsv (tools/bench-step0.awk). None without
# a group file. If the awk fails (an unknown label, say), $gfile stays:
# fix tools/bench-phases.tsv and run the awk again by hand.
s0_phases() {
  ptsv=$out/step0/$group.phases.tsv
  rm -f "$ptsv" "$ptsv.tmp"
  [ -f "$gfile" ] || return 0
  if awk -v table="$here/bench-phases.tsv" -v tsv="$ptsv.tmp" -f "$here/bench-stats.awk" \
       -f "$here/bench-step0.awk" "$gfile"; then
    mv "$ptsv.tmp" "$ptsv" || die "cannot write $ptsv"
  else
    rm -f "$ptsv.tmp"
    echo "bench-suite: step0: no phase table (see above); the rows are kept in $gfile;" \
      "after fixing tools/bench-phases.tsv: LC_ALL=C.UTF-8 awk -v table=tools/bench-phases.tsv" \
      "-v tsv=$ptsv -f tools/bench-stats.awk -f tools/bench-step0.awk $gfile" >&2
    return 1
  fi
}

# group_file MODE: rebuilds a group file. MODE norm or slow:
# <group>.<mode>.tsv; empty: <group>.tsv, with each program's measured
# mode. It takes the program files of the whole group, in name order,
# but only those of this hc, hc_version and hc_opts: it says which it
# skips. With no program file in it, it removes the group file.
group_file() {
  if [ -n "$1" ]; then gfile=$out/$group.$1.tsv; else gfile=$out/$group.tsv; fi
  mkdir -p "$out" && : > "$gfile.tmp" || die "cannot write $gfile"
  for p in $(programs); do
    m=$1
    [ -n "$m" ] || m=$(measured_mode "$groot/$p")
    [ ! -f "$out/$group/$p.$m.tsv" ] || gf_add "$out/$group/$p.$m.tsv"
  done
  gf_done
}

# step0: its own build root and output dir, and the dump flags.
if [ "$verb" = step0 ]; then
  s0root=$(abs "$BENCH_BUILD_DIR")/step0/$group
  s0out=$out/step0/$group
  mkdir -p "$s0root" "$s0out" || die "cannot make $s0root and $s0out"
  s0opts='-ddump-timings -ddump-to-file'
  # The tool wrappers: a script per tool, which sources bench-wrap.sh
  # with the real program, found on the caller's PATH, and the wrap
  # dir. A tool that is already a wrapper (a stale dir on PATH), or not
  # an absolute path, is refused.
  wrapdir=$s0root/.wrap
  case $here in *"'"*) die "step0: a ' in $here" ;; esac
  case $wrapdir in *"'"* | *:*) die "step0: a ' or : in $wrapdir" ;; esac
  rm -rf "$wrapdir" && mkdir "$wrapdir" || die "cannot make $wrapdir"
  s0tools=
  for t in gcc ld ar; do
    real=$(command -v $t) || die "step0: no $t"
    case $real in
      "$wrapdir"/*) die "step0: $real is a step0 tool wrapper" ;;
      *"'"*) die "step0: a ' in $real" ;;
      /*) ;;
      *) die "step0: $t is $real, not an absolute path" ;;
    esac
    ! grep -q bench-wrap.sh "$real" 2>/dev/null || die "step0: $real is a step0 tool wrapper"
    s0tools="$s0tools${s0tools:+ }$t=$real"
    printf '%s\n' '#!/bin/sh' \
      "[ -z \"\${VHC_STEP0_IN-}\" ] || exec '$real' \"\$@\"" \
      "tool=$t real='$real' wrap='$wrapdir'" ". '$here/bench-wrap.sh'" > "$wrapdir/$t" &&
      chmod +x "$wrapdir/$t" || die "cannot write $wrapdir/$t"
  done
  # On exit or a signal, remove the timed build's scratch dir. INT and
  # TERM then die of the same signal, so the exit code doesn't change.
  s0tmp=
  trap s0_clean EXIT
  trap 's0_clean; trap - INT; kill -INT $$' INT
  trap 's0_clean; trap - TERM; kill -TERM $$' TERM
fi

failed=0
co_built=
for p in $progs; do
  "do_$verb" "$p" || failed=1
done

# Group files. run makes its own. build and run also rebuild the others
# that are there: their program files may be gone. A build of a
# compile-only program makes <group>.tsv too: it has no run.
[ "$verb" != run ] || group_file "$BENCH_MODE"
if [ "$verb" = build ] || [ "$verb" = run ]; then
  if { [ -f "$out/$group.tsv" ] || [ -n "$co_built" ]; } &&
       [ "$verb$BENCH_MODE" != run ]; then
    group_file ""
  fi
  for m in norm slow; do
    if [ -f "$out/$group.$m.tsv" ] && [ "$verb$BENCH_MODE" != "run$m" ]; then
      group_file $m
    fi
  done
fi
[ "$verb" != step0 ] || { s0_group_file; s0_phases || failed=1; }
exit $failed
