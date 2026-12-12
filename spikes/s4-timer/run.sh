#!/bin/sh
# Spike S4 (M4/S01.T01): the cost of an armed timer on group A, the
# cost of walking a call/1cc continuation's stack segments, and
# collect inside the collect-request-handler (spec §13 S4, D93, D125,
# D108; the rule is D267). Not in the build, not in ci. See README.md.
#
# Usage: run.sh [--quick] [--micro] [--rounds N] [--mode norm|measured]
#               SCHEME R [CONFIG...]
#   SCHEME   the Chez binary (absolute)
#   R        absolute dir outside the repo. Fresh, or one this script
#            used before (it has R/s4-timer): then its old results are
#            removed. We write only there: build/ (BENCH_BUILD_DIR),
#            bench-out/ (BENCH_OUT), exe/ (the hooked exes; exe-plain/
#            with S4_TEST_NOHOOK), cal/
#            (calibration), count/ (took-effect counts), runs/ (each
#            run's -s, outputs, time), out/ (logs), timer.tsv, table.md
#   CONFIG   base arm clock link walk (default: all). base is always
#            run. link decides D267; the others are for information.
#              base   the hook does nothing
#              arm    set-timer N, a handler that only re-arms
#              clock  the handler reads the monotonic clock every
#                     N/S4_CHECK_DIV ticks and starts a new 20 ms slice
#                     when one is over (T03's one-thread path)
#              link   as clock, plus a walk of the segments below the
#                     current one at each expiry, no capture (D125's
#                     check)
#              walk   as clock, plus a call/1cc and a walk of its
#                     stack segments at each expiry
#   --micro  only cont.ss and gc.ss (parts 3 and 4). Needs no
#            BOOT_DIR, TRUNK_OBJ or bench/a. About a second.
#   --quick  rewrite in norm mode, 2 rounds, no warm-up, all configs,
#            micro with fewer repetitions. For a check of the script.
#   --mode   the programs' mode: measured (their first args line,
#            slow; the default) or norm (default with --quick)
#   --rounds N  rounds (default 10, two rotations of 5 configs;
#            quick 2)
# Env:
#   BOOT_DIR       the boot store (absolute; not for --micro)
#   TRUNK_OBJ      the objects of make trunk-build (absolute; not for
#                  --micro). A worktree passes its own.
#   BENCH_CPU      pins every run (taskset -c N)
#   S2_BUILD_CPUS  pins the build (a taskset list; s2-trunk's name, so
#                  reference.sh's env carries over)
#   BENCH_JOBS     passed to bench-build if set
#   S4_PROGS       the programs (default the five; quick rewrite)
#   S4_TICKS       N, in place of the calibrated one (logged)
#   S4_CHECK_DIV   clock, link and walk re-arm every N/S4_CHECK_DIV
#                  ticks (default 10, about 2 ms)
#   S4_LOAD_WAIT   before the rounds, wait up to this many seconds
#                  for the 1-minute load to go under 1 (polls every
#                  30 s; default 1200, quick 0). Then go on anyway.
#   S4_TEST_NOHOOK=1  the took-effect runs get no hook. Only to test
#                  the took-effect check: the run must exit 2.
#   S4_TEST_NOARM=1   the took-effect runs load the hook but never
#                  arm. Only to test the expiry check: exit 2.
# stdout: nothing; rows in R/timer.tsv (README.md, "Rows"), the table
# in R/table.md.
# Exit 0 ok; 1 wrong result (a run's exit or output is not
# expected/, a rts_way not vhc, a cont.ss or gc.ss check); 2 anything
# else (setup, build, a timeout, a config that did not take effect).
# The no-new-files guard runs on every exit path.
set -u
LC_ALL=C
export LC_ALL
unset CABAL_DIR GHC_ENVIRONMENT GHCRTS GHC_PACKAGE_PATH
unset BENCH_HC BENCH_HC_OPTS BENCH_RUN_PREFIX BENCH_ROOT BENCH_TIMEOUT
unset S4_TIMER S4_COUNT_OUT S4_NOARM

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$(CDPATH= cd -- "$HERE/../m2-bench" && pwd -P)
. "$M2_BENCH/common.sh"

