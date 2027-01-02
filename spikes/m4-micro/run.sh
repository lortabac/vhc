#!/bin/sh
# Spike m4-micro (M4/S07.T03a): the micro benchmarks of the shipped
# runtime, on the objects of make build (build/obj, build/gen). Not in
# the build, not in ci. Plan: goals/m4/plans/s07-t03-plan.md
# (vhc-dev). The internal variant only (the trunk exes are internal).
#
# Usage: run.sh [--quick] [--groups "G..."] SCHEME R
#   SCHEME    the Chez binary (absolute)
#   R         absolute dir outside the repo. We write only there: c/
#             (the C helper and export.so, the compiled export
#             program), out/ (each process's rows, stderr and
#             /usr/bin/time line), m4.tsv (all the rows), table.md
#   --quick   the agents' mode: small sizes, no load wait. Not a
#             result.
#   --groups  a subset of: force ffi callback export mask event
#             (default: all). event also runs bare.ss.
# Env: BENCH_CPU (pins every Chez process, taskset), CC (default cc),
# M4_LOAD_WAIT (s; full 1200, quick 0), M4_TICKS_PER_MS (default
# 250000, for pct-at-rate).
# Steps: 1. setup (the checks, the C helper, export.so); 2. wait for the
# 1-minute load to go under 1; 3. one process per group (export: one
# per round), each under timeout and /usr/bin/time; 4. rows.awk;
# 5. cat m4.tsv, then the guard.
# stdout: m4.tsv (H, P, B, T, C, M, S, E, Q rows; README.md).
# Exit 0: ok.
# Exit 1: a check failed (a checksum, a check after a run, rows.awk,
# a selected group with no rows).
# Exit 2: setup, cc, the export compile, a timeout, a bad objfile, the
# guard.
# The verdict lines (Q4, Q2 under, Q5, leak, copy) go to stderr. They
# are not failures.
set -u
LC_ALL=C
export LC_ALL

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$(CDPATH= cd -- "$HERE/../m2-bench" && pwd -P)
. "$M2_BENCH/common.sh"

usage='usage: run.sh [--quick] [--groups "G..."] SCHEME R'
ALL_GROUPS="force ffi callback export mask event"
M2_QUICK=0
SEL=$ALL_GROUPS
while [ $# -gt 0 ]; do
  case $1 in
    --quick) M2_QUICK=1; shift ;;
    --groups)
      [ $# -ge 2 ] || m2_die "$usage"
      SEL=$2; shift 2 ;;
    -*) m2_die "$usage" ;;
    *) break ;;
  esac
done
[ $# -eq 2 ] || m2_die "$usage"
for g in $SEL; do
  case " $ALL_GROUPS " in
    *" $g "*) ;;
    *) m2_die "unknown group: $g ($usage)" ;;
  esac
done
[ -n "$SEL" ] || m2_die "no group"
m2_init "$1" "$2"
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
V=internal
OBJ=$M2_ROOT/build/obj
GEN=$M2_ROOT/build/gen

# The sizes: rounds and ops per run, per part. EXPORT_K: fills per
# kind in one export process. The rounds are a multiple of the units
# per process (force 9, ffi-calls 8, mask 5, event and bare 3), so
# the rotation is even. They are even too, so rounds 2k-1 and 2k pair
# up (ABBA). Full: about 11 min pinned on the sandbox (ffi about 2.5
# min, event and bare about 7).
if [ "$M2_QUICK" -eq 1 ]; then
  SIZE=quick
  FORCE="18 300000"; FFI="8 300000"; CB="4 3000"; EXPORT_ROUNDS=2; EXPORT_K=3
  MASK="10 300000"; EVENT="6 10000000"
  loadwait=${M4_LOAD_WAIT:-0}
  secs=600
else
  SIZE=full
  FORCE="108 5000000"; FFI="48 10000000"; CB="30 100000"; EXPORT_ROUNDS=30; EXPORT_K=20
  MASK="30 1000000"; EVENT="360 100000000"
  loadwait=${M4_LOAD_WAIT:-1200}
  secs=3600
fi
case $loadwait in
  ''|*[!0-9]*) m2_die "M4_LOAD_WAIT must be a number of seconds: $loadwait" ;;
esac
TPM=${M4_TICKS_PER_MS:-250000}
case $TPM in
  ''|*[!0-9]*) m2_die "M4_TICKS_PER_MS must be a number: $TPM" ;;
esac

# 1. Setup. The objects of make build, the internal config, no .so
# under vhc/ (Chez would load it).
[ -f "$OBJ/vhc/runtime.so" ] || m2_die "no $OBJ/vhc/runtime.so: run make build"
grep -q "(define rts-variant 'internal)" "$GEN/vhc/runtime/config.sls" 2> /dev/null ||
  m2_die "$GEN/vhc/runtime/config.sls is not internal: run make build"
