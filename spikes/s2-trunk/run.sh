#!/bin/sh
# Spike S2, M3 part (S07.T04a): R of group A's interpreters on the
# trunk, GHC -O1 against tools/trunk-hc.sh, on the same machine. Not
# in the build, not in ci. See README.md.
#
# Usage: run.sh [--quick] SCHEME R
#   SCHEME  the Chez binary (absolute)
#   R       absolute dir outside the repo, fresh (no ghc-out,
#           vhc-out, ghc-build or vhc-build in it). We write only there: ghc-out/ vhc-out/
#           (BENCH_OUT), ghc-build/ vhc-build/ (BENCH_BUILD_DIR),
#           stats/ (each program's last +RTS -s), out/ (logs),
#           sandbox.tsv, table.md, report.md
#   --quick rewrite (or S2_PROGS) in norm mode, 1 build, 1 run. Under
#           a minute. The full run: the five in their measured mode
#           (slow), 3 builds, 5 runs, about 20 minutes.
# Env:
#   BOOT_DIR       the boot store (absolute, required)
#   TRUNK_OBJ      the objects of make trunk-build (absolute; default
#                  $BOOT_DIR/obj, like the Makefile). Only read. A
#                  worktree must pass its own, the one it gave make
#                  trunk-build.
#   BENCH_CPU      pins the runs: taskset -c N make bench-run
#   S2_BUILD_CPUS  pins the builds (a taskset list, e.g. 0-3; default
#                  none)
#   BENCH_JOBS     passed to bench-build if set
#   S2_PROGS       the programs (default: anna infer prolog rewrite
#                  veritas; quick: rewrite)
# Builds: all with GHC, then all with trunk-hc. Runs: program by
# program, GHC then VHC (the runner's unit is one program's warm-up and
# runs). Then rows.awk, and bench-report as a cross-check of R.
# stdout: nothing; the rows are in R/sandbox.tsv (README.md, "Rows").
# Exit 0 ok, 1 wrong result (a run failed or printed something else,
# a VHC rts_way not vhc or a GHC one that is, an n/a R, rows.awk and
# bench-report disagree), 2 anything else (setup, a build failure, no
# build.tsv, a timeout: of a run or of a whole step). The no-new-files
# guard runs on every exit path.
set -u
LC_ALL=C
export LC_ALL
unset CABAL_DIR GHC_ENVIRONMENT GHCRTS GHC_PACKAGE_PATH
# The runner's knobs we don't set: never from the caller's env.
unset BENCH_HC BENCH_HC_OPTS BENCH_RUN_PREFIX BENCH_ROOT BENCH_TIMEOUT

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$(CDPATH= cd -- "$HERE/../m2-bench" && pwd -P)
. "$M2_BENCH/common.sh"

M2_QUICK=0
if [ "${1:-}" = --quick ]; then
  M2_QUICK=1
  shift
