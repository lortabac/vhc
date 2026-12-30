#!/bin/sh
# Spike S11 (M4/S06.T01): safe calls and callbacks prototyped on the
# real runtime, patched in memory (patches.ss, callback.ss). Not in
# the build, not in ci. Plan: goals/m4/plans/s06-t01-plan.md
# (vhc-dev).
#
# Usage: run.sh [--quick] SCHEME R
#   SCHEME   the Chez binary (absolute)
#   R        absolute dir outside the repo. We write only there:
#            v/VARIANT/build/gen (the generated config and platform),
#            noobj/ (an object dir that must stay empty), c/ (the C
#            helper's build), out/ (each process's rows, stderr,
#            /usr/bin/time line), s11.tsv (all the rows), table.md
#            (the cost tables)
#   --quick  the agents' mode: the sizes below marked quick. Not a
#            result.
# Steps: 1. setup and the C helper (CC, default cc); 2. the cases
# (both variants x fixed, plain-outer, no-disable, strong-hold,
# no-park, exit, os-thread, os-thread-plain); 3. full mode waits up to
# S11_LOAD_WAIT s (default 1200, quick 0) for the 1-minute load to go
# under 1; 4. the bench (case 10, per variant, one process per group:
# 3 rounds of 10^5 calls, 10^3 per callback config quick; 15 of 10^7
# and 10^5 full; then rows.awk). BENCH_CPU pins every Chez process
# (taskset).
# stdout: s11.tsv (H, N, K, B, S, E, Q, M, P rows; README).
# Exit 0: ok.
# Exit 1: a check failed. That is a K row FAIL in fixed or
# plain-outer; a fixed run without its FIXED_K_ROWS rows; a negative
# mode that did not fail its key rows, or failed elsewhere; exit mode
# not as expected; os-thread not refused; a patch that did not hit
# once; a library with an object file; a bad bench.
# Exit 2: anything else (setup, the C build, a timeout, the guard).
# Q2 over its threshold prints a line on stderr; not a failure (the
# human answered it: D305).
set -u
LC_ALL=C
export LC_ALL

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$(CDPATH= cd -- "$HERE/../m2-bench" && pwd -P)
. "$M2_BENCH/common.sh"

usage="usage: run.sh [--quick] SCHEME R"
M2_QUICK=0
while [ $# -gt 0 ]; do
  case $1 in
    --quick) M2_QUICK=1; shift ;;
    -*) m2_die "$usage" ;;
    *) break ;;
  esac
done
[ $# -eq 2 ] || m2_die "$usage"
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
VARIANTS="internal portable"
MODES="fixed plain-outer no-disable strong-hold no-park"

# The K rows a fixed run has. check_run checks the count, so a row
# missing in fixed too is caught.
FIXED_K_ROWS=99

# The sizes.
if [ "$M2_QUICK" -eq 1 ]; then
  SIZE=quick; ROUNDS=3; CALLS=100000; CBCALLS=1000
  loadwait=${S11_LOAD_WAIT:-0}
else
  SIZE=full; ROUNDS=15; CALLS=10000000; CBCALLS=100000
  loadwait=${S11_LOAD_WAIT:-1200}
fi
case $loadwait in
  ''|*[!0-9]*) m2_die "S11_LOAD_WAIT must be a number of seconds: $loadwait" ;;
esac

# What each negative mode must break. key: rows (CASE:NAME) that must
# be FAIL. cases: the only cases where a FAIL row may be.
neg_key() {
  case $1 in
    no-disable) echo "7:yield-before-bookkeeping 7:timer-at-entry" ;;
    strong-hold) echo "8:resurrected" ;;
    no-park) echo "3:return-order 3:sweep-no-stale" ;;
  esac
}
neg_cases() {
  case $1 in
    no-disable) echo "7" ;;
    strong-hold) echo "8" ;;
    no-park) echo "3 7" ;;
  esac
}
positive() {
  case $1 in
    fixed|plain-outer) return 0 ;;
    *) return 1 ;;
  esac
}