so=$(find "$M2_ROOT/vhc" -name '*.so')
[ -z "$so" ] || m2_die "a .so under vhc/: $so"

CC=${CC:-cc}
rm -rf "$R/c" && mkdir -p "$R/c" || m2_die "cannot make $R/c"
rm -f "$O"/* 2> /dev/null
LIB=$R/c/libm4.so
timeout -k 10 120 $CC -O2 -fPIC -shared -pthread -o "$LIB" "$HERE/m4.c" \
  > "$O/cc.log" 2>&1 || m2_die "the C helper did not build (see $O/cc.log)"

# The export program, compiled into R/c (compile-program writes only
# its output file; the runtime comes from build/obj).
EXPORT_SO=$R/c/export.so
case " $SEL " in
  *" export "*)
    echo "(compile-program \"$HERE/export.ss\" \"$EXPORT_SO\")" |
      timeout -k 10 300 "$SCHEME" -q --optimize-level 2 \
        --libdirs "$M2_ROOT::$OBJ:$GEN" --libexts .sls > "$O/export-compile.log" 2>&1 &&
      [ -f "$EXPORT_SO" ] ||
      m2_die "export.ss did not compile (see $O/export-compile.log)" ;;
esac

rc=0
TSV=$R/m4.tsv
: > "$TSV"
m2_h_rows run.sh >> "$TSV"
{
  printf 'H\tcc\t%s\n' "$($CC --version 2>/dev/null | head -1)"
  printf 'H\tcpu-model\t%s\n' \
    "$(awk -F ': ' '/^model name/ { print $2; exit }' /proc/cpuinfo 2>/dev/null)"
  gov=/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor
  if [ -r "$gov" ]; then printf 'H\tgovernor\t%s\n' "$(cat "$gov")"; fi
  printf 'H\tsize\t%s\n' "$SIZE"
  printf 'H\tgroups\t%s\n' "$SEL"
  printf 'H\tticks-per-ms\t%s\n' "$TPM"
} >> "$TSV"

# failed: a check failed (rc 1, unless rc is 2 already).
failed() { [ $rc -eq 2 ] || rc=1; }

# 2. Wait for a quiet machine.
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
printf 'H\tload-bench\t%s\twaited %s s\n' "$load" "$waited" >> "$TSV"

# run_scheme TAG MODE FILE ARG...: one Chez process at level 2, pinned by
# BENCH_CPU, under timeout and /usr/bin/time, against build/obj and
# build/gen (no --compile-imported-libraries: Chez writes nothing
# there). MODE is --script or --program (for FILE). Rows to
# $O/TAG.tsv, stderr to $O/TAG.err. Adds the P row
# (P TAG wall_s cpu_s rss_kb). Status: 0 ok, 1 a check failed, 2 a
# timeout or another exit.
run_scheme() {
  rs_tag=$1
  shift
  # $pin is empty or "taskset -c N": no quotes, on purpose.
  timeout -k 10 "$secs" /usr/bin/time -f '%e %U %S %M' -o "$O/$rs_tag.time" \
    $pin "$SCHEME" -q --optimize-level 2 \
    --libdirs "$M2_ROOT::$OBJ:$GEN" --libexts .sls \
    "$@" > "$O/$rs_tag.tsv" 2> "$O/$rs_tag.err"
  rs_rc=$?
  awk -v tag="$rs_tag" 'NF == 4 && $1 ~ /^[0-9.]+$/ {
      printf "P\t%s\t%s\t%.2f\t%s\n", tag, $1, $2 + $3, $4 }' \
    "$O/$rs_tag.time" >> "$TSV" 2> /dev/null
  case $rs_rc in
    0) return 0 ;;
    1) echo "m4-micro: $rs_tag: a check failed:" \
         "$(grep '^H	error' "$O/$rs_tag.tsv" | head -1)" >&2
       return 1 ;;
    124|137) echo "m4-micro: $rs_tag: timeout after $secs s" >&2; return 2 ;;
    *) echo "m4-micro: $rs_tag: exit $rs_rc (see $O/$rs_tag.err)" >&2; return 2 ;;
  esac
}

# objfile_ok TAG: every (vhc runtime ...) library of the process came
# from an object under build/obj or build/gen, and there is one.
objfile_ok() {
  awk -F '\t' -v obj="$OBJ/" -v gen="$GEN/" '
    $1 == "H" && $2 == "objfile" {
      n++
      if (index($4, obj) != 1 && index($4, gen) != 1) { print $3 " " $4; bad = 1 }
    }
    END { if (n == 0) { print "no objfile row"; bad = 1 }; exit bad }' \
    "$O/$1.tsv" > "$O/$1.objfile" ||
    { echo "m4-micro: $1: a library not from build/obj or build/gen:" \
        "$(head -1 "$O/$1.objfile")" >&2; return 1; }
}

# run_group TAG MODE FILE ARG...: run_scheme, then the objfile check
# (all but bare.ss, which loads no runtime). Sets rc.
run_group() {
  rg_tag=$1
  run_scheme "$@"
  case $? in
    0) ;;
    1) failed; return ;;
    *) rc=2; return ;;
  esac
  case $3 in
    */bare.ss) ;;
    *) objfile_ok "$rg_tag" || rc=2 ;;
  esac
  nobj=$(grep -c '^H	objfile	' "$O/$rg_tag.tsv")
  printf 'H\tobjfile-check\t%s\t%s libs\n' "$rg_tag" "$nobj" >> "$TSV"
}

