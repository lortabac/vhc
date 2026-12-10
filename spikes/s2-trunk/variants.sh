#!/bin/sh
# Spike S2, M3 part (S07.T06): group A on runtime variants, §14 items
# 33 and 36. One scratch trunk root per variant (trunk-root.sh), the
# programs built against each, then run round by round, every root
# once per program and round, the root order rotated each round. Not
# in the build, not in ci. See README.md, "Variants (T06)".
#
# Usage: variants.sh [--quick] [--mode norm|measured] [--rounds N]
#                    SCHEME R [VARIANT...]
#   SCHEME   the Chez binary (absolute)
#   R        absolute dir outside the repo. Fresh, or one this script
#            used before (it has R/s2-variants): then the roots are
#            kept (reused when current) and the rest is made again.
#            We write only there: root-V/ (the trunk roots), out-V/
#            (BENCH_OUT), build-V/ (BENCH_BUILD_DIR), nowrap-src/,
#            runs/ (each run's -s, outputs, time), out/ (logs),
#            variants.tsv, table.md
#   VARIANT  l3 (runtime at level 3), s40 (runtime at
#            cp0-score-limit 40), nowrap (S3's nowrap Int# + - body,
#            at score 40). Default l3. l2 (today's runtime, built the
#            same way) is always built: the baseline.
#   --quick  rewrite (veritas when nowrap is listed) in norm mode, 2
#            rounds, no warm-up. For agents: about 1 min per fresh
#            root, then under a minute of runs.
#   --mode   the programs' mode: measured (their first args line,
#            slow; the default) or norm (default with --quick)
#   --rounds N  rounds (default 5; quick 2)
# Env:
#   BOOT_DIR       the boot store (absolute, required)
#   BENCH_CPU      pins the runs (taskset -c N)
#   S2_BUILD_CPUS  pins the root and program builds (a taskset list)
#   BENCH_JOBS     passed to bench-build if set
#   S2_PROGS       the programs (default the five; quick above)
#   GHC            the 9.14.1 compiler (default ghc)
#   S2_TEST_L3_ROOT  only to test the l3 check (see took_effect)
# stdout: nothing; rows in R/variants.tsv, the table in R/table.md.
# Exit 0 ok; 1 wrong result (a run's exit or output is not expected/,
# a rts_way not vhc, nowrap's edge test fails); 2 anything else
# (setup, a root or build failure, a timeout, a variant that did not
# take effect: S3's inline probe, see took_effect). The no-new-files
# guard runs on every exit path.
set -u
LC_ALL=C
export LC_ALL
unset CABAL_DIR GHC_ENVIRONMENT GHCRTS GHC_PACKAGE_PATH
unset BENCH_HC BENCH_HC_OPTS BENCH_RUN_PREFIX BENCH_ROOT BENCH_TIMEOUT

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$(CDPATH= cd -- "$HERE/../m2-bench" && pwd -P)
S3=$(CDPATH= cd -- "$HERE/../s3-int64" && pwd -P)
. "$M2_BENCH/common.sh"

usage="usage: variants.sh [--quick] [--mode norm|measured] [--rounds N] SCHEME R [VARIANT...]"
M2_QUICK=0
mode=
rounds=
while [ $# -gt 0 ]; do
  case $1 in
    --quick) M2_QUICK=1; shift ;;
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
[ $# -gt 0 ] || set -- l3
VARS=
for v in "$@"; do
  case $v in
    l3|s40|nowrap) ;;
    *) m2_die "unknown variant: $v (l3, s40 or nowrap)" ;;
  esac
  case " $VARS " in
    *" $v "*) m2_die "variant listed twice: $v" ;;
  esac
  VARS="$VARS $v"
done
ALL="l2$VARS"
has_nowrap=0
case " $VARS " in
  *" nowrap "*) has_nowrap=1 ;;
esac

