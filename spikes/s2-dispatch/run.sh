#!/bin/sh
# Spike S2 (S06.T01a, T01b): dispatch, forcing, thunk-slot reads,
# calls, linkage, paps and alias tops. Not in the build, not in ci.
# Usage: run.sh [--quick] SCHEME SCRATCH
#   SCHEME   the Chez binary (absolute)
#   SCRATCH  absolute dir outside the repo; we write only there:
#            rt-l2/, rt-l3/ (runtime roots), so/l2/, so/l3/ (the
#            compiled kernels), out/ (per-process rows and time files)
#   --quick  10^6 iterations, 2 rounds. Under a minute once the
#            runtime roots are built.
# Env: BENCH_CPU pins every timed process to that CPU (off by default).
#      S2_GROUPS  the groups to run, from "dispatch force calls" (the
#                 default: all). E.g. S2_GROUPS=calls for one group.
# stdout: TSV, H rows then rows (README.md, "Rows").
# Needs no make build: the kernels are the committed baseline/ and
# variants/ files, compiled with m2-bench's compile.ss against roots
# made by runtime-obj.sh. regen.sh checks they match today's codegen.
# Exit 0 ok, 1 wrong result (or the M2_WRONG test did not fail), 2 bad
# setup or timeout.
set -u

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$HERE/../m2-bench
. "$M2_BENCH/common.sh"

M2_QUICK=0
if [ "${1:-}" = --quick ]; then
  M2_QUICK=1
  shift
fi
[ $# -eq 2 ] || m2_die "usage: run.sh [--quick] SCHEME SCRATCH"
m2_init "$1" "$2"
m2_guard_start

S=$SCRATCH
O=$S/out
mkdir -p "$S/so/l2" "$S/so/l3" || m2_die "cannot make $S/so"
if [ $M2_QUICK -eq 1 ]; then
  M2_N=1000000 M2_RUNS=2
else
  M2_N=30000000 M2_RUNS=5
fi
export M2_N M2_RUNS
# main:S2Dispatch.check 1000: the A loops on 1000 steps, the sum of
# bench.ss's expected values for n = 1000 (the timed runs check each
# loop against them again). main:S2Force.check 1000: 8 loops of 1000.
# main:S2Calls.check 1000: the 19 A loops of 1000 (bench.ss's
# formulas).
dispatch_want=85097
force_want=8000
calls_want=9049000
S2_GROUPS=${S2_GROUPS:-dispatch force calls}
for g in $S2_GROUPS; do
  case $g in
    dispatch|force|calls) ;;
    *) m2_die "S2_GROUPS: unknown group: $g" ;;
  esac
done

# Is group $1 in S2_GROUPS?
want() {
  case " $S2_GROUPS " in
    *" $1 "*) return 0 ;;
    *) return 1 ;;
  esac
}

# Runs m2_scheme with the args; on a failure exits with its code.
must() {
  m2_scheme "$@"
  rc=$?
  if [ $rc -ne 0 ]; then
    [ $rc -eq 1 ] && echo "run.sh: wrong result: $6" >&2
    exit $rc
  fi
}

# compile RT LEVEL NAME FORMS [ARG...]: compiles FORMS into
# $S/so/lLEVEL/NAME.so against the root RT, at level 3, cp0 default.
# ARGs go to compile.ss (--preload, --check). Its rows stay in $O.
compile() {
  c_rt=$1 c_lv=$2 c_name=$3 c_forms=$4
  shift 4
  must 3 "$c_rt" 600 "$O/compile.l$c_lv.$c_name.tsv" "$O/compile.l$c_lv.$c_name.time" \
    "$M2_BENCH/compile.ss" compile --level 3 --cp0 default --trip default \
    --tag "s2.compile.$c_name" --so "$S/so/l$c_lv/$c_name.so" "$@" "$c_forms"
}

# bench GROUP VARIANT LEVEL LIB MOD: times the loops of MOD in a fresh
# process against the root of LEVEL, prints its rows and its process
# rows (s2.run.GROUP.VARIANT.rtlLEVEL-proc-*).
bench() {
  b_tag=s2.run.$1.$2.rtl$3
  must 3 "$S/rt-l$3" 900 "$O/$b_tag.tsv" "$O/$b_tag.time" \
    "$HERE/bench.ss" "$1" "$2" "$3" "$S/so/l$3/$4.so" "$S/so/l$3/$5.so"
  cat "$O/$b_tag.tsv"
  m2_proc_rows "$b_tag" "$O/$b_tag.time"
}

m2_h_rows spikes/s2-dispatch/run.sh
printf 'H\tn\t%s\n' "$M2_N"
printf 'H\trounds\t%s\n' "$M2_RUNS"
printf 'H\tperiod\t200\n'
printf 'H\tgroups\t%s\n' "$S2_GROUPS"
# Fixed: generated code at level 3, cp0 default, trip default. The
# dispatch and calls rows run against the level-2 runtime; force and
# slot rows name their root (rtl2, rtl3).
printf 'H\tconfig\tl3.cp0def.tripdef\n'

