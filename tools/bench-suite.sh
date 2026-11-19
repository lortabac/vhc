#!/bin/sh
# The benchmark suite's dispatcher (bench/README.md, spec §2.4).
# Usage: bench-suite.sh VERB GROUP [PROG...]
#   VERB   list fetch build run record step0 report
#   GROUP  a dir under bench/ (a, b, c, smoke)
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
#   BENCH_TIMEOUT     seconds, cap on each build or run (900)
#   BENCH_OUT         TSV files (build/bench/out)
#   BENCH_CABAL_DIR   cabal's dir for group B (build/bench/cabal)
#   BENCH_RUN_PREFIX, BENCH_TIMINGS, BENCH_REF, BENCH_OFFLINE: see the
#                     README
#   GHC               GHC's build (ghc): record refuses another BENCH_HC
#   BENCH_TIMEOUT_CMD the timeout command (timeout -k 10)
#   BENCH_ROOT        the dir that holds the groups (bench). For tests
#                     only. Not BENCH_DIR: bench-check uses that name.
#   BENCH_BUILD_DIR   where builds go (build/bench). For tests only.
# build, run and record set LC_ALL=C.UTF-8 and unset GHCRTS, for
# themselves and for the compiler and the programs.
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
BENCH_HC=${BENCH_HC:-${GHC:-ghc}}
BENCH_HC_OPTS=${BENCH_HC_OPTS--O1}
BENCH_BUILD_RUNS=${BENCH_BUILD_RUNS-3}
BENCH_RUNS=${BENCH_RUNS-5}
BENCH_MODE=${BENCH_MODE-}
BENCH_TIMEOUT=${BENCH_TIMEOUT-900}
BENCH_OUT=${BENCH_OUT-build/bench/out}
BENCH_CABAL_DIR=${BENCH_CABAL_DIR-$root/build/bench/cabal}
BENCH_RUN_PREFIX=${BENCH_RUN_PREFIX-}
BENCH_BUILD_DIR=${BENCH_BUILD_DIR-build/bench}
BENCH_TIMEOUT_CMD=${BENCH_TIMEOUT_CMD:-timeout -k 10}
GHC=${GHC:-ghc}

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

# expected/ comes from GHC's build only.
if [ "$verb" = record ]; then
  [ -z "$BENCH_RUN_PREFIX" ] ||
    die "record: BENCH_RUN_PREFIX must be empty (expected/ is GHC's output)"
  [ "$(command -v "$BENCH_HC")" = "$(command -v "$GHC")" ] ||
    die "record: BENCH_HC ($BENCH_HC) is not GHC ($GHC)"
fi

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
  list) printf '%s\n' $progs; exit 0 ;;
  fetch|step0|report) die "$verb: not implemented yet" ;;
esac

# Setup for build, run and record.
[ -x /usr/bin/time ] || die "no /usr/bin/time (install the time package)"
[ "$(LC_ALL=C.UTF-8 locale charmap 2>/dev/null)" = UTF-8 ] ||
  die "no C.UTF-8 locale"
LC_ALL=C.UTF-8
export LC_ALL
unset GHCRTS
hc=$(command -v "$BENCH_HC") || die "no compiler: $BENCH_HC"