if [ $M2_QUICK -eq 1 ]; then
  [ -n "$mode" ] || mode=norm
  [ -n "$rounds" ] || rounds=2
  warm=0
  if [ $has_nowrap -eq 1 ]; then
    PROGS=${S2_PROGS:-veritas}
  else
    PROGS=${S2_PROGS:-rewrite}
  fi
else
  [ -n "$mode" ] || mode=measured
  [ -n "$rounds" ] || rounds=5
  warm=1
  PROGS=${S2_PROGS:-anna infer prolog rewrite veritas}
fi
# bench-build's BENCH_MODE: empty is each program's measured mode.
bmode=
[ "$mode" = measured ] || bmode=$mode
for p in $PROGS; do
  case $p in
    ''|*[!a-z0-9_-]*|-*) m2_die "bad program name: $p" ;;
  esac
  [ -d "$M2_ROOT/bench/a/$p" ] || m2_die "no bench/a/$p: make bench-import GROUP=a"
done

[ -n "${BOOT_DIR:-}" ] || m2_die "BOOT_DIR is not set (the boot store, absolute)"
case $BOOT_DIR in
  /*) ;;
  *) m2_die "BOOT_DIR must be absolute: $BOOT_DIR" ;;
esac
[ -d "$BOOT_DIR/core" ] || m2_die "no $BOOT_DIR/core"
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

# R: fresh, or ours. Ours: everything but the roots is made again.
if [ -f "$R/s2-variants" ]; then
  for v in l2 l3 s40 nowrap; do
    rm -rf "$R/out-$v" "$R/build-$v" || m2_die "cannot clean $R"
  done
  rm -rf "$R/runs" "$R/nowrap-src" "$R/variants.tsv" "$R/table.md" ||
    m2_die "cannot clean $R"
  find "$O" -mindepth 1 -maxdepth 1 -exec rm -rf {} + || m2_die "cannot clean $O"
else
  for d in runs nowrap-src variants.tsv build-l2 out-l2 root-l2; do
    [ ! -e "$R/$d" ] || m2_die "R is not fresh and not ours: $R/$d exists"
  done
  echo "s2-variants" > "$R/s2-variants" || m2_die "cannot write $R/s2-variants"
fi
mkdir -p "$R/runs" || m2_die "cannot make $R/runs"

ROWS=$R/variants.tsv
{
  m2_h_rows spikes/s2-trunk/variants.sh
  printf 'H\tboot-dir\t%s\n' "$BOOT_DIR"
  printf 'H\tvariants\t%s\n' "$ALL"
  printf 'H\tprogs\t%s\n' "$PROGS"
  printf 'H\tmode\t%s\n' "$mode"
  printf 'H\trounds\t%s\n' "$rounds"
  printf 'H\twarm-up\t%s\n' "$warm"
  printf 'H\tbuild-cpus\t%s\n' "${S2_BUILD_CPUS:-any}"
} > "$ROWS" || m2_die "cannot write $ROWS"

# nowrap's primops-int.sls, made now from the repo's (the committed
# S3 copy is older than the carry and bit primops).
if [ $has_nowrap -eq 1 ]; then
  mkdir -p "$R/nowrap-src/runtime" || m2_die "cannot make $R/nowrap-src"
  timeout -k 10 120 "$SCHEME" -q --script "$S3/variants/rt-edit.ss" nowrap \
    "$M2_ROOT/vhc/runtime/primops-int.sls" "$R/nowrap-src/runtime/primops-int.sls" ||
    m2_die "rt-edit.ss nowrap failed"
fi

# The runtime .so bytes of root F (as runtime-obj.sh's row). Info
# only: a .so's size moves a little between builds of the same source.
rt_bytes() {
  find "$1/build/obj/vhc/runtime.so" "$1/build/obj/vhc/runtime" \
    "$1/build/gen/vhc/runtime" -name '*.so' -exec cat {} + | wc -c
}

# probe V F: S3's probe-inline.ss (the nowrap ops) against root F, into
# $O/probe.V. Its "V lN calls: (...)" lines list the primops-int
# exports that stay calls at level N; its expansions show how + and -
# inline at level 3.
probe() {
  pb_y=$(sed -n 's/^ychr dir: //p' "$2/build/.toolchain" | head -n 1)
  pb_l="$2::$2/build/obj:$2/build/gen:$pb_y/scheme::$2/build/ychr-rt"
  timeout -k 10 300 "$SCHEME" -q --libdirs "$pb_l" --libexts .sls \
    --script "$S3/probe-inline.ss" "$1" nowrap > "$O/probe.$1" 2>&1 ||
    m2_die "probe-inline.ss failed on $1, see $O/probe.$1"
}

# ncalls V N: how many exports stay calls at level N in V's probe.
ncalls() {
  sed -n "s/^$1 l$2 calls: (\\(.*\\))\$/\\1/p" "$O/probe.$1" | wc -w
}

# count V TEXT: how often TEXT is in V's probe.
count() {
  grep -o -F -- "$2" "$O/probe.$1" | wc -l
}

# took_effect V: did V's runtime build as asked? Against l2's probe
# (probed first). In the expansions, a level-2 runtime keeps checked
# #2% calls (fixnum?, +): l3 has none. At score 40 more exports inline
# (carry ops, Word2 ops, left and logical shifts): s40 and nowrap
# have fewer calls than l2 at both levels. nowrap's + and - have the
# no-wrap branch ($fxx+, $fxx-). Exit 2 if not.
# S2_TEST_L3_ROOT (a root dir): probe it in place of root-l3. Only to
# test this check (point it at root-l2: exit 2).
took_effect() {
  te_v=$1
  te_f=$R/root-$te_v
  [ "$te_v" != l3 ] || te_f=${S2_TEST_L3_ROOT:-$te_f}
  probe "$te_v" "$te_f"
  te_2=$(count "$te_v" '#2%')
  te_c2=$(ncalls "$te_v" 2)
  te_c3=$(ncalls "$te_v" 3)
  printf 'H\tprobe-%s\t#2%%: %s, calls l2: %s, l3: %s\n' "$te_v" "$te_2" "$te_c2" \
    "$te_c3" >> "$ROWS" || m2_die "cannot write $ROWS"
  case $te_v in
    l2)
      [ "$te_2" -gt 0 ] && [ "$te_c2" -gt 0 ] ||
        m2_die "l2's probe has no #2% or no calls: the checks can't work, see $O/probe.l2" ;;
    l3)
      [ "$te_2" -eq 0 ] ||
        m2_die "l3 did not take effect: #2% in its expansions, see $O/probe.l3" ;;
    s40|nowrap)
      [ "$te_c2" -lt "$l2_c2" ] && [ "$te_c3" -lt "$l2_c3" ] ||
        m2_die "$te_v did not take effect: not fewer calls than l2, see $O/probe.$te_v" ;;
  esac
  [ "$te_v" != l2 ] || { l2_c2=$te_c2; l2_c3=$te_c3; }
  [ "$te_v" = nowrap ] || return 0
  grep -q '^nowrap all-inlined: yes$' "$O/probe.nowrap" ||
    m2_die "nowrap did not take effect: + or - is a call, see $O/probe.nowrap"
  [ "$(count nowrap '$fxx+')" -gt 0 ] && [ "$(count nowrap '$fxx-')" -gt 0 ] ||
    m2_die "nowrap did not take effect: no \$fxx+ or \$fxx-, see $O/probe.nowrap"
  # The 64-bit wrap on edge values, at level 3 (S3's edge test).
  timeout -k 10 300 "$SCHEME" -q --libdirs "$pb_l" --libexts .sls --optimize-level 3 \
    --script "$S3/edge-test.ss" nowrap > "$O/edge.nowrap" 2>&1
  te_rc=$?
  case $te_rc in
    0) ;;
    1) echo "variants.sh: nowrap: edge test failed, see $O/edge.nowrap" >&2; exit 1 ;;
    *) m2_die "edge-test.ss: exit $te_rc, see $O/edge.nowrap" ;;
  esac
  printf 'H\tedge-test\t%s\n' "$(cat "$O/edge.nowrap")" >> "$ROWS" ||
    m2_die "cannot write $ROWS"
}

# 1. Per variant, one at a time: the root, the took-effect checks,
# then the programs. $bpin and $jobs: no quotes, on purpose (empty or
# split).
for v in $ALL; do
  F=$R/root-$v
  case $v in
    l2) set -- ;;
    l3) set -- --level 3 ;;
    s40) set -- --build-wrapper "$HERE/build-score40.ss" ;;
    nowrap) set -- --runtime-src "$R/nowrap-src" --build-wrapper "$HERE/build-score40.ss" ;;
  esac
  if ! $bpin sh "$HERE/trunk-root.sh" "$SCHEME" "$F" "$@" > "$O/root-$v.log" 2>&1; then
    cat "$O/root-$v.log" >&2
    m2_die "trunk-root.sh failed for $v"
  fi
  {
    printf 'H\troot-%s\t%s %s\n' "$v" "$F" "${*:--}"
    printf 'H\trt-bytes-%s\t%s\n' "$v" "$(rt_bytes "$F")"
  } >> "$ROWS" || m2_die "cannot write $ROWS"
  took_effect "$v"
  BENCH_BUILD_DIR=$R/build-$v timeout -k 10 7200 $bpin make -s --no-print-directory \
    -C "$M2_ROOT" bench-build GROUP=a PROGS="$PROGS" SCHEME="$F/scheme" \
    BOOT_DIR="$BOOT_DIR" TRUNK_OBJ="$F/trunk-obj" BENCH_HC="$F/tools/trunk-hc.sh" \
    BENCH_BUILD_RUNS=1 BENCH_MODE=$bmode BENCH_OFFLINE=1 BENCH_OUT="$R/out-$v" $jobs \
    > "$O/build-$v.log" 2>&1
  rc=$?
  if [ $rc -ne 0 ]; then
    echo "variants.sh: $v: build failed (status $rc), see $O/build-$v.log:" >&2
    tail -n 20 "$O/build-$v.log" >&2
    exit 2
  fi
  for p in $PROGS; do
    bt=$R/build-$v/a/$p/build.tsv
    [ -f "$bt" ] || m2_die "no $bt after the build"
    [ -x "$R/build-$v/a/$p/$p" ] || m2_die "no exe $R/build-$v/a/$p/$p"
    way=$(awk -F '\t' '$1 == "I" && $4 == "rts_way" { print $5 }' "$bt")
    if [ "$way" != vhc ]; then
      echo "variants.sh: $v $p: rts_way is '$way', want vhc" >&2
      exit 1
    fi
  done
done

# var_run PROG V TAG: one run of V's exe of PROG in its mode, as the
# runner's run_once (args, stdin, cwd), with +RTS -s, checked as its
# check_run. Sets vr_row: run_minus_init init mut gc rss wall. Wall
# from date; run_minus_init takes off INIT, at most 0.5 s, as the
# runner (tools/bench-rows.awk). Exit 1 on a wrong result, 2 on a
# timeout.
var_run() {
  vr_p=$1 vr_v=$2 vr_t=$3
  vr_dir=$M2_ROOT/bench/a/$vr_p
  vr_mode=$bmode
  [ -n "$vr_mode" ] || vr_mode=$(awk 'NR == 1 { print $1; exit }' "$vr_dir/args")
  vr_args=$(awk -v m="$vr_mode" '$1 == m { $1 = ""; print }' "$vr_dir/args")
  vr_in=/dev/null
  if [ -f "$vr_dir/stdin.$vr_mode" ]; then
    vr_in=$vr_dir/stdin.$vr_mode
  elif [ -f "$vr_dir/stdin" ]; then
    vr_in=$vr_dir/stdin
  fi
  vr_out=$R/runs/$vr_p.$vr_v.$vr_t
  rm -f "$vr_out".*
  # $pin and $vr_args: no quotes, on purpose (empty or split).
  vr_t0=$(date +%s%N)
  (cd "$vr_dir" && /usr/bin/time -f '%e %M' -o "$vr_out.time" timeout -k 10 3600 \
     $pin "$R/build-$vr_v/a/$vr_p/$vr_p" +RTS "-s$vr_out.stats" -RTS $vr_args \
     < "$vr_in" > "$vr_out.stdout" 2> "$vr_out.stderr")
  vr_st=$?
  vr_t1=$(date +%s%N)
  case $vr_st in
    124|137) echo "variants.sh: $vr_p $vr_v: timed out" >&2; exit 2 ;;
  esac
  vr_exp=$vr_dir/expected/$vr_mode
  vr_ok=0
  [ "$vr_st" = "$(sed -n 1p "$vr_exp/exit")" ] || vr_ok=1
  cmp -s "$vr_exp/stdout" "$vr_out.stdout" || vr_ok=1
  if [ -f "$vr_exp/stderr" ]; then
    cmp -s "$vr_exp/stderr" "$vr_out.stderr" || vr_ok=1
  elif [ -s "$vr_out.stderr" ]; then
    vr_ok=1
  fi
  if [ $vr_ok -ne 0 ]; then
    echo "variants.sh: $vr_p $vr_v: exit $vr_st or output not as expected/$vr_mode," \
      "see $vr_out.*" >&2
    exit 1
  fi
  # The -s lines: "  INIT    time    0.012s  (  0.262s elapsed)".
  vr_row=$(awk -v t0="$vr_t0" -v t1="$vr_t1" -v tf="$vr_out.time" '
    function el(s) { sub(/.*\( */, "", s); sub(/s elapsed\).*/, "", s); return s + 0 }
    /^ *INIT +time/ { init = el($0); fi = 1 }
    /^ *MUT +time/ { mut = el($0); fm = 1 }
    /^ *GC +time/ { gc = el($0); fg = 1 }
    END {
      if (!(fi && fm && fg)) exit 1
      if ((getline tl < tf) <= 0) exit 1
      split(tl, a, " ")
      wall = (t1 - t0) / 1e9
      rmi = wall - (init < 0.5 ? init : 0.5)
      if (rmi < 0) rmi = 0
      printf "%.3f\t%.3f\t%.3f\t%.3f\t%s\t%.3f\n", rmi, init, mut, gc, a[2], wall
    }' "$vr_out.stats") || m2_die "$vr_p $vr_v: no INIT, MUT or GC line in $vr_out.stats"
}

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

