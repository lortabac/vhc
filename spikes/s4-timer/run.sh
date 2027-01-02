#!/bin/sh
# Spike S4: the cost of the shipped timer on group A (M4/S07.T02; spec
# §13 S4, D267, D270). It first ran in M4/S01.T01 with a hook that set
# its own timer: that mode is at 99d9182. The micro parts (walk of a
# call/1cc continuation, collect in the collect-request-handler; D93,
# D125, D108) are still here. Not in the build, not in ci. See
# README.md.
#
# Usage: run.sh [--quick] [--micro] [--rounds N] [--mode norm|measured]
#               SCHEME R [CONFIG...]
#   SCHEME   the Chez binary (absolute)
#   R        absolute dir outside the repo. Fresh, or one this script
#            used before (it has R/s4-timer): then its old results are
#            removed. We write only there: build/ (BENCH_BUILD_DIR),
#            bench-out/ (BENCH_OUT), exe-count/ (the exes with the
#            count hook), count/ (took-effect counts), runs/ (each
#            run's -s, outputs, time), out/ (logs), count.so,
#            timer.tsv, table.md
#   CONFIG   off on nok (default: all). off is always run. on decides
#            D267; nok is for information. The flags go in the +RTS
#            block of each run:
#              off    -C1000000 -K0: a slice of 10^6 s (still armed),
#                     no -K walk
#              on     none: the shipped defaults (20 ms, -K on)
#              nok    -K0: the timer as shipped, no -K walk
#            base arm clock link walk are the M4/S01 hook configs:
#            refused (see 99d9182).
#   --micro  only cont.ss and gc.ss (parts 3 and 4). Needs no
#            BOOT_DIR, TRUNK_OBJ or bench/a. About a second.
#   --quick  rewrite in norm mode, 2 rounds, no warm-up, all configs,
#            micro with fewer repetitions. For a check of the script.
#   --mode   the programs' mode: measured (their first args line,
#            slow; the default) or norm (default with --quick)
#   --rounds N  rounds (default 12, four rotations of 3 configs;
#            quick 2)
# Env:
#   BOOT_DIR       the boot store (absolute; not for --micro)
#   TRUNK_OBJ      the objects of make trunk-build (absolute; not for
#                  --micro). A worktree passes its own.
#   BENCH_CPU      pins every run (taskset -c N)
#   S2_BUILD_CPUS  pins the build (a taskset list; s2-trunk's name, so
#                  m4-reference.sh's env carries over)
#   BENCH_JOBS     passed to bench-build if set
#   S4_PROGS       the programs (default the five; quick rewrite)
#   S4_LOAD_WAIT   before the rounds, wait up to this many seconds
#                  for the 1-minute load to go under 1 (polls every
#                  30 s; default 1200, quick 0). Then go on anyway.
#   S4_TEST_NOHOOK=1  the took-effect runs use the plain exe, so no
#                  count file. Only to test the check: exit 2.
#   S4_TEST_BADLIB=1  the hook asks for a library that is not there,
#                  so it fails at exit (exit 3). Only to test the
#                  check: exit 2.
#   S4_TEST_WRONG=CONFIG  that config's took-effect run gets other
#                  flags (off gets on's, on gets off's, nok gets
#                  on's). Only to test the check: exit 2.
#   S4_TIMER, S4_TICKS, S4_CHECK_DIV, S4_TEST_NOARM: the M4/S01 knobs.
#                  Refused if set.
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
unset S4_COUNT_OUT

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$(CDPATH= cd -- "$HERE/../m2-bench" && pwd -P)
. "$M2_BENCH/common.sh"

hookmode="needs the hook mode: run.sh/hook.ss at 99d9182 (rows.awk's IQR at acff914)"
for v in S4_TIMER S4_TICKS S4_CHECK_DIV S4_TEST_NOARM; do
  if eval "[ -n \"\${$v+x}\" ]"; then
    m2_die "$v is set: it $hookmode"
  fi
done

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
[ $# -gt 0 ] || set -- off on nok
CONFIGS=off
for c in "$@"; do
  case $c in
    off) continue ;;
    on|nok) ;;
    base|arm|clock|link|walk) m2_die "config $c $hookmode" ;;
    *) m2_die "unknown config: $c (off, on or nok)" ;;
  esac
  case " $CONFIGS " in
    *" $c "*) m2_die "config listed twice: $c" ;;
  esac
  CONFIGS="$CONFIGS $c"
