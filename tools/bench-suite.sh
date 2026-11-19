#!/bin/sh
# The benchmark suite's dispatcher (bench/README.md, spec §2.4).
# Usage: bench-suite.sh VERB GROUP [PROG...]
#   VERB   list fetch build run record step0 report
#   GROUP  a dir under bench/ (a, b, c, smoke)
#   PROG   programs of the group (default: all, in C name order). Each
#          arg is split on white space (make passes PROGS as one arg).
#          A name given twice is an error.
# Environment (make sets them all; defaults are the Makefile's):
#   BENCH_HC          the compiler (ghc)
#   BENCH_HC_OPTS     its flags (-O1)
#   BENCH_BUILD_RUNS  timed builds per program (3)
#   BENCH_RUNS        timed runs per program (5)
#   BENCH_MODE        norm or slow (norm)
#   BENCH_TIMEOUT     seconds, cap on each build or run (900)
#   BENCH_OUT         TSV files and logs (build/bench/out)
#   BENCH_CABAL_DIR   cabal's dir for group B (build/bench/cabal)
#   BENCH_RUN_PREFIX, BENCH_TIMINGS, BENCH_REF, BENCH_OFFLINE: see the
#                     README
#   BENCH_ROOT        the dir that holds the groups (bench). For tests
#                     only. Not BENCH_DIR: bench-check uses that name.
# A group with no programs says so on stderr and exits 0.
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
  list|fetch|build|run|record|step0|report) ;;
  *) die "unknown verb: $verb" ;;
esac

# check_name WHAT NAME: a group or program name.
check_name() {
  case $2 in
    ''|-*|*[!a-z0-9_-]*) die "bad $1 name: '$2'" ;;
  esac
}

if [ -z "$group" ]; then
  die "GROUP is needed (a, b, c or smoke)"
fi
check_name group "$group"
case $group in
  out|cabal|obj|results) die "$group is not a group name" ;;
esac

BENCH_ROOT=${BENCH_ROOT:-bench}
BENCH_HC=${BENCH_HC:-ghc}
BENCH_HC_OPTS=${BENCH_HC_OPTS--O1}
BENCH_BUILD_RUNS=${BENCH_BUILD_RUNS-3}
BENCH_RUNS=${BENCH_RUNS-5}
BENCH_MODE=${BENCH_MODE-norm}
BENCH_TIMEOUT=${BENCH_TIMEOUT-900}
BENCH_OUT=${BENCH_OUT-build/bench/out}
BENCH_CABAL_DIR=${BENCH_CABAL_DIR-$root/build/bench/cabal}

# check_num NAME VALUE: a positive integer, no leading zero.
check_num() {
  case $2 in
    ''|0*|*[!0-9]*) die "$1 must be a positive integer: '$2'" ;;
  esac
}
check_num BENCH_RUNS "$BENCH_RUNS"
check_num BENCH_BUILD_RUNS "$BENCH_BUILD_RUNS"
check_num BENCH_TIMEOUT "$BENCH_TIMEOUT"
case $BENCH_MODE in
  norm|slow) ;;
  *) die "BENCH_MODE must be norm or slow: '$BENCH_MODE'" ;;
esac

# check_dir NAME VALUE: no space, quote, colon, semicolon or backslash.
check_dir() {
  case $2 in
    *[\ \'\":\;\\]*) die "$1 has a space, quote, colon, semicolon or backslash" ;;
  esac
}
check_dir BENCH_OUT "$BENCH_OUT"
check_dir BENCH_CABAL_DIR "$BENCH_CABAL_DIR"

# programs [PROG...]: prints the program names, one per line. It runs
# in a subshell, so the C locale (glob order) stays inside.
programs() {
  if [ $# -gt 0 ]; then
    seen=' '
    for p in "$@"; do
      check_name program "$p"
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
    check_name program "${d##*/}"
    [ -f "$d/SOURCE" ] || die "$d: no SOURCE file"
    echo "${d##*/}"
  done
}

# $* splits every arg on white space (set -f: no globbing).
progs=$(programs $*) || exit 2
if [ -z "$progs" ]; then
  echo "bench-suite: no programs in $BENCH_ROOT/$group" >&2
  exit 0
fi

case $verb in
  list) printf '%s\n' $progs ;;
  *) die "$verb: not implemented yet" ;;
esac