usage="usage: run.sh [--quick] [--micro] [--rounds N] [--mode norm|measured] SCHEME R [CONFIG...]"
M2_QUICK=0
micro=0
mode=
rounds=
while [ $# -gt 0 ]; do
  case $1 in
    --quick) M2_QUICK=1; shift ;;
    --micro) micro=1; shift ;;
    --mode)
      [ $# -ge 2 ] || m2_die "--mode wants a value"
      case $2 in
        norm) mode=norm ;;
        measured) mode=measured ;;
        *) m2_die "--mode must be norm or measured: $2" ;;
      esac
      shift 2 ;;
    --rounds)
      [ $# -ge 2 ] || m2_die "--rounds wants a value"
      case $2 in
        ''|*[!0-9]*|0) m2_die "--rounds must be a number above 0: $2" ;;
      esac
      rounds=$2; shift 2 ;;
    -*) m2_die "$usage" ;;
    *) break ;;
  esac
done
[ $# -ge 2 ] || m2_die "$usage"
m2_init "$1" "$2"
shift 2
m2_guard_start

finish() {
  fin_rc=$?
  trap - EXIT
  ( m2_guard_check ) || fin_rc=2
  exit $fin_rc
}
trap finish EXIT

R=$SCRATCH
O=$R/out
[ $# -gt 0 ] || set -- base arm clock link walk
CONFIGS=base
for c in "$@"; do
  case $c in
    base) continue ;;
    arm|clock|link|walk) ;;
    *) m2_die "unknown config: $c (base, arm, clock, link or walk)" ;;
  esac
  case " $CONFIGS " in
    *" $c "*) m2_die "config listed twice: $c" ;;
  esac
  CONFIGS="$CONFIGS $c"
done

if [ $M2_QUICK -eq 1 ]; then
  [ -n "$mode" ] || mode=norm
  [ -n "$rounds" ] || rounds=2
  warm=0
  PROGS=${S4_PROGS:-rewrite}
  mquick=quick
  loadwait=${S4_LOAD_WAIT:-0}
else
  [ -n "$mode" ] || mode=measured
  [ -n "$rounds" ] || rounds=10
  warm=1
  PROGS=${S4_PROGS:-anna infer prolog rewrite veritas}
  mquick=
  loadwait=${S4_LOAD_WAIT:-1200}
fi
case $loadwait in
  ''|*[!0-9]*) m2_die "S4_LOAD_WAIT must be a number of seconds: $loadwait" ;;
esac
# bench-build's BENCH_MODE: empty is each program's measured mode.
bmode=
[ "$mode" = measured ] || bmode=$mode

# R: fresh, or ours. Ours: the old results go.
if [ -f "$R/s4-timer" ]; then
  rm -rf "$R/build" "$R/bench-out" "$R/exe" "$R/exe-plain" "$R/cal" "$R/count" "$R/runs" \
    "$R/timer.tsv" "$R/table.md" "$R/hook.so" || m2_die "cannot clean $R"
  find "$O" -mindepth 1 -maxdepth 1 -exec rm -rf {} + || m2_die "cannot clean $O"
else
  for d in build bench-out exe exe-plain cal count runs timer.tsv table.md; do
    [ ! -e "$R/$d" ] || m2_die "R is not fresh and not ours: $R/$d exists"
  done
  echo "s4-timer" > "$R/s4-timer" || m2_die "cannot write $R/s4-timer"
fi

ROWS=$R/timer.tsv
{
  m2_h_rows spikes/s4-timer/run.sh
  printf 'H\tmicro-only\t%s\n' "$micro"
  if [ $micro -eq 0 ]; then
    printf 'H\tboot-dir\t%s\n' "${BOOT_DIR:-}"
    printf 'H\ttrunk-obj\t%s\n' "${TRUNK_OBJ:-}"
    printf 'H\tprogs\t%s\n' "$PROGS"
    printf 'H\tmode\t%s\n' "$mode"
    printf 'H\trounds\t%s\n' "$rounds"
    printf 'H\twarm-up\t%s\n' "$warm"
    printf 'H\tconfigs\t%s\n' "$CONFIGS"
    printf 'H\tbuild-cpus\t%s\n' "${S2_BUILD_CPUS:-any}"
    printf 'H\tnohook-test\t%s\n' "${S4_TEST_NOHOOK:-0}"
    printf 'H\tnoarm-test\t%s\n' "${S4_TEST_NOARM:-0}"
    printf 'H\tload-wait\t%s\n' "$loadwait"
  fi
} > "$ROWS" || m2_die "cannot write $ROWS"