# 3. The groups, one process each.
B=$HERE/bench.ss
for g in $SEL; do
  case $g in
    force) run_group force --script "$B" force $FORCE "$LIB" ;;
    ffi)
      run_group ffi-calls --script "$B" ffi-calls $FFI "$LIB"
      run_group ffi-dyn --script "$B" ffi-dyn $FFI "$LIB" ;;
    callback) run_group callback --script "$B" callback $CB "$LIB" ;;
    export)
      i=1
      while [ "$i" -le "$EXPORT_ROUNDS" ]; do
        run_group "export-$i" --program "$EXPORT_SO" "$i" "$EXPORT_K" "$LIB"
        i=$((i + 1))
      done ;;
    mask) run_group mask --script "$B" mask $MASK "$LIB" ;;
    event)
      run_group event --script "$B" event $EVENT "$LIB"
      run_group bare --script "$HERE/bare.ss" $EVENT ;;
  esac
done

# 4. The raw rows with the variant after the tag, then rows.awk.
ALL=$O/all.rows
cat "$O"/*.tsv 2> /dev/null | grep -v '^H' > "$ALL"
# Every selected group printed rows (event: bare too).
for g in $SEL; do
  case $g in
    export) want="C	export" ;;
    *) want="B	$g	" ;;
  esac
  grep -q "^$want" "$ALL" ||
    { echo "m4-micro: group $g printed no rows" >&2; failed; }
  if [ "$g" = event ]; then
    grep -q "^B	bare	" "$ALL" || { echo "m4-micro: bare printed no rows" >&2; failed; }
  fi
done
awk -F '\t' -v v="$V" 'BEGIN { OFS = "\t" }
  $1 == "B" || $1 == "T" || $1 == "C" || $1 == "M" { $1 = $1 "\t" v; print }' \
  "$ALL" >> "$TSV"
if [ $rc -eq 0 ]; then
  if awk -v what=rows -v tpm="$TPM" -f "$HERE/rows.awk" "$ALL" > "$O/stats.rows" &&
     awk -v what=table -v tpm="$TPM" -f "$HERE/rows.awk" "$ALL" > "$R/table.md"; then
    awk -F '\t' -v v="$V" 'BEGIN { OFS = "\t" } { $1 = $1 "\t" v; print }' \
      "$O/stats.rows" >> "$TSV"
    # The verdict lines: not failures. Q: $2 name, $3 delta, $4 q1,
    # $5 q3, $6 lo, $7 hi, $8 ratio, $9 how, $10 verdict.
    awk -F '\t' '$1 == "Q" {
        if ($2 ~ /^ctrl-force-/) ctrl[substr($2, 12)] = $0
        if ($2 ~ /^q4-/ && $10 == "over") {
          s = substr($2, 4)
          print "m4-micro: stop-and-ask (Q4): shape " s ": master - on lo " $6 \
            " ns > 0.4 + control max(|lo|, |hi|) (" $9 ")"
          print "m4-micro:   " $0
          print "m4-micro:   " ctrl[s]
        }
        if ($2 == "q2" && $10 == "under")
          print "m4-micro: stop-and-ask (row 5): q2 " $3 " ns, ratio " $8 \
            " (under 10 ns and 2x)"
        if ($2 == "q5" && $10 == "over")
          print "m4-micro: note (Q5): export cold " $3 " ms > 1 ms"
        if ($2 == "leak" && $10 == "leak")
          print "m4-micro: leak: retained(10^5) - retained(10^4) = " $3 " bytes > 64 KiB"
        if ($2 == "event-bound" && $10 == "differs")
          print "m4-micro: event: the loop CI leaves out the call median; bound " $3 \
            " % (call hi " $6 ", loop hi " $7 ")"
        if ($2 == "copy" && $10 == "differs")
          print "m4-micro: copy differs: plain+hooks - safe = " $3 " ns (|d| > 2)"
      }' "$O/stats.rows" >&2
  else
    failed
  fi
else
  echo "m4-micro: a process failed: no stats" >&2
fi

printf 'H\tload-end\t%s\n' \
  "$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo unknown)" >> "$TSV"
cat "$TSV"

so=$(find "$M2_ROOT/vhc" -name '*.so')
[ -z "$so" ] || { echo "m4-micro: a .so under vhc/: $so" >&2; rc=2; }
exit $rc