fi
[ $# -eq 2 ] || m2_die "usage: run.sh [--quick] SCHEME R"
m2_init "$1" "$2"
m2_guard_start

# The guard runs on every exit path, with the exit status kept.
finish() {
  fin_rc=$?
  trap - EXIT
  ( m2_guard_check ) || fin_rc=2
  exit $fin_rc
}
trap finish EXIT

R=$SCRATCH
O=$R/out
for d in ghc-out vhc-out ghc-build vhc-build; do
  [ ! -e "$R/$d" ] || m2_die "R is not fresh: $R/$d exists"
done
mkdir -p "$R/stats" || m2_die "cannot make $R/stats"

[ -n "${BOOT_DIR:-}" ] || m2_die "BOOT_DIR is not set (the boot store, absolute)"
TRUNK_OBJ=${TRUNK_OBJ:-$BOOT_DIR/obj}
for v in "BOOT_DIR=$BOOT_DIR" "TRUNK_OBJ=$TRUNK_OBJ"; do
  case ${v#*=} in
    /*) ;;
    *) m2_die "${v%%=*} must be absolute: ${v#*=}" ;;
  esac
  case ${v#*=} in
    *[\ :\;\'\"\\]*) m2_die "${v%%=*} has a bad char: ${v#*=}" ;;
  esac
done
[ -d "$BOOT_DIR/core" ] || m2_die "no $BOOT_DIR/core"
[ -d "$TRUNK_OBJ" ] || m2_die "no TRUNK_OBJ dir $TRUNK_OBJ"
[ -f "$M2_ROOT/build/.toolchain" ] || m2_die "no build: run make build"

if [ $M2_QUICK -eq 1 ]; then
  runs=1 bruns=1 mode=norm sfx=.norm
  S2_PROGS=${S2_PROGS:-rewrite}
else
  runs=5 bruns=3 mode= sfx=
  S2_PROGS=${S2_PROGS:-anna infer prolog rewrite veritas}
fi
for p in $S2_PROGS; do
  case $p in
    ''|*[!a-z0-9_-]*|-*) m2_die "S2_PROGS: bad name: $p" ;;
  esac
  [ -d "$M2_ROOT/bench/a/$p" ] || m2_die "no bench/a/$p: make bench-import GROUP=a"
done
bpin=
if [ -n "${S2_BUILD_CPUS:-}" ]; then
  case $S2_BUILD_CPUS in
    *[!0-9,-]*) m2_die "S2_BUILD_CPUS must be a CPU list: $S2_BUILD_CPUS" ;;
  esac
  command -v taskset > /dev/null || m2_die "S2_BUILD_CPUS set but no taskset"
  bpin="taskset -c $S2_BUILD_CPUS"
fi
jobs=
[ -z "${BENCH_JOBS:-}" ] || jobs="BENCH_JOBS=$BENCH_JOBS"

ROWS=$R/sandbox.tsv
{
  m2_h_rows spikes/s2-trunk/run.sh
  printf 'H\tboot-dir\t%s\n' "$BOOT_DIR"
  printf 'H\ttrunk-obj\t%s\n' "$TRUNK_OBJ"
  printf 'H\tprogs\t%s\n' "$S2_PROGS"
  printf 'H\tmode\t%s\n' "${mode:-measured}"
  printf 'H\tbench-runs\t%s\n' "$runs"
  printf 'H\tbuild-runs\t%s\n' "$bruns"
  printf 'H\tbuild-cpus\t%s\n' "${S2_BUILD_CPUS:-any}"
} > "$ROWS" || m2_die "cannot write $ROWS"

# bench HC VERB [ARG...]: make bench-VERB for HC (ghc or vhc), its
# BENCH_OUT and BENCH_BUILD_DIR under R. Output to out/HC-VERB.log.
# Returns make's status, or 124 if it or a program timed out (the
# runner says "timed out after" in the log).
# $bpin, $pin and $jobs: no quotes, on purpose (empty or split).
bench() {
  b_hc=$1 b_verb=$2
  shift 2
  if [ "$b_hc" = vhc ]; then
    set -- BENCH_HC=tools/trunk-hc.sh "$@"
  fi
  case $b_verb in
    build) b_pin=$bpin; set -- "$@" $jobs ;;
    *) b_pin=$pin ;;
  esac
  BENCH_BUILD_DIR=$R/$b_hc-build timeout -k 10 14400 $b_pin make -s --no-print-directory -C "$M2_ROOT" \
    "bench-$b_verb" GROUP=a SCHEME="$SCHEME" BOOT_DIR="$BOOT_DIR" TRUNK_OBJ="$TRUNK_OBJ" \
    BENCH_RUNS=$runs BENCH_BUILD_RUNS=$bruns BENCH_MODE=$mode BENCH_OFFLINE=1 \
    BENCH_OUT="$R/$b_hc-out" "$@" > "$O/$b_hc-$b_verb.tmp" 2>&1
  b_rc=$?
  cat "$O/$b_hc-$b_verb.tmp" >> "$O/$b_hc-$b_verb.log"
  case $b_rc in
    0) return 0 ;;
    124|137) return 124 ;;
  esac
  ! grep -q 'timed out after' "$O/$b_hc-$b_verb.tmp" || return 124
  return $b_rc
}

# Builds: GHC, then trunk-hc. A failure is exit 2 (common.sh's rule).
for hc in ghc vhc; do
  if ! bench $hc build PROGS="$S2_PROGS"; then
    echo "run.sh: $hc build failed, see $O/$hc-build.log:" >&2
    tail -n 20 "$O/$hc-build.log" >&2
    exit 2
  fi
done
# The probe's way: vhc for trunk exes only. A GHC exe that says vhc
# means BENCH_HC was not GHC.
for p in $S2_PROGS; do
  for hc in ghc vhc; do
    bt=$R/$hc-build/a/$p/build.tsv
    [ -f "$bt" ] || m2_die "no $bt after the $hc build"
    way=$(awk -F '\t' '$1 == "I" && $4 == "rts_way" { print $5 }' "$bt")
    if [ $hc = vhc ] && [ "$way" != vhc ]; then
      echo "run.sh: $p: VHC rts_way is '$way', want vhc (not a trunk exe?)" >&2
      exit 1
    fi
    if [ $hc = ghc ] && [ "$way" = vhc ]; then
      echo "run.sh: $p: GHC rts_way is vhc (BENCH_HC not GHC?)" >&2
      exit 1
    fi
  done
done

# Runs, program by program.
for p in $S2_PROGS; do
  for hc in ghc vhc; do
    bench $hc run PROGS="$p"
    rc=$?
    if [ $rc -ne 0 ]; then
      echo "run.sh: $hc run of $p failed (status $rc), see $O/$hc-run.log:" >&2
      tail -n 20 "$O/$hc-run.log" >&2
      [ $rc -eq 124 ] && exit 2
      exit 1
    fi
    cp "$R/$hc-build/a/$p/run/stats" "$R/stats/$hc.$p.stats" ||
      m2_die "no +RTS -s file for $hc $p"
  done
done

# Rows, table, and the cross-check against bench-report.
G=$R/ghc-out/a$sfx.tsv
V=$R/vhc-out/a$sfx.tsv
awk -v what=rows -f "$HERE/rows.awk" "$G" "$V" >> "$ROWS" || exit 1
awk -v what=table -f "$HERE/rows.awk" "$G" "$V" > "$R/table.md" || exit 1
awk -v what=check -f "$HERE/rows.awk" "$G" "$V" > "$O/check.rows" || exit 1
make -s --no-print-directory -C "$M2_ROOT" bench-report GROUP=a BENCH_MODE=$mode BENCH_OUT="$R/vhc-out" \
  BENCH_REF="$R/ghc-out" > "$R/report.md" 2> "$O/report.log" ||
  m2_die "bench-report failed, see $O/report.log"
# bench-report's R column (the ratio table's 4th) and its group a mean.
awk -F '|' '
  /^Ratios of a / { on = 1; next }
  on && /^## / { on = 0 }
  on && /^\| / && $2 !~ /prog/ {
    p = $2; r = $5; gsub(/ /, "", p); gsub(/ /, "", r); print "R " p " " r }
  /^- Group a R \(geometric mean\): / { g = $0; sub(/.*: /, "", g); print "GEOMEAN " g }
' "$R/report.md" > "$O/check.report"
if ! cmp -s "$O/check.rows" "$O/check.report"; then
  echo "run.sh: rows.awk and bench-report disagree:" >&2
  diff "$O/check.rows" "$O/check.report" >&2
  exit 1
fi
printf 'H\tload-end\t%s\n' "$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo unknown)" \
  >> "$ROWS"
exit 0