# 1. Micro: cont.ss (part 3) and gc.ss (part 4), at the runtime's
# level. Their K and G rows, then the process rows.
micro_run() {
  mr_name=$1
  shift
  m2_scheme 2 "" 600 "$O/$mr_name.out" "$O/$mr_name.time" "$HERE/$mr_name.ss" "$@"
  mr_rc=$?
  cat "$O/$mr_name.out" >> "$ROWS" || m2_die "cannot write $ROWS"
  # Not in a pipe: m2_die must exit this shell.
  m2_proc_rows "$mr_name" "$O/$mr_name.time" > "$O/$mr_name.proc"
  sed 's/^/P\t/' "$O/$mr_name.proc" >> "$ROWS" || m2_die "cannot write $ROWS"
  case $mr_rc in
    0) ;;
    1) echo "run.sh: $mr_name.ss: a check failed, see $ROWS (FAIL rows)" >&2; exit 1 ;;
    *) exit 2 ;;
  esac
}
micro_run cont $mquick
micro_run gc

if [ $micro -eq 1 ]; then
  printf 'H\tload-end\t%s\n' "$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo unknown)" \
    >> "$ROWS"
  exit 0
fi

# 2. Setup for group A. A full run should be pinned: warn if not.
if [ $M2_QUICK -eq 0 ] && [ -z "${BENCH_CPU:-}" ]; then
  echo "run.sh: warning: BENCH_CPU is not set: the runs are not pinned" >&2
  printf 'H\twarning\tBENCH_CPU not set: runs not pinned\n' >> "$ROWS"
fi
for p in $PROGS; do
  case $p in
    ''|*[!a-z0-9_-]*|-*) m2_die "bad program name: $p" ;;
  esac
  [ -d "$M2_ROOT/bench/a/$p" ] || m2_die "no bench/a/$p: make bench-import GROUP=a"
done
[ -n "${BOOT_DIR:-}" ] || m2_die "BOOT_DIR is not set (the boot store, absolute)"
[ -n "${TRUNK_OBJ:-}" ] || m2_die "TRUNK_OBJ is not set (make trunk-build's objects, absolute)"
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
div=${S4_CHECK_DIV:-10}
case $div in
  ''|*[!0-9]*|0) m2_die "S4_CHECK_DIV must be a number above 0: $div" ;;
esac
if [ -n "${S4_TICKS:-}" ]; then
  case $S4_TICKS in
    *[!0-9]*|0) m2_die "S4_TICKS must be a number above 0: $S4_TICKS" ;;
  esac
fi
mkdir -p "$R/runs" "$R/cal" "$R/count" "$R/exe" || m2_die "cannot make dirs in $R"

# 3. Build with trunk-hc. $bpin and $jobs: no quotes, on purpose
# (empty or split).
BENCH_BUILD_DIR=$R/build timeout -k 10 7200 $bpin make -s --no-print-directory \
  -C "$M2_ROOT" bench-build GROUP=a PROGS="$PROGS" SCHEME="$SCHEME" \
  BOOT_DIR="$BOOT_DIR" TRUNK_OBJ="$TRUNK_OBJ" BENCH_HC=tools/trunk-hc.sh \
  BENCH_BUILD_RUNS=1 BENCH_MODE=$bmode BENCH_OFFLINE=1 BENCH_OUT="$R/bench-out" $jobs \
  > "$O/build.log" 2>&1
rc=$?
if [ $rc -ne 0 ]; then
  echo "run.sh: build failed (status $rc), see $O/build.log:" >&2
  tail -n 20 "$O/build.log" >&2
  exit 2
fi
for p in $PROGS; do
  bt=$R/build/a/$p/build.tsv
  [ -f "$bt" ] || m2_die "no $bt after the build"
  [ -x "$R/build/a/$p/$p" ] || m2_die "no exe $R/build/a/$p/$p"
  way=$(awk -F '\t' '$1 == "I" && $4 == "rts_way" { print $5 }' "$bt")
  if [ "$way" != vhc ]; then
    echo "run.sh: $p: rts_way is '$way', want vhc (not a trunk exe?)" >&2
    exit 1
  fi
done

# 4. The hook, and each exe with it after its #! line (Note
# [Executable] in vhc/backend/link.sls). Same basename, so the
# program sees the same name. S4_TEST_NOHOOK=1: also a plain copy in
# exe-plain/, which the took-effect check and the rounds then run
# (calibration still runs the hooked one).
timeout -k 10 120 "$SCHEME" -q --script "$HERE/hook.ss" "$R/hook.so" ||
  m2_die "hook.ss failed"
