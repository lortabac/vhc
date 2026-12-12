#!/bin/sh
# Spike S2, M3 part (S07.T04b): a counter profile of the runtime on
# group A's interpreters. Builds a profiled trunk root
# (trunk-root.sh --profile), builds the programs against it with
# make bench-build, runs each once with an exit hook that dumps
# Chez's source counters, and turns the dumps into rows
# (prof-rows.ss) next to a static count of the case sites
# (dispatch-sites.ss). Not in the build, not in ci. See README.md,
# "Profile". With --gen (S07.T08) the generated code is counted too,
# and dispatch-counts.ss turns its counts into dispatch rows
# (README.md, "Dispatch counts").
#
# Usage: profile.sh [--quick] [--gen] SCHEME R [PROG...]
#   SCHEME  the Chez binary (absolute)
#   R       absolute dir outside the repo. Must have no prof-out,
#           prof-build or prof in it. It may hold run.sh's results:
#           then R/stats has the unprofiled +RTS -s of each program
#           (used when run.sh ran in the same mode). We write only
#           there: prof-out/ (BENCH_OUT), prof-build/
#           (BENCH_BUILD_DIR; the profiled exes in
#           prof-build/a/<prog>/prof/), prof/ (dumps, -s files,
#           outputs, the --dump-scheme code), out/ (logs),
#           profile.tsv, and the trunk root (S2_ROOT)
#   PROG    the programs (default: anna infer prolog rewrite veritas;
#           quick: rewrite)
#   --quick the programs in norm mode, and the first one run twice:
#           its two dumps must be equal. About 1 min in all with a
#           fresh root (the root about 45 s, peak RSS 2.3-2.5 GB).
#           The full run: the programs in their measured mode
#           (slow), once each, about 10 min.
#   --gen   the programs' modules are compiled from their code as
#           text with annotations (S2_GEN_PROFILE=1 on the build, see
#           prof-launch.ss), so each expression of the generated code
#           has a counter; then dispatch-counts.ss per program. This
#           run's MUT is no good: use run.sh's R/stats.
# Env:
#   BOOT_DIR       the boot store (absolute, required)
#   S2_ROOT        the trunk root (absolute; default R/root). Built
#                  by trunk-root.sh --profile, or reused if current.
#   BENCH_CPU      pins the profiled runs (taskset -c N)
#   S2_BUILD_CPUS  pins the builds (a taskset list, e.g. 0-3)
#   BENCH_JOBS     passed to bench-build if set
#   GHC            the 9.14.1 compiler (default ghc)
# stdout: nothing; the rows are in R/profile.tsv (README.md,
# "Profile rows").
# Exit 0 ok; 1 wrong result (a run's output is not expected/, a VHC
# rts_way not vhc, the quick dumps differ, a dump empty, a key define
# with no count; with --gen, a dispatch count check); 2 anything else (setup, a root or build failure, a
# timeout). The no-new-files guard runs on every exit path.
set -u
LC_ALL=C
export LC_ALL
unset CABAL_DIR GHC_ENVIRONMENT GHCRTS GHC_PACKAGE_PATH
unset BENCH_HC BENCH_HC_OPTS BENCH_RUN_PREFIX BENCH_ROOT BENCH_TIMEOUT S2_GEN_PROFILE

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$(CDPATH= cd -- "$HERE/../m2-bench" && pwd -P)
. "$M2_BENCH/common.sh"

M2_QUICK=0
GEN=0
while [ $# -gt 0 ]; do
  case $1 in
    --quick) M2_QUICK=1; shift ;;
    --gen) GEN=1; shift ;;
    *) break ;;
  esac
