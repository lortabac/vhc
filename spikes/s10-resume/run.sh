#!/bin/sh
# Spike S10 part 1 (M4/S02.T01): resumption of frozen thunks on the
# real runtime, patched in memory (patches.ss). Not in the build, not
# in ci. Plan: goals/m4/plans/s02-t01-plan.md.
#
# Usage: run.sh [--quick] SCHEME R
#   SCHEME   the Chez binary (absolute)
#   R        absolute dir outside the repo. We write only there:
#            v/VARIANT/build/gen (the generated config and platform),
#            noobj/ (an object dir that must stay empty), out/ (each
#            run's rows and stderr), s10.tsv (the N rows)
#   --quick  the agents' mode. For now the only one: the cases, in
#            both variants, fixed and every naive copy. T01b adds the
#            stress, the bench and the GHC checks (full mode).
# stdout: the N rows (one per variant and mode).
# Exit 0 ok; 1 a check failed (a K row FAIL in fixed, a naive copy
# that did not fail its target or failed elsewhere, a patch that did
# not hit once, a library with an object file); 2 anything else
# (setup, a timeout, the guard).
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
NAIVE="naive-norefreeze naive-running naive-segment naive-landing naive-mask naive-shape naive-order naive-raise naive-start naive-noarm"

# What each naive copy must break. key: rows (CASE:NAME) that must be
# FAIL, the symptom where we can show it (norefreeze: the replay;
# segment: D runs A's t1 code). naive-running's key is only "C did
# not wait": its second resume fails an assertion, so no replay shows
# (patches.ss). cases: the only cases where a FAIL row may be.
naive_key() {
  case $1 in
    naive-norefreeze) echo "2:t2-post-once" ;;
    naive-running) echo "4:c-waits" ;;
    naive-segment) echo "11-CD:t1-post-in-c 11-DC:t1-post-in-c 11-W:t1-post-in-c" ;;
    naive-landing) echo "5a:tail-mask 5b:splice 6:A0m-B1" ;;
    naive-mask) echo "6:A0-B2 6:A2-B0 6:A0m-B1 6:A0m-B0" ;;
    naive-shape) echo "12:r-refrozen 12:c-completes" ;;
    naive-order) echo "13:h1-runs" ;;
    naive-raise) echo "15:h1-runs" ;;
    naive-start) echo "16:not-run" ;;
    naive-noarm) echo "10b:b-runs" ;;
  esac
}
naive_cases() {
  case $1 in
    naive-norefreeze) echo "2 3 4 11-DC" ;;
    naive-running) echo "4 5a 11-DC 11-W 12" ;;
    naive-segment) echo "11-CD 11-DC 11-W 12" ;;
    naive-landing) echo "5a 5b 6" ;;
    naive-mask) echo "6" ;;
    naive-shape) echo "12" ;;
    naive-order) echo "13" ;;
    naive-raise) echo "15" ;;
    naive-start) echo "16" ;;
    naive-noarm) echo "10b" ;;
  esac
}

# The generated libraries, per variant, as runtime-obj.sh makes them
# (no BOOT_DIR: the fallback constants).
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

# Checks one cases run. $1 rows, $2 mode, $3 the fixed run's rows of
# the same variant (for the row names), $4 the variant. Prints the N
# row; status 1 if a check failed.
check_run() {
  awk -F '\t' -v mode="$2" -v variant="$4" \
      -v key="$(naive_key "$2")" -v cases="$(naive_cases "$2")" '
    FNR == NR { if ($1 == "K") want[$2 ":" $3] = 1; next }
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
      for (id in want) if (!(id in got)) bad = bad " missing:" id
      if (mode == "fixed") {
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
             (bad == "" ? (mode == "fixed" ? "all K rows ok" : nf " FAIL rows, key rows failed") : bad)
      exit (bad == "" ? 0 : 1)
    }
  ' "$3" "$1"
}

rc=0
: > "$R/s10.tsv"
for v in $VARIANTS; do
  for m in fixed $NAIVE; do
    out=$O/cases-$v-$m.tsv
    timeout -k 10 300 "$SCHEME" -q --optimize-level 2 \
      --libdirs "$M2_ROOT::$R/noobj:$R/v/$v/build/gen" --libexts .sls \
      --script "$HERE/cases.ss" "$m" "$M2_ROOT" "$HERE" \
      > "$out" 2> "$O/cases-$v-$m.err"
    st=$?
    if [ $st -ne 0 ]; then
      echo "s10: cases.ss $v $m: exit $st (see $O/cases-$v-$m.err)" >&2
      rc=2
      continue
    fi
    check_run "$out" "$m" "$O/cases-$v-fixed.tsv" "$v" >> "$R/s10.tsv" || \
      { [ $rc -eq 2 ] || rc=1; }
  done
done
cat "$R/s10.tsv"

[ -z "$(ls -A "$R/noobj")" ] || { echo "s10: $R/noobj is not empty" >&2; rc=2; }
so=$(find "$M2_ROOT/vhc" -name '*.so')
[ -z "$so" ] || { echo "s10: a .so under vhc/: $so" >&2; rc=2; }
exit $rc