for p in $PROGS; do
  src=$R/build/a/$p/$p
  mkdir -p "$R/exe/$p" || m2_die "cannot make $R/exe/$p"
  dst=$R/exe/$p/$p
  head -n 1 "$src" > "$dst" || m2_die "cannot write the #! line of $dst"
  cat "$R/hook.so" >> "$dst" || m2_die "cannot add the hook to $dst"
  tail -n +2 "$src" >> "$dst" || m2_die "cannot add the objects to $dst"
  chmod 755 "$dst" || m2_die "cannot chmod $dst"
  if [ "${S4_TEST_NOHOOK:-0}" = 1 ]; then
    mkdir -p "$R/exe-plain/$p" || m2_die "cannot make $R/exe-plain/$p"
    cp "$src" "$R/exe-plain/$p/$p" || m2_die "cannot copy $src"
  fi
done
EXE=exe

# t_run PROG TAG SPEC [COUNT [NOARM]]: one run of PROG's exe
# (R/$EXE/PROG) in its mode with S4_TIMER=SPEC (and
# S4_COUNT_OUT=COUNT, S4_NOARM=NOARM), as the runner's run_once (args,
# stdin, cwd), with +RTS -s, checked as its check_run. Sets tr_row:
# run_minus_init init mut gc rss wall cpu colls. Wall from date;
# run_minus_init takes off INIT, at most 0.5 s, as the runner
# (tools/bench-rows.awk). colls from the -s "colls" line (-1 if
# none). Exit 1 on a wrong result, 2 on a timeout, a hook error (exit
# 3) or no expected/exit.
t_run() {
  tr_p=$1 tr_t=$2 tr_spec=$3 tr_count=${4:-} tr_noarm=${5:-}
  tr_dir=$M2_ROOT/bench/a/$tr_p
  tr_mode=$bmode
  [ -n "$tr_mode" ] || tr_mode=$(awk 'NR == 1 { print $1; exit }' "$tr_dir/args")
  tr_args=$(awk -v m="$tr_mode" '$1 == m { $1 = ""; print }' "$tr_dir/args")
  tr_in=/dev/null
  if [ -f "$tr_dir/stdin.$tr_mode" ]; then
    tr_in=$tr_dir/stdin.$tr_mode
  elif [ -f "$tr_dir/stdin" ]; then
    tr_in=$tr_dir/stdin
  fi
  tr_out=$R/runs/$tr_p.$tr_t
  rm -f "$tr_out".*
  # $pin and $tr_args: no quotes, on purpose (empty or split).
  tr_t0=$(date +%s%N)
  (cd "$tr_dir" && /usr/bin/time -f '%e %M %U %S' -o "$tr_out.time" timeout -k 10 3600 \
     env S4_TIMER="$tr_spec" S4_COUNT_OUT="$tr_count" S4_NOARM="$tr_noarm" \
     $pin "$R/$EXE/$tr_p/$tr_p" +RTS "-s$tr_out.stats" -RTS $tr_args \
     < "$tr_in" > "$tr_out.stdout" 2> "$tr_out.stderr")
  tr_st=$?
  tr_t1=$(date +%s%N)
  case $tr_st in
    124|137) echo "run.sh: $tr_p $tr_t: timed out" >&2; exit 2 ;;
    3) if grep -q '^s4 hook:' "$tr_out.stderr"; then
         echo "run.sh: $tr_p $tr_t: hook error:" >&2
         cat "$tr_out.stderr" >&2
         exit 2
       fi ;;
  esac
  tr_exp=$tr_dir/expected/$tr_mode
  [ -f "$tr_exp/exit" ] || m2_die "no $tr_exp/exit"
  tr_ok=0
  [ "$tr_st" = "$(sed -n 1p "$tr_exp/exit")" ] || tr_ok=1
  cmp -s "$tr_exp/stdout" "$tr_out.stdout" || tr_ok=1
  if [ -f "$tr_exp/stderr" ]; then
    cmp -s "$tr_exp/stderr" "$tr_out.stderr" || tr_ok=1
  elif [ -s "$tr_out.stderr" ]; then
    tr_ok=1
  fi
  if [ $tr_ok -ne 0 ]; then
    echo "run.sh: $tr_p $tr_t: exit $tr_st or output not as expected/$tr_mode," \
      "see $tr_out.*" >&2
    exit 1
  fi
  # The -s lines: "  INIT    time    0.012s  (  0.262s elapsed)".
  tr_row=$(awk -v t0="$tr_t0" -v t1="$tr_t1" -v tf="$tr_out.time" '
    function el(s) { sub(/.*\( */, "", s); sub(/s elapsed\).*/, "", s); return s + 0 }
    /^ *INIT +time/ { init = el($0); fi = 1 }
    /^ *MUT +time/ { mut = el($0); fm = 1 }
    /^ *GC +time/ { gc = el($0); fg = 1 }
    / colls,/ { for (i = 1; i < NF; i++) if ($(i + 1) == "colls,") colls = $i }
    END {
      if (colls == "") colls = -1
      if (!(fi && fm && fg)) exit 1
      if ((getline tl < tf) <= 0) exit 1
      split(tl, a, " ")
      wall = (t1 - t0) / 1e9
      rmi = wall - (init < 0.5 ? init : 0.5)
      if (rmi < 0) rmi = 0
      printf "%.3f\t%.3f\t%.3f\t%.3f\t%s\t%.3f\t%.2f\t%s\n", rmi, init, mut, gc, a[2], wall,
        a[3] + a[4], colls
    }' "$tr_out.stats") || m2_die "$tr_p $tr_t: no INIT, MUT or GC line in $tr_out.stats"
}