# 1. Setup. The generated libraries, per variant, as runtime-obj.sh
# makes them (no BOOT_DIR: the fallback constants).
for v in $VARIANTS; do
  rm -rf "$R/v/$v" || m2_die "cannot clean $R/v/$v"
  mkdir -p "$R/v/$v" || m2_die "cannot make $R/v/$v"
  (cd "$R/v/$v" &&
     sh "$M2_ROOT/tools/rts-config.sh" "$v" build/gen/vhc/runtime/config.sls &&
     sh "$M2_ROOT/tools/rts-platform.sh" '' build/gen/vhc/runtime/platform.sls) \
    || m2_die "rts-config.sh or rts-platform.sh failed ($v)"
done

# Chez looks for objects in noobj only. It must stay empty.
mkdir -p "$R/noobj" || m2_die "cannot make $R/noobj"
[ -z "$(ls -A "$R/noobj")" ] || m2_die "$R/noobj is not empty"
so=$(find "$M2_ROOT/vhc" -name '*.so')
[ -z "$so" ] || m2_die "a .so under vhc/: $so"

# The C helper.
CC=${CC:-cc}
rm -rf "$R/c" && mkdir -p "$R/c" || m2_die "cannot make $R/c"
LIB=$R/c/libs11.so
timeout -k 10 120 $CC -O2 -fPIC -shared -pthread -o "$LIB" "$HERE/s11.c" \
  > "$O/cc.log" 2>&1 || m2_die "the C helper did not build (see $O/cc.log)"

rc=0
: > "$R/s11.tsv"
m2_h_rows run.sh >> "$R/s11.tsv"
{
  printf 'H\tcc\t%s\n' "$($CC --version 2>/dev/null | head -1)"
  printf 'H\tcpu-model\t%s\n' \
    "$(awk -F ': ' '/^model name/ { print $2; exit }' /proc/cpuinfo 2>/dev/null)"
  gov=/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor
  if [ -r "$gov" ]; then printf 'H\tgovernor\t%s\n' "$(cat "$gov")"; fi
  printf 'H\tsize\t%s\n' "$SIZE"
} >> "$R/s11.tsv"

# failed: a check failed (rc 1, unless rc is 2 already).
failed() { [ $rc -eq 2 ] || rc=1; }

# run_scheme TAG SECS OUT VARIANT SCRIPT ARG...: one Chez process at
# level 2, pinned by BENCH_CPU, under /usr/bin/time. Adds its P row
# (P TAG wall_s cpu_s rss_kb). Status: Chez's (in rs_rc), and 0, 2 on
# a timeout, or 3 for any other exit status.
run_scheme() {
  rs_tag=$1 rs_secs=$2 rs_out=$3 rs_v=$4
  shift 4
  # $pin is empty or "taskset -c N": no quotes, on purpose.
  timeout -k 10 "$rs_secs" /usr/bin/time -f '%e %U %S %M' -o "$O/$rs_tag.time" \
    $pin "$SCHEME" -q --optimize-level 2 \
    --libdirs "$M2_ROOT::$R/noobj:$R/v/$rs_v/build/gen" --libexts .sls \
    --script "$@" > "$rs_out" 2> "$O/$rs_tag.err"
  rs_rc=$?
  awk -v tag="$rs_tag" 'NF == 4 && $1 ~ /^[0-9.]+$/ {
      printf "P\t%s\t%s\t%.2f\t%s\n", tag, $1, $2 + $3, $4 }' \
    "$O/$rs_tag.time" >> "$R/s11.tsv" 2> /dev/null
  case $rs_rc in
    0) return 0 ;;
    124|137) echo "s11: $rs_tag: timeout after $rs_secs s" >&2; return 2 ;;
    *) return 3 ;;
  esac
}

# patch_ok FILE: every H patch row hit once, every objfile is #f.
patch_ok() {
  awk -F '\t' '$1 == "H" && $2 == "patch" && $5 != 1 { bad = 1 }
    $1 == "H" && $2 == "objfile" && $4 != "#f" { bad = 1 }
    $1 == "H" && $2 == "error" { bad = 1 }
    END { exit bad }' "$1"
}