done
wrong=${S4_TEST_WRONG:-}
case $wrong in
  ''|off|on|nok) ;;
  *) m2_die "S4_TEST_WRONG must be off, on or nok: $wrong" ;;
esac

if [ $M2_QUICK -eq 1 ]; then
  [ -n "$mode" ] || mode=norm
  [ -n "$rounds" ] || rounds=2
  warm=0
  PROGS=${S4_PROGS:-rewrite}
  mquick=quick
  loadwait=${S4_LOAD_WAIT:-0}
else
  [ -n "$mode" ] || mode=measured
  [ -n "$rounds" ] || rounds=12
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

# R: fresh, or ours. Ours: the old results go (the M4/S01 ones too).
if [ -f "$R/s4-timer" ]; then
  rm -rf "$R/build" "$R/bench-out" "$R/exe-count" "$R/count" "$R/runs" \
    "$R/timer.tsv" "$R/table.md" "$R/count.so" \
    "$R/exe" "$R/exe-plain" "$R/cal" "$R/hook.so" || m2_die "cannot clean $R"
  find "$O" -mindepth 1 -maxdepth 1 -exec rm -rf {} + || m2_die "cannot clean $O"
else
  for d in build bench-out exe-count count runs count.so timer.tsv table.md; do
    [ ! -e "$R/$d" ] || m2_die "R is not fresh and not ours: $R/$d exists"
  done
  echo "s4-timer" > "$R/s4-timer" || m2_die "cannot write $R/s4-timer"
fi

# flags CONFIG: its RTS flags.
flags() {
  case $1 in
    off) echo "-C1000000 -K0" ;;
    on) echo "" ;;
    nok) echo "-K0" ;;
  esac
}

# te_flags CONFIG: the flags of its took-effect run. With
# S4_TEST_WRONG=CONFIG they are wrong on purpose.
te_flags() {
  if [ "$1" = "$wrong" ]; then
    case $1 in
      off) flags on ;;
      on) flags off ;;
      nok) flags on ;;
    esac
  else
    flags "$1"
  fi
}