# 2. The runs. One warm-up per root and program (not in quick), then
# the rounds.
nvars=$(set -- $ALL; echo $#)
if [ $warm -eq 1 ]; then
  for p in $PROGS; do
    for v in $ALL; do
      var_run "$p" "$v" w
    done
  done
fi
i=1
while [ $i -le "$rounds" ]; do
  order=$(rot $(((i - 1) % nvars)) $ALL)
  for p in $PROGS; do
    for v in $order; do
      var_run "$p" "$v" "$i"
      printf 'V\t%s\t%s\t%s\t%s\n' "$p" "$v" "$i" "$vr_row" >> "$ROWS" ||
        m2_die "cannot write $ROWS"
    done
  done
  i=$((i + 1))
done

# 3. Stats and gains, and the table.
awk -v what=rows -f "$HERE/var-rows.awk" "$ROWS" > "$O/var-rows" ||
  m2_die "var-rows.awk failed"
cat "$O/var-rows" >> "$ROWS" || m2_die "cannot write $ROWS"
awk -v what=table -f "$HERE/var-rows.awk" "$ROWS" > "$R/table.md" ||
  m2_die "var-rows.awk failed (table)"
printf 'H\tload-end\t%s\n' "$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo unknown)" \
  >> "$ROWS"
exit 0