# Checks one cases run. $1 rows, $2 mode, $3 the fixed run's rows of
# the same variant (for the row names), $4 the variant. Prints the N
# row; status 1 if a check failed.
check_run() {
  awk -F '\t' -v mode="$2" -v variant="$4" -v nfixed="$FIXED_K_ROWS" \
      -v key="$(neg_key "$2")" -v cases="$(neg_cases "$2")" '
    FNR == NR { if ($1 == "K") { want[$2 ":" $3] = 1; nwant++ }; next }
    $1 == "H" && $2 == "patch" && $5 != 1 { bad = bad " patch:" $3 "." $4 "=" $5 }
    $1 == "H" && $2 == "objfile" && $4 != "#f" { bad = bad " objfile:" $3 }
    $1 == "H" && $2 == "variant" { seenvar = $3 }
    $1 == "K" {
      id = $2 ":" $3
      got[id] = 1
      if ($4 == "FAIL") fail[id] = 1
    }
    END {
      if (seenvar != variant) bad = bad " variant:" seenvar
      if (nwant != nfixed) bad = bad " fixed-rows:" nwant "/" nfixed
      for (id in want) if (!(id in got)) bad = bad " missing:" id
      ok = (mode == "fixed" || mode == "plain-outer")
      if (ok) {
        for (id in fail) bad = bad " FAIL:" id
      } else {
        n = split(key, ks, " ")
        for (i = 1; i <= n; i++) if (!(ks[i] in fail)) bad = bad " not-failed:" ks[i]
        m = split(cases, cs, " ")
        for (i = 1; i <= m; i++) allowed[cs[i]] = 1
        for (id in fail) {
          split(id, p, ":")
          if (!(p[1] in allowed)) bad = bad " FAIL-elsewhere:" id
          else nf++
        }
      }
      printf "N\t%s\t%s\t%s\t%s\n", variant, mode, (bad == "" ? "ok" : "FAIL"),
             (bad == "" ? (ok ? "all K rows ok" : nf " FAIL rows, key rows failed") : bad)
      exit (bad == "" ? 0 : 1)
    }
  ' "$3" "$1"
}

# K rows of a cases run into s11.tsv, with the variant and the mode.
k_rows() {
  awk -F '\t' -v v="$2" -v m="$3" \
    '$1 == "K" { print "K\t" v "\t" m "\t" $2 "\t" $3 "\t" $4 "\t" $5 }' "$1" \
    >> "$R/s11.tsv"
}

# 2. The cases.
for v in $VARIANTS; do
  for m in $MODES; do
    out=$O/cases-$v-$m.tsv
    if ! run_scheme "cases-$v-$m" 600 "$out" "$v" "$HERE/cases.ss" "$m" \
         "$M2_ROOT" "$HERE" \
         "$LIB" "$SIZE"; then
      [ "$rs_rc" -eq 124 ] || [ "$rs_rc" -eq 137 ] ||
        echo "s11: cases-$v-$m: exit $rs_rc (see $O/cases-$v-$m.err)" >&2
      rc=2
      continue
    fi
    k_rows "$out" "$v" "$m"
    check_run "$out" "$m" "$O/cases-$v-fixed.tsv" "$v" >> "$R/s11.tsv" || failed
  done

  # exit: case 5a. Exit status 3, the rows before the exit there, no
  # stale context on stderr.
  out=$O/cases-$v-exit.tsv
  run_scheme "cases-$v-exit" 600 "$out" "$v" "$HERE/cases.ss" exit "$M2_ROOT" "$HERE" \
    "$LIB" "$SIZE"
  st=$rs_rc
  k_rows "$out" "$v" exit
  bad=
  [ "$st" -eq 3 ] || bad="$bad status:$st"
  patch_ok "$out" || bad="$bad patch-or-objfile"
  for name in start level-2 other-thread-ran; do
    grep -q "^K	5a	$name	ok	" "$out" || bad="$bad missing:$name"
  done
  grep -q "^K	5a	not-reached" "$out" && bad="$bad reached"
  grep -q stale "$O/cases-$v-exit.err" && bad="$bad stale"
  if [ -z "$bad" ]; then
    printf 'N\t%s\texit\tok\tstatus 3, rows flushed, no stale context\n' "$v" \
      >> "$R/s11.tsv"
  else
    printf 'N\t%s\texit\tFAIL\t%s\n' "$v" "$bad" >> "$R/s11.tsv"
    failed
  fi

  # os-thread: a callback from a foreign OS thread, timeout 60 s. In
  # os-thread (fixed) it must be refused; os-thread-plain (Q2 (b)) is
  # information only: it may hang.
  for m in os-thread os-thread-plain; do
    out=$O/cases-$v-$m.tsv
    run_scheme "cases-$v-$m" 60 "$out" "$v" "$HERE/cases.ss" "$m" "$M2_ROOT" "$HERE" \
      "$LIB" "$SIZE"
    st=$rs_rc
    k_rows "$out" "$v" "$m"
    if grep -q "^K	7	foreign-os-thread	ok	" "$out" && [ "$st" -eq 0 ] &&
       patch_ok "$out"; then
      res=ok
    else
      case $st in
        124|137) res="timeout (hang)" ;;
        0) res="not refused" ;;
        *) res="exit $st" ;;
      esac
    fi
    if [ "$m" = os-thread ]; then
      if [ "$res" = ok ]; then
        printf 'N\t%s\t%s\tok\trefused\n' "$v" "$m" >> "$R/s11.tsv"
      else
        printf 'N\t%s\t%s\tFAIL\t%s\n' "$v" "$m" "$res" >> "$R/s11.tsv"
        failed
      fi
    else
      printf 'N\t%s\t%s\tinfo\t%s\n' "$v" "$m" "$res" >> "$R/s11.tsv"
    fi
  done