# 5. Calibration, untimed. cal: ticks per ms (of wall between the
# first and the last expiry, and of that less the run's GC time).
# N = ticks/ms of the first program in PROGS (anna in the full run)
# times 20. Then slices at N: ms per slice and the deepest stack.
for p in $PROGS; do
  t_run "$p" cal "cal:100000:$R/cal/$p.cal"
  [ -s "$R/cal/$p.cal" ] || m2_die "$p: no calibration output (hook missing?)"
  echo "$tr_row" > "$R/cal/$p.row" || m2_die "cannot write $R/cal/$p.row"
done
first=$(set -- $PROGS; echo "$1")
if [ -n "${S4_TICKS:-}" ]; then
  N=$S4_TICKS
  nsrc="S4_TICKS"
else
  N=$(awk '{ if ($2 > 0) printf "%d\n", $1 / ($2 / 1e6) * 20 + 0.5; else print 0 }' \
        "$R/cal/$first.cal")
  nsrc="calibrated on $first"
fi
case $N in
  ''|*[!0-9]*|0) m2_die "no usable N from $R/cal/$first.cal (program too short?)" ;;
esac
NC=$((N / div))
[ "$NC" -gt 0 ] || NC=1
printf 'H\tticks\t%s\t%s\n' "$N" "$nsrc" >> "$ROWS"
printf 'H\tcheck-ticks\t%s\tN/%s\n' "$NC" "$div" >> "$ROWS"
for p in $PROGS; do
  t_run "$p" slices "slices:$N:$R/cal/$p.slices"
  [ -s "$R/cal/$p.slices" ] || m2_die "$p: no slices output"
  # C prog ticks_ms ticks_ms_mut slices slice_min slice_med slice_p90
  # slice_max stack_words_max segs_max
  awk -v p="$p" -v gc="$(cut -f4 "$R/cal/$p.row")" '
    FILENAME ~ /\.cal$/ { t = $1; e = $2 / 1e6 }
    FILENAME ~ /\.slices$/ { s = $0 }
    END {
      tm = (e > 0) ? t / e : 0
      em = e - gc * 1000
      tmm = (em > 0) ? t / em : 0
      n = split(s, a, " ")
      printf "C\t%s\t%.1f\t%.1f", p, tm, tmm
      for (i = 1; i <= n; i++) printf "\t%s", a[i]
      printf "\n"
    }' "$R/cal/$p.cal" "$R/cal/$p.slices" >> "$ROWS" || m2_die "cannot write $ROWS"
done

# spec CONFIG: its S4_TIMER.
spec() {
  case $1 in
    base) echo "" ;;
    arm) echo "arm:$N" ;;
    clock) echo "clock:$NC:20" ;;
    link) echo "link:$NC:20" ;;
    walk) echo "walk:$NC:20" ;;
  esac
}