ROWS=$R/timer.tsv
{
  m2_h_rows spikes/s4-timer/run.sh
  printf 'H\tmicro-only\t%s\n' "$micro"
  if [ $micro -eq 0 ]; then
    printf 'H\tmode-timer\tshipped\n'
    printf 'H\tboot-dir\t%s\n' "${BOOT_DIR:-}"
    printf 'H\ttrunk-obj\t%s\n' "${TRUNK_OBJ:-}"
    printf 'H\tprogs\t%s\n' "$PROGS"
    printf 'H\tmode\t%s\n' "$mode"
    printf 'H\trounds\t%s\n' "$rounds"
    printf 'H\twarm-up\t%s\n' "$warm"
    printf 'H\tconfigs\t%s\n' "$CONFIGS"
    for c in $CONFIGS; do
      printf 'H\tflags-%s\t%s\n' "$c" "$(flags "$c")"
    done
    printf 'H\tbuild-cpus\t%s\n' "${S2_BUILD_CPUS:-any}"
    printf 'H\tnohook-test\t%s\n' "${S4_TEST_NOHOOK:-0}"
    printf 'H\tbadlib-test\t%s\n' "${S4_TEST_BADLIB:-0}"
    printf 'H\twrong-test\t%s\n' "${wrong:-none}"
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
  # The flags go in the run's own +RTS block: the args must have none.
  if grep -q -e '+RTS' -e '-RTS' "$M2_ROOT/bench/a/$p/args"; then
    m2_die "$p: its args have RTS flags"
  fi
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
mkdir -p "$R/runs" "$R/count" "$R/exe-count" || m2_die "cannot make dirs in $R"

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

# 4. The count hook, and a copy of each exe with it after its #! line
# (Note [Executable] in vhc/backend/link.sls). Same basename, so the
# program sees the same name. Only the took-effect runs use the copy;
# the warm-up and the rounds run the bench-build exe as it is.
timeout -k 10 120 "$SCHEME" -q --script "$HERE/count.ss" "$R/count.so" ||
  m2_die "count.ss failed"
for p in $PROGS; do
  src=$R/build/a/$p/$p
  mkdir -p "$R/exe-count/$p" || m2_die "cannot make $R/exe-count/$p"
  dst=$R/exe-count/$p/$p
  head -n 1 "$src" > "$dst" || m2_die "cannot write the #! line of $dst"
  cat "$R/count.so" >> "$dst" || m2_die "cannot add the hook to $dst"
  tail -n +2 "$src" >> "$dst" || m2_die "cannot add the objects to $dst"
  chmod 755 "$dst" || m2_die "cannot chmod $dst"
done

# t_run PROG TAG FLAGS EXE [COUNT]: one run of EXE in PROG's mode with
# the RTS FLAGS (and S4_COUNT_OUT=COUNT), as the runner's run_once
# (args, stdin, cwd), with +RTS -s FLAGS -RTS, checked as its
# check_run. Sets tr_row: run_minus_init init mut gc rss wall cpu
# colls. Wall from date; run_minus_init takes off INIT, at most 0.5 s,
# as the runner (tools/bench-rows.awk). colls from the -s "colls" line
# (-1 if none). The -s file's first line has the RTS args: after the
# -s one they must be FLAGS, so the flags reached the exe. Exit 1 on a
# wrong result, 2 on a timeout, a hook error (exit 3 with "s4
# hook:"), flags not seen, or no expected/exit.
t_run() {
  tr_p=$1 tr_t=$2 tr_flags=$3 tr_exe=$4 tr_count=${5:-}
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
  # $pin, $tr_flags and $tr_args: no quotes, on purpose (empty or
  # split).
  tr_t0=$(date +%s%N)
  (cd "$tr_dir" && /usr/bin/time -f '%e %M %U %S' -o "$tr_out.time" timeout -k 10 3600 \
     env S4_COUNT_OUT="$tr_count" \
     $pin "$tr_exe" +RTS "-s$tr_out.stats" $tr_flags -RTS $tr_args \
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
  # The first -s line: "'EXE' 'ARG' ... +RTS '-sFILE' 'FLAG' ...". No
  # quote in our paths (m2_check_dir).
  tr_got=$(sed -n "1{s/^.* +RTS '-s[^']*'//;s/ *\$//;p;}" "$tr_out.stats")
  tr_want=
  for tr_f in $tr_flags; do
    tr_want="$tr_want '$tr_f'"
  done
  [ "$tr_got" = "$tr_want" ] ||
    m2_die "$tr_p $tr_t: the -s file says RTS flags [$tr_got], want [$tr_want]"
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

# 5. Took effect: one run per config and program, on the count copy
# (S4_TEST_NOHOOK=1: on the plain exe). Each must write its count
# file. Then (README.md, "Took effect"):
#   all  prims-variant internal (portable has no -K walk, so on
#        would be nok)
#   off  quantum at least 10^15 ns, stack-limit 0, at most 3
#        expiries, checks 0
#   on   quantum 20000000, stack-limit above 0, expiries 0.5x to 2x
#        of MUT x 50 when 10 or more are expected
#   nok  quantum 20000000, stack-limit 0, the same band, checks 0
# Else exit 2, with the config named. One N row per run.
te_exe=exe-count
[ "${S4_TEST_NOHOOK:-0}" != 1 ] || te_exe=build/a
for p in $PROGS; do
  for c in $CONFIGS; do
    cf=$R/count/$p.$c
    t_run "$p" "te-$c" "$(te_flags $c)" "$R/$te_exe/$p/$p" "$cf"
    [ -s "$cf" ] || m2_die "$p $c did not take effect: no count file (no hook in the exe?)"
    # "expiries E switches S checks C quantum Q stack-limit W
    # tick-rate T walk-hops H prims-variant V": the values, in that
    # order.
    te_vals=$(awk '
      NF == 16 && $1 == "expiries" && $3 == "switches" && $5 == "checks" &&
      $7 == "quantum" && $9 == "stack-limit" && $11 == "tick-rate" &&
      $13 == "walk-hops" && $15 == "prims-variant" {
        print $2, $4, $6, $8, $10, $12, $14, $16; ok = 1 }
      END { exit !ok }' "$cf") ||
      m2_die "$p $c did not take effect: bad count file $cf"
    set -- $te_vals
    te_e=$1 te_s=$2 te_k=$3 te_q=$4 te_w=$5 te_t=$6 te_h=$7 te_v=$8
    for x in "$te_e" "$te_s" "$te_k" "$te_q" "$te_w" "$te_h"; do
      case $x in
        ''|*[!0-9]*) m2_die "$p $c did not take effect: not a count in $cf: $x" ;;
      esac
    done
    te_mut=$(echo "$tr_row" | cut -f3)
    printf 'N\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$p" "$c" "$te_e" "$te_s" \
      "$te_k" "$te_q" "$te_w" "$te_t" "$te_h" "$te_mut" "$te_v" >> "$ROWS" ||
      m2_die "cannot write $ROWS"
    te_want=$(awk -v m="$te_mut" 'BEGIN { printf "%.1f\n", m * 50 }')
    printf 'H\tcount-%s-%s\texpiries %s (want %s) checks %s quantum %s stack-limit %s\n' \
      "$p" "$c" "$te_e" "$([ "$c" = off ] && echo "at most 3" || echo "about $te_want")" \
      "$te_k" "$te_q" "$te_w" >> "$ROWS"
    te_bad=
    [ "$te_v" = internal ] || te_bad="prims-variant $te_v, want internal"
    case $c in
      off)
        awk -v q="$te_q" 'BEGIN { exit !(q >= 1e15) }' ||
          te_bad="${te_bad:+$te_bad; }quantum $te_q, want at least 10^15"
        [ "$te_w" -eq 0 ] || te_bad="${te_bad:+$te_bad; }stack-limit $te_w, want 0"
        [ "$te_e" -le 3 ] || te_bad="${te_bad:+$te_bad; }$te_e expiries, want at most 3"
        [ "$te_k" -eq 0 ] || te_bad="${te_bad:+$te_bad; }$te_k checks, want 0"
        ;;
      on|nok)
        [ "$te_q" = 20000000 ] || te_bad="${te_bad:+$te_bad; }quantum $te_q, want 20000000"
        if [ "$c" = on ]; then
          [ "$te_w" -gt 0 ] || te_bad="${te_bad:+$te_bad; }stack-limit 0, want above 0"
        else
          [ "$te_w" -eq 0 ] || te_bad="${te_bad:+$te_bad; }stack-limit $te_w, want 0"
          [ "$te_k" -eq 0 ] || te_bad="${te_bad:+$te_bad; }$te_k checks, want 0"
        fi
        if ! awk -v e="$te_e" -v w="$te_want" \
               'BEGIN { exit !(w < 10 || (e >= w / 2 && e <= w * 2)) }'; then
          te_bad="${te_bad:+$te_bad; }$te_e expiries, want $te_want (0.5x to 2x)"
        fi
        ;;
    esac
    [ -z "$te_bad" ] || m2_die "$p $c did not take effect: $te_bad"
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

# 6. The runs, on the bench-build exe. One warm-up per program and
# config (not in quick). Then wait for a quiet machine (S4_LOAD_WAIT)
# and log the load. Then the rounds, the config order rotated each
# round.
ncfg=$(set -- $CONFIGS; echo $#)
if [ $warm -eq 1 ]; then
  for p in $PROGS; do
    for c in $CONFIGS; do
      t_run "$p" "w-$c" "$(flags $c)" "$R/build/a/$p/$p"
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
      t_run "$p" "$c.$i" "$(flags $c)" "$R/build/a/$p/$p"
      printf 'T\t%s\t%s\t%s\t%s\n' "$p" "$c" "$i" "$tr_row" >> "$ROWS" ||
        m2_die "cannot write $ROWS"
    done
  done
  i=$((i + 1))
done

# 7. Stats, effect, verdict, and the table. off is the base; on
# decides.
awk -v what=rows -v base=off -v decides=on -f "$HERE/rows.awk" "$ROWS" > "$O/rows" ||
  m2_die "rows.awk failed"
cat "$O/rows" >> "$ROWS" || m2_die "cannot write $ROWS"
awk -v what=table -v base=off -v decides=on -f "$HERE/rows.awk" "$ROWS" > "$R/table.md" ||
  m2_die "rows.awk failed (table)"
printf 'H\tload-end\t%s\n' "$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo unknown)" \
  >> "$ROWS"
exit 0