# Runtime roots: their size rows are not S2's.
for lv in 2 3; do
  SCHEME=$SCHEME timeout -k 10 400 sh "$M2_BENCH/runtime-obj.sh" $lv "$S/rt-l$lv" \
    > "$O/rt-l$lv.tsv" || exit 2
done

B=$HERE/baseline
V=$HERE/variants
RT2=$S/rt-l2
RT3=$S/rt-l3
dcheck="--check main:S2Dispatch.check 1000 $dispatch_want"
fcheck="--check main:S2Force.check 1000 $force_want"
ccheck="--check main:S2Calls.check 1000 $calls_want"
calls_variants="cell-same known inlined value direct eta"

# Compiles. $dcheck, $fcheck and $ccheck have no space in a part:
# split on purpose.
compile "$RT2" 2 S2Lib "$B/S2Lib.ss"
lib2=$S/so/l2/S2Lib.so
if want dispatch; then
  compile "$RT2" 2 S2Lib.tagfield "$V/S2Lib.tagfield.ss"
  compile "$RT2" 2 S2Lib.rtdtag "$V/S2Lib.rtdtag.ss"
  compile "$RT2" 2 S2Lib.parenttree "$V/S2Lib.parenttree.ss"
  compile "$RT2" 2 S2Dispatch.eqchain "$B/S2Dispatch.ss" --preload "$lib2" $dcheck
  for v in recchain tagtab tagtab-tree eqht eqht-tree; do
    compile "$RT2" 2 S2Dispatch.$v "$V/S2Dispatch.$v.ss" --preload "$lib2" $dcheck
  done
  # The variants whose S2Lib changes too: S2Lib.<lib>.so.
  for v in rtdtag:rtdtag rtdtag-tree:rtdtag tagfield:tagfield tagfield-tree:tagfield \
           parenttree:parenttree; do
    compile "$RT2" 2 S2Dispatch.${v%:*} "$V/S2Dispatch.${v%:*}.ss" \
      --preload "$S/so/l2/S2Lib.${v#*:}.so" $dcheck
  done
fi
if want force; then
  compile "$RT2" 2 S2Force.base "$B/S2Force.ss" --preload "$lib2" $fcheck
  for v in noforce direct alloc-only plain whnf unsafe; do
    compile "$RT2" 2 S2Force.$v "$V/S2Force.$v.ss" --preload "$lib2" $fcheck
  done
  # The level-3 root: the same baseline, compiled against it (the
  # inlined accessors come from the root's own compile).
  compile "$RT3" 3 S2Lib "$B/S2Lib.ss"
  compile "$RT3" 3 S2Force.base "$B/S2Force.ss" --preload "$S/so/l3/S2Lib.so" $fcheck
fi
if want calls; then
  compile "$RT2" 2 S2Calls.base "$B/S2Calls.ss" --preload "$lib2" $ccheck
  for v in $calls_variants; do
    compile "$RT2" 2 S2Calls.$v "$V/S2Calls.$v.ss" --preload "$lib2" $ccheck
  done
fi

# Timed runs, one process each.
if want dispatch; then
  for v in eqchain recchain tagtab tagtab-tree eqht eqht-tree; do
    bench dispatch $v 2 S2Lib S2Dispatch.$v
  done
  for v in rtdtag:rtdtag rtdtag-tree:rtdtag tagfield:tagfield tagfield-tree:tagfield \
           parenttree:parenttree; do
    bench dispatch ${v%:*} 2 S2Lib.${v#*:} S2Dispatch.${v%:*}
  done
fi
if want force; then
  for v in base noforce direct alloc-only plain whnf unsafe; do
    bench force $v 2 S2Lib S2Force.$v
  done
  bench force base 3 S2Lib S2Force.base
fi
if want calls; then
  for v in base $calls_variants; do
    bench calls $v 2 S2Lib S2Calls.$v
  done
fi

# Negative test: a wrong expected value must exit 1, on a group that
# ran. A subshell: an assignment before a function call may stay set.
if want force; then
  neg="force base S2Force.base"
elif want calls; then
  neg="calls base S2Calls.base"
else
  neg="dispatch eqchain S2Dispatch.eqchain"
fi
set -- $neg
(
  M2_N=2000 M2_RUNS=1 M2_WRONG=1
  export M2_N M2_RUNS M2_WRONG
  m2_scheme 3 "$RT2" 120 "$O/neg-wrong.tsv" "$O/neg-wrong.time" \
    "$HERE/bench.ss" "$1" "$2" 2 "$S/so/l2/S2Lib.so" "$S/so/l2/$3.so" \
    2> "$O/neg-wrong.err"
)
rc=$?
if [ $rc -ne 1 ]; then
  echo "run.sh: wrong-result path broken: M2_WRONG=1 gave $rc, want 1" >&2
  exit 1
fi

m2_guard_check
exit 0