# 6. Took effect: one run per config and program, with counts. The
# hook must be in (base writes its count file too). arm, clock, link
# and walk must have expiries, at a rate in a band: arm 0.5x to 2x of
# run / (ms per slice at N), the others the same times S4_CHECK_DIV.
# The band is checked when 10 or more expiries are expected (the C
# row's median slice is 0 when the slices run had under 2 expiries).
# clock, link and walk need a new slice when the run is over 50 ms (a
# margin over the 20 ms slice). Else exit 2.
[ "${S4_TEST_NOHOOK:-0}" != 1 ] || EXE=exe-plain
noarm=
[ "${S4_TEST_NOARM:-0}" != 1 ] || noarm=1
for p in $PROGS; do
  slice_ms=$(awk '{ print $3 }' "$R/cal/$p.slices")
  for c in $CONFIGS; do
    cf=$R/count/$p.$c
    t_run "$p" "te-$c" "$(spec $c)" "$cf" "$noarm"
    [ -s "$cf" ] || m2_die "$p $c did not take effect: no count file (no hook in the exe?)"
    te_e=$(awk '{ print $2 }' "$cf")
    te_s=$(awk '{ print $4 }' "$cf")
    te_rmi=$(echo "$tr_row" | cut -f1)
    case $c in
      base) te_mul=0 ;;
      arm) te_mul=1 ;;
      *) te_mul=$div ;;
    esac
    te_want=$(awk -v r="$te_rmi" -v s="$slice_ms" -v m="$te_mul" \
                'BEGIN { if (s > 0) printf "%.1f\n", r * 1000 / s * m; else print 0 }')
    printf 'H\tcount-%s-%s\texpiries %s (want about %s) switches %s run %s s\n' \
      "$p" "$c" "$te_e" "$te_want" "$te_s" "$te_rmi" >> "$ROWS"
    [ "$c" = base ] && continue
    [ "$te_e" -gt 0 ] || m2_die "$p $c did not take effect: no expiry"
    if ! awk -v e="$te_e" -v w="$te_want" \
           'BEGIN { exit !(w < 10 || (e >= w / 2 && e <= w * 2)) }'; then
      m2_die "$p $c: $te_e expiries, want $te_want (0.5x to 2x)"
    fi
    if [ "$c" != arm ] && awk -v r="$te_rmi" 'BEGIN { exit !(r > 0.05) }'; then
      [ "$te_s" -gt 0 ] || m2_die "$p $c did not take effect: no new slice in $te_rmi s"
    fi
  done
done

# rot K LIST...: LIST rotated left by K.
rot() {
  rot_k=$1
  shift
  while [ "$rot_k" -gt 0 ]; do
    rot_x=$1
    shift
    set -- "$@" "$rot_x"
    rot_k=$((rot_k - 1))
  done
  echo "$*"
}

# 7. The runs. One warm-up per program and config (not in quick).
# Then wait for a quiet machine (S4_LOAD_WAIT) and log the load. Then
# the rounds, the config order rotated each round.
ncfg=$(set -- $CONFIGS; echo $#)
if [ $warm -eq 1 ]; then
  for p in $PROGS; do
    for c in $CONFIGS; do
      t_run "$p" "w-$c" "$(spec $c)"
    done
  done
fi
waited=0
while :; do
  load=$(cut -d' ' -f1 /proc/loadavg 2>/dev/null || echo unknown)
  case $load in
    0.*) break ;;
  esac
  [ "$waited" -lt "$loadwait" ] || break
  sleep 30
  waited=$((waited + 30))
done
printf 'H\tload-rounds\t%s\twaited %s s\n' "$load" "$waited" >> "$ROWS"
case $load in
  0.*) ;;
  *) echo "run.sh: warning: load is $load at the rounds (waited $waited s)" >&2 ;;
esac
i=1
while [ $i -le "$rounds" ]; do
  order=$(rot $(((i - 1) % ncfg)) $CONFIGS)
  for p in $PROGS; do
    for c in $order; do
      t_run "$p" "$c.$i" "$(spec $c)"
      printf 'T\t%s\t%s\t%s\t%s\n' "$p" "$c" "$i" "$tr_row" >> "$ROWS" ||
        m2_die "cannot write $ROWS"
    done
  done
  i=$((i + 1))
done

# 8. Stats, effect, verdict, and the table.
awk -v what=rows -f "$HERE/rows.awk" "$ROWS" > "$O/rows" || m2_die "rows.awk failed"
cat "$O/rows" >> "$ROWS" || m2_die "cannot write $ROWS"
awk -v what=table -f "$HERE/rows.awk" "$ROWS" > "$R/table.md" ||
  m2_die "rows.awk failed (table)"
printf 'H\tload-end\t%s\n' "$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo unknown)" \
  >> "$ROWS"
exit 0