done
[ $# -ge 2 ] || m2_die "usage: profile.sh [--quick] [--gen] SCHEME R [PROG...]"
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
P=$R/prof
for d in prof-out prof-build prof; do
  [ ! -e "$R/$d" ] || m2_die "R is not fresh: $R/$d exists"
done
mkdir -p "$P" || m2_die "cannot make $P"

[ -n "${BOOT_DIR:-}" ] || m2_die "BOOT_DIR is not set (the boot store, absolute)"
F=${S2_ROOT:-$R/root}
for v in "BOOT_DIR=$BOOT_DIR" "S2_ROOT=$F"; do
  case ${v#*=} in
    /*) ;;
    *) m2_die "${v%%=*} must be absolute: ${v#*=}" ;;
  esac
  case ${v#*=} in
    *[\ :\;\'\"\\]*) m2_die "${v%%=*} has a bad char: ${v#*=}" ;;
  esac
done
[ -d "$BOOT_DIR/core" ] || m2_die "no $BOOT_DIR/core"

if [ $M2_QUICK -eq 1 ]; then
  mode=norm
  [ $# -gt 0 ] || set -- rewrite
else
  mode=
  [ $# -gt 0 ] || set -- anna infer prolog rewrite veritas
fi
PROGS="$*"
for p in $PROGS; do
  case $p in
    ''|*[!a-z0-9_-]*|-*) m2_die "bad program name: $p" ;;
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

ROWS=$R/profile.tsv
{
  m2_h_rows spikes/s2-trunk/profile.sh
  printf 'H\tboot-dir\t%s\n' "$BOOT_DIR"
  printf 'H\troot\t%s\n' "$F"
  printf 'H\tprogs\t%s\n' "$PROGS"
  printf 'H\tmode\t%s\n' "${mode:-measured}"
  printf 'H\tbuild-cpus\t%s\n' "${S2_BUILD_CPUS:-any}"
  printf 'H\tgen\t%s\n' "$GEN"
} > "$ROWS" || m2_die "cannot write $ROWS"

# 1. The profiled trunk root.
if ! sh "$HERE/trunk-root.sh" "$SCHEME" "$F" --profile > "$O/root.log" 2>&1; then
  cat "$O/root.log" >&2
  m2_die "trunk-root.sh failed"
fi

# 2. The programs, built against it. $bpin and $jobs: no quotes, on
# purpose (empty or split). S2_GEN_PROFILE only here, never on the
# root's own trunk build.
S2_GEN_PROFILE=$GEN BENCH_BUILD_DIR=$R/prof-build timeout -k 10 7200 $bpin make -s --no-print-directory \
  -C "$M2_ROOT" bench-build GROUP=a PROGS="$PROGS" SCHEME="$F/scheme" \
  BOOT_DIR="$BOOT_DIR" TRUNK_OBJ="$F/trunk-obj" BENCH_HC="$F/tools/trunk-hc.sh" \
  BENCH_BUILD_RUNS=1 BENCH_MODE=$mode BENCH_OFFLINE=1 BENCH_OUT="$R/prof-out" $jobs \
  > "$O/prof-build.log" 2>&1
rc=$?
if [ $rc -ne 0 ]; then
  echo "profile.sh: build failed (status $rc), see $O/prof-build.log:" >&2
  tail -n 20 "$O/prof-build.log" >&2
  exit 2
fi
for p in $PROGS; do
  bt=$R/prof-build/a/$p/build.tsv
  [ -f "$bt" ] || m2_die "no $bt after the build"
  way=$(awk -F '\t' '$1 == "I" && $4 == "rts_way" { print $5 }' "$bt")
  if [ "$way" != vhc ]; then
    echo "profile.sh: $p: rts_way is '$way', want vhc" >&2
    exit 1
  fi
done

# 3. The hook, and each exe with it after its #! line (Note
# [Executable] in vhc/backend/link.sls). Same basename, so the
# program sees the same name.
timeout -k 10 120 "$SCHEME" --script "$HERE/hook.ss" "$P/hook.so" ||
  m2_die "hook.ss failed"
for p in $PROGS; do
  bd=$R/prof-build/a/$p
  mkdir -p "$bd/prof" || m2_die "cannot make $bd/prof"
  pe=$bd/prof/$p
  head -n 1 "$bd/$p" > "$pe" || m2_die "cannot write the #! line of $pe"
  cat "$P/hook.so" >> "$pe" || m2_die "cannot add the hook to $pe"
  tail -n +2 "$bd/$p" >> "$pe" || m2_die "cannot add the objects to $pe"
  chmod 755 "$pe" || m2_die "cannot chmod $pe"
done

# prof_run PROG TAG: one profiled run of PROG in its mode, as the
# runner's run_once (args, stdin, cwd), checked as its check_run.
# Writes P/PROG.TAG.{dump.raw,stats,stdout,stderr}. Exit 1 on a wrong
# result, 2 on a timeout.
prof_run() {
  pr_p=$1 pr_t=$2
  pr_dir=$M2_ROOT/bench/a/$pr_p
  pr_mode=${mode:-$(awk 'NR == 1 { print $1; exit }' "$pr_dir/args")}
  pr_args=$(awk -v m="$pr_mode" '$1 == m { $1 = ""; print }' "$pr_dir/args")
  pr_in=/dev/null
  if [ -f "$pr_dir/stdin.$pr_mode" ]; then
    pr_in=$pr_dir/stdin.$pr_mode
  elif [ -f "$pr_dir/stdin" ]; then
    pr_in=$pr_dir/stdin
  fi
  pr_out=$P/$pr_p.$pr_t
  # $pin and $pr_args: no quotes, on purpose (empty or split).
  (cd "$pr_dir" && S2_PROFILE_OUT=$pr_out.dump.raw timeout -k 10 3600 \
     $pin "$R/prof-build/a/$pr_p/prof/$pr_p" +RTS "-s$pr_out.stats" -RTS $pr_args \
     < "$pr_in" > "$pr_out.stdout" 2> "$pr_out.stderr")
  pr_st=$?
  case $pr_st in
    124|137) echo "profile.sh: $pr_p: timed out" >&2; exit 2 ;;
  esac
  pr_exp=$pr_dir/expected/$pr_mode
  pr_ok=0
  [ "$pr_st" = "$(sed -n 1p "$pr_exp/exit")" ] || pr_ok=1
  cmp -s "$pr_exp/stdout" "$pr_out.stdout" || pr_ok=1
  if [ -f "$pr_exp/stderr" ]; then
    cmp -s "$pr_exp/stderr" "$pr_out.stderr" || pr_ok=1
  elif [ -s "$pr_out.stderr" ]; then
    pr_ok=1
  fi
  if [ $pr_ok -ne 0 ]; then
    echo "profile.sh: $pr_p: exit $pr_st or output not as expected/$pr_mode," \
      "see $pr_out.*" >&2
    exit 1
  fi
  [ -s "$pr_out.dump.raw" ] || { echo "profile.sh: $pr_p: empty dump" >&2; exit 1; }
  sort "$pr_out.dump.raw" > "$pr_out.dump.tsv" && rm -f "$pr_out.dump.raw" ||
    m2_die "cannot sort $pr_out.dump.raw"
}

# 4. The runs, then the rows of each program.
smode=$(awk -F '\t' '$1 == "H" && $2 == "mode" { print $3 }' "$R/sandbox.tsv" 2>/dev/null)
first=1
for p in $PROGS; do
  prof_run "$p" 1
  if [ $M2_QUICK -eq 1 ] && [ $first -eq 1 ]; then
    prof_run "$p" 2
    # Without (vhc runtime stats): its -s report formats the times, so
    # its counts change from run to run.
    for i in 1 2; do
      grep -v "^[0-9]*	$F/vhc/runtime/stats\.sls	" "$P/$p.$i.dump.tsv" \
        > "$P/$p.$i.cmp" || m2_die "cannot filter $P/$p.$i.dump.tsv"
    done
    if ! cmp -s "$P/$p.1.cmp" "$P/$p.2.cmp"; then
      echo "profile.sh: $p: the two dumps differ" >&2
      exit 1
    fi
  fi
  first=0
  mv "$P/$p.1.dump.tsv" "$P/$p.dump.tsv" || m2_die "cannot rename the dump"
  # The -s files: run.sh's (unprofiled) if it ran in this mode, else
  # the profiled run's.
  if [ "$smode" = "${mode:-measured}" ] && [ -f "$R/stats/vhc.$p.stats" ]; then
    vs=$R/stats/vhc.$p.stats
    vsrc=unprofiled
  else
    vs=$P/$p.1.stats
    vsrc=profiled
  fi
  printf 'H\tstats-%s\t%s\n' "$p" "$vsrc" >> "$ROWS"
  gs=
  if [ "$smode" = "${mode:-measured}" ] && [ -f "$R/stats/ghc.$p.stats" ]; then
    gs=$R/stats/ghc.$p.stats
  fi
  # $gs: no quotes, on purpose (empty or one path).
  timeout -k 10 600 "$SCHEME" --script "$HERE/prof-rows.ss" "$p" "$F/vhc" \
    "$P/$p.dump.tsv" "$vs" $gs > "$O/$p.rows" 2> "$O/$p.rows.err" || {
    cat "$O/$p.rows.err" >&2
    m2_die "prof-rows.ss failed on $p"
  }
  # Profiling took: the key defines have counts.
  if [ $M2_QUICK -eq 1 ]; then
    keys="force-thunk whnf apply-fn prim:+^"
  else
    keys="force-thunk whnf apply1 prim:==^"
  fi
  for k in $keys; do
    awk -F '\t' -v k="$k" '$1 == "P" && $4 == k && $5 > 0 { f = 1 } END { exit !f }' \
      "$O/$p.rows" || { echo "profile.sh: $p: no count for $k" >&2; exit 1; }
  done
  cat "$O/$p.rows" >> "$ROWS" || m2_die "cannot write $ROWS"
  # The static case sites, from the program's own modules.
  (cd "$F" && timeout -k 10 1800 "$SCHEME" --script bin/vhc-backend compile --dump-scheme \
     --out "$P/dump-obj/$p" --iface-dir "$F/trunk-obj" \
     "$R/prof-build/a/$p/obj/vhc-trunk/core/main/"*.vcore > "$P/$p.dump.ss" \
     2> "$O/$p.dump.err") || m2_die "--dump-scheme failed on $p, see $O/$p.dump.err"
  timeout -k 10 600 "$SCHEME" --script "$HERE/dispatch-sites.ss" "$p" "$P/$p.dump.ss" \
    >> "$ROWS" 2> "$O/$p.sites.err" || {
    cat "$O/$p.sites.err" >&2
    m2_die "dispatch-sites.ss failed on $p"
  }
  # The dynamic counts (--gen). Exit 1 on a count check, after the
  # rows.
  if [ $GEN -eq 1 ]; then
    timeout -k 10 1800 "$SCHEME" --script "$HERE/dispatch-counts.ss" "$p" \
      "$P/$p.dump.tsv" "$vs" "$vsrc" > "$O/$p.dispatch" 2> "$O/$p.dispatch.err"
    dc=$?
    cat "$O/$p.dispatch" >> "$ROWS" || m2_die "cannot write $ROWS"
    case $dc in
      0) ;;
      1) cat "$O/$p.dispatch.err" >&2; exit 1 ;;
      *) cat "$O/$p.dispatch.err" >&2; m2_die "dispatch-counts.ss failed on $p" ;;
    esac
  fi
done
printf 'H\tload-end\t%s\n' "$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo unknown)" \
  >> "$ROWS"
exit 0