done

# 3. The bench waits for a quiet machine.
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
printf 'H\tload-bench\t%s\twaited %s s\n' "$load" "$waited" >> "$R/s11.tsv"

# 4. The bench, per variant: one process per group (bench.ss). S, E
# and Q rows get the variant after their tag.
BENCH_GROUPS="calls dyn-percall dyn-safe+hooks abs-safe+hooks cb-raw-safe cb-raw-plain
cb-raw-mixed cb-raw-n cb-incall cb-incall-plain memory"
: > "$R/table.md"
for v in $VARIANTS; do
  all=$O/bench-$v.tsv
  : > "$all"
  ok=1
  for g in $BENCH_GROUPS; do
    out=$O/bench-$v-$g.tsv
    if run_scheme "bench-$v-$g" 3600 "$out" "$v" "$HERE/bench.ss" "$M2_ROOT" "$HERE" \
         "$LIB" "$g" "$ROUNDS" "$CALLS" "$CBCALLS"; then
      patch_ok "$out" ||
        { echo "s11: bench-$v-$g: a patch not hit once, or an error" >&2; failed; }
      cat "$out" >> "$all"
    else
      [ "$rs_rc" -eq 124 ] || [ "$rs_rc" -eq 137 ] ||
        echo "s11: bench-$v-$g: exit $rs_rc (see $O/bench-$v-$g.err)" >&2
      rc=2
      ok=0
    fi
  done
  [ "$ok" -eq 1 ] || continue
  awk -F '\t' -v v="$v" \
    'BEGIN { OFS = "\t" } $1 == "B" || $1 == "M" { $1 = $1 "\t" v; print }' \
    "$all" >> "$R/s11.tsv"
  if awk -v what=rows -f "$HERE/rows.awk" "$all" > "$O/bench-stats-$v.tsv" &&
     { printf '### %s\n\n' "$v"; awk -v what=table -f "$HERE/rows.awk" "$all"; echo; } \
       >> "$R/table.md"; then
    awk -F '\t' -v v="$v" 'BEGIN { OFS = "\t" } { $1 = $1 "\t" v; print }' \
      "$O/bench-stats-$v.tsv" >> "$R/s11.tsv"
    if awk -F '\t' '$1 == "Q" && $2 == "q2" && $6 == "over" { f = 1 } END { exit !f }' \
         "$O/bench-stats-$v.tsv"; then
      echo "s11: $v: Q2 over its threshold (answered: (b), D305)" >&2
    fi
  else
    failed
  fi
done

printf 'H\tload-end\t%s\n' \
  "$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo unknown)" \
  >> "$R/s11.tsv"
cat "$R/s11.tsv"

[ -z "$(ls -A "$R/noobj")" ] || { echo "s11: $R/noobj is not empty" >&2; rc=2; }
so=$(find "$M2_ROOT/vhc" -name '*.so')
[ -z "$so" ] || { echo "s11: a .so under vhc/: $so" >&2; rc=2; }
exit $rc