# abs DIR: DIR as an absolute path (relative ones are under $root).
abs() {
  case $1 in
    /*) printf '%s\n' "$1" ;;
    *) printf '%s\n' "$root/$1" ;;
  esac
}
groot=$(abs "$BENCH_ROOT")/$group
broot=$(abs "$BENCH_BUILD_DIR")/$group
out=$(abs "$BENCH_OUT")
tab=$(printf '\t')
stats="$here/bench-stats.awk"

# cabal projects come in T03. Checked before anything is removed.
if [ "$verb" = build ]; then
  for p in $progs; do
    [ ! -f "$groot/$p/cabal.project" ] || die "$group/$p: cabal projects come in T03"
  done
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
  t=$1
  shift
  /usr/bin/time -f '%e %U %S %M' -o "$t" $BENCH_TIMEOUT_CMD "$BENCH_TIMEOUT" "$@"
}

# timed_out STATUS FILE: did the command time out? 124: timeout sent
# TERM; 137: it had to send KILL too (then wall >= BENCH_TIMEOUT).
timed_out() {
  [ "$1" -eq 124 ] && return 0
  [ "$1" -eq 137 ] || return 1
  tail -n 1 "$2" | awk -v cap="$BENCH_TIMEOUT" '{ exit !($1 + 0 >= cap) }'
}

# measured_mode PDIR: the first word of the program's args file.
measured_mode() {
  [ ! -f "$1/args" ] || awk 'NR == 1 { print $1; exit }' "$1/args"
}

# do_build PROG: builds PROG from clean BENCH_BUILD_RUNS times. Writes
# the stamp build.tsv and prints the B row. Its old TSV files and
# build dir go first, so a failed build leaves nothing to run.
do_build() {
  prog=$1
  pdir=$groot/$prog
  bd=$broot/$prog
  set +f
  rm -f "${out:?}/${group:?}/${prog:?}".*.tsv
  set -f
  rm -rf "${bd:?}"
  if [ -f "$pdir/Main.hs" ] && [ -f "$pdir/Main.lhs" ]; then
    fail "$prog" "both Main.hs and Main.lhs"
    return 1
  elif [ -f "$pdir/Main.hs" ]; then
    main=Main.hs
  elif [ -f "$pdir/Main.lhs" ]; then
    main=Main.lhs
  else
    fail "$prog" "no Main.hs"
    return 1
  fi
  set --
  [ ! -f "$pdir/hc-opts" ] || set -- $(cat "$pdir/hc-opts")
  popts="$*"
  samples=
  i=0
  while [ $i -lt "$BENCH_BUILD_RUNS" ]; do
    i=$((i + 1))
    rm -rf "${bd:?}" && mkdir -p "$bd" || { fail "$prog" "cannot make $bd"; return 1; }
    (cd "$pdir" && timed "$bd/build.time" "$hc" -package-env - $BENCH_HC_OPTS -j1 \
       -rtsopts $popts --make "$main" -outputdir "$bd/obj" -o "$bd/$prog" \
       < /dev/null > "$bd/build.log" 2>&1)
    st=$?
    if timed_out $st "$bd/build.time"; then
      fail "$prog" "build timed out after $BENCH_TIMEOUT s"
      return 1
    elif [ $st -ne 0 ] || [ ! -x "$bd/$prog" ]; then
      tail -n 30 "$bd/build.log" >&2
      fail "$prog" "build failed, see $bd/build.log"
      return 1
    fi
    samples="$samples$(tail -n 1 "$bd/build.time")
"
  done
  b=$(printf '%s' "$samples" | awk -v kind=B -f "$stats" -f "$here/bench-rows.awk")
  v=$($BENCH_TIMEOUT_CMD 60 "$hc" --numeric-version 2>/dev/null) || v=unknown
  way=$($BENCH_TIMEOUT_CMD 60 "$bd/$prog" +RTS --info -RTS < /dev/null 2>/dev/null |
          sed -n 's/^ *[[,] *("RTS way", *"\([^"]*\)").*/\1/p')
  {
    info hc "$hc"
    info hc_version "$v"
    info hc_opts "$BENCH_HC_OPTS"
    info prog_hc_opts "$popts"
    info rts_way "${way:-unknown}"
    info build_runs "$BENCH_BUILD_RUNS"
    printf 'B\t%s\t%s\t%s\n' "$group" "$prog" "$b"
  } > "$bd/build.tsv"
  grep '^B' "$bd/build.tsv"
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

# check_built: the program is built, with this BENCH_HC, and has one
# args line for $mode (its args go in $args). For run (not record),
# expected/$mode/ has stdout and exit (in $want).
check_built() {
  [ -f "$bd/build.tsv" ] && [ -x "$bd/$prog" ] ||
    { fail "$prog" "not built: make bench-build"; return 1; }
  built=$(awk -F "$tab" '$1 == "I" && $4 == "hc" { print $5 }' "$bd/build.tsv")
  [ "$built" = "$hc" ] ||
    { fail "$prog" "built with $built: make bench-build first"; return 1; }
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
  in=/dev/null
  [ ! -f "$pdir/stdin" ] || in=$pdir/stdin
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
# the program's TSV file and prints the R row. A failed program's TSV
# file is removed, so the group file has no stale row.
do_run() {
  prog=$1
  pdir=$groot/$prog
  bd=$broot/$prog
  pick_mode || return 1
  pfile=$out/$group/$prog.$mode.tsv
  rm -f "${pfile:?}"
  check_built || return 1
  samples=
  i=0
  while [ $i -le "$BENCH_RUNS" ]; do
    run_once || return 1
    check_run || { fail "$prog" "wrong output or timeout"; return 1; }
    [ $i -eq 0 ] || samples="$samples$(tail -n 1 "$rd/time" | cut -d ' ' -f 1) $init \
$(tail -n 1 "$rd/time" | cut -d ' ' -f 4)
"
    i=$((i + 1))
  done
  r=$(printf '%s' "$samples" | awk -v kind=R -f "$stats" -f "$here/bench-rows.awk")
  c=$(awk -F "$tab" '$1 == "B" { print $4 }' "$bd/build.tsv")
  row=$(printf 'R\t%s\t%s\t%s\t%s\t%s' "$group" "$prog" "$mode" "$c" "$r")
  git=$(git -C "$root" describe --always --dirty 2>/dev/null) || git=unknown
  set -- $BENCH_RUN_PREFIX
  mkdir -p "$out/$group" && {
    cat "$bd/build.tsv"
    info mode "$mode"
    info args "$args"
    info runs "$BENCH_RUNS"
    info run_prefix "$*"
    info date "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    info git "$git"
    info host "$(uname -m), $(nproc) cpus"
    printf '%s\n' "$row"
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

# group_file MODE: rebuilds a group file. MODE norm or slow:
# <group>.<mode>.tsv; empty: <group>.tsv, with each program's measured
# mode. It takes the program files of the whole group, in name order,
# but only those of this hc and hc_opts: it says which it skips.
group_file() {
  if [ -n "$1" ]; then gfile=$out/$group.$1.tsv; else gfile=$out/$group.tsv; fi
  mkdir -p "$out" && : > "$gfile.tmp" || die "cannot write $gfile"
  for p in $(programs); do
    m=$1
    [ -n "$m" ] || m=$(measured_mode "$groot/$p")
    f=$out/$group/$p.$m.tsv
    [ -f "$f" ] || continue
    # Compared in sh: awk -v would read backslashes in the values.
    h=$(awk -F "$tab" '$1 == "I" && $4 == "hc" { print $5 }' "$f")
    o=$(awk -F "$tab" '$1 == "I" && $4 == "hc_opts" { print $5 }' "$f")
    if [ "$h" = "$hc" ] && [ "$o" = "$BENCH_HC_OPTS" ]; then
      cat "$f" >> "$gfile.tmp"
    else
      echo "bench-suite: $f: another hc or hc_opts, not in $gfile" >&2
    fi
  done
  mv "$gfile.tmp" "$gfile" || die "cannot write $gfile"
}

failed=0
for p in $progs; do
  "do_$verb" "$p" || failed=1
done

# Group files. run makes its own. build and run also rebuild the others
# that are there: their program files may be gone.
[ "$verb" != run ] || group_file "$BENCH_MODE"
if [ "$verb" != record ]; then
  if [ -f "$out/$group.tsv" ] && [ "$verb$BENCH_MODE" != run ]; then
    group_file ""
  fi
  for m in norm slow; do
    if [ -f "$out/$group.$m.tsv" ] && [ "$verb$BENCH_MODE" != "run$m" ]; then
      group_file $m
    fi
  done
fi
exit $failed
