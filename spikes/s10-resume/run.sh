#!/bin/sh
# Spike S10 part 1 (M4/S02.T01): resumption of frozen thunks on the
# real runtime, patched in memory (patches.ss). Not in the build, not
# in ci. Plan: goals/m4/plans/s02-t01-plan.md.
#
# Usage: run.sh [--quick] [--ghc GHC] SCHEME R
#   SCHEME     the Chez binary (absolute)
#   R          absolute dir outside the repo. We write only there:
#              v/VARIANT/build/gen (the generated config and platform),
#              noobj/ (an object dir that must stay empty), out/ (each
#              run's rows and stderr), ghc/ (the native builds),
#              old/thunk.sls (thunk.sls before D277, from git),
#              s10.tsv (all the rows), table.md (the bench table)
#   --quick    the agents' mode: the sizes below marked quick. Not a
#              result.
#   --ghc GHC  also build ghc/*.hs with GHC (non-threaded, -O0 and
#              -O1, -outputdir under R/ghc) and compare their stdout
#              with ghc/expected/
# Steps: the cases (both variants, fixed, reread and every naive copy);
# entry.ss (the check between force-thunk's read and claim, and the
# race on the real runtime, on thunk.sls before D277 (commit 3143177,
# from git, into R/old) and reread); the stress
# (stress.ss: stress-reread, the clean copy, at 10^4 chains quick,
# 10^6 full; the plan's copy and the three broken copies at 2000
# quick, 10^4 full; stress-wakeafter like the clean one, bounded at 30
# s quick, 300 s full); the bench (bench.ss force: 3 rounds of 10^6
# forces quick, 15 of 5*10^6 full; then rows.awk); the costs (bench.ss
# cost, kf by call/cc and by call/1cc: 21 repetitions quick, 101
# full). Before the bench, full mode waits up to S10_LOAD_WAIT s
# (default 1200, quick 0) for the 1-minute load to go under 1.
# BENCH_CPU pins the stress, the bench and the costs (taskset).
# stdout: s10.tsv (H, N, W, X, S, E, F, D, C, M, P, G rows; README).
# Exit 0 ok; 1 a check failed (a K row FAIL in fixed or reread, a
# naive copy that did not fail its target or failed elsewhere, a
# stress copy not as expected, a patch that did not hit once, a
# library with an object file, a GHC output not as expected); 2
# anything else (setup, a timeout, the guard).
set -u
LC_ALL=C
export LC_ALL

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$(CDPATH= cd -- "$HERE/../m2-bench" && pwd -P)
. "$M2_BENCH/common.sh"

usage="usage: run.sh [--quick] [--ghc GHC] SCHEME R"
M2_QUICK=0
GHC=
while [ $# -gt 0 ]; do
  case $1 in
    --quick) M2_QUICK=1; shift ;;
    --ghc) [ $# -ge 2 ] || m2_die "$usage"; GHC=$2; shift 2 ;;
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

# thunk.sls before D277 (H1 fixed the entry race on master). entry.ss
# and the bench start from it: head and race-head show the old entry,
# and the bench's before is the entry the spike measured.
OLD_REV=3143177
OLD_THUNK=$R/old/thunk.sls
mkdir -p "$R/old" || m2_die "cannot make $R/old"
git -C "$M2_ROOT" show "$OLD_REV:vhc/runtime/thunk.sls" > "$OLD_THUNK" \
  || m2_die "cannot read thunk.sls at $OLD_REV"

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
      if (mode == "fixed" || mode == "reread") {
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
             (bad == "" ? (mode == "fixed" || mode == "reread" ? "all K rows ok" : nf " FAIL rows, key rows failed") : bad)
      exit (bad == "" ? 0 : 1)
    }
  ' "$3" "$1"
}

rc=0
: > "$R/s10.tsv"
m2_h_rows run.sh >> "$R/s10.tsv"
printf 'H\told-thunk\t%s\n' "$OLD_REV" >> "$R/s10.tsv"
for v in $VARIANTS; do
  for m in fixed reread $NAIVE; do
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

# The sizes.
if [ "$M2_QUICK" -eq 1 ]; then
  CHAINS=10000; CHAINS_SMALL=2000; STRESS_SECS=240; STRESS_TIMEOUT=600
  WAKEAFTER_SECS=30
  ROUNDS=3; FORCES=1000000; REPS=21; BENCH_TIMEOUT=600
  loadwait=${S10_LOAD_WAIT:-0}
else
  CHAINS=1000000; CHAINS_SMALL=10000; STRESS_SECS=5400; STRESS_TIMEOUT=7200
  WAKEAFTER_SECS=300
  ROUNDS=15; FORCES=5000000; REPS=101; BENCH_TIMEOUT=3600
  loadwait=${S10_LOAD_WAIT:-1200}
fi
case $loadwait in
  ''|*[!0-9]*) m2_die "S10_LOAD_WAIT must be a number of seconds: $loadwait" ;;
esac
LIBDIRS="$M2_ROOT::$R/noobj:$R/v/internal/build/gen"

# run_scheme TAG SECS OUT SCRIPT ARG...: one Chez process at level 2,
# internal variant, pinned by BENCH_CPU, under /usr/bin/time. Adds its
# P row (P TAG wall_s cpu_s rss_kb). Status: Chez's, or 2 on a
# timeout.
run_scheme() {
  rs_tag=$1 rs_secs=$2 rs_out=$3
  shift 3
  # $pin is empty or "taskset -c N": no quotes, on purpose.
  timeout -k 10 "$rs_secs" /usr/bin/time -f '%e %U %S %M' -o "$O/$rs_tag.time" \
    $pin "$SCHEME" -q --optimize-level 2 --libdirs "$LIBDIRS" --libexts .sls \
    --script "$@" > "$rs_out" 2> "$O/$rs_tag.err"
  rs_rc=$?
  awk -v tag="$rs_tag" 'NF == 4 && $1 ~ /^[0-9.]+$/ {
      printf "P\t%s\t%s\t%.2f\t%s\n", tag, $1, $2 + $3, $4 }' \
    "$O/$rs_tag.time" >> "$R/s10.tsv" 2> /dev/null
  case $rs_rc in
    0) return 0 ;;
    124|137) echo "s10: $rs_tag: timeout after $rs_secs s" >&2; return 2 ;;
    *) echo "s10: $rs_tag: exit $rs_rc (see $O/$rs_tag.err)" >&2; return 2 ;;
  esac
}

# failed: a check failed (rc 1, unless rc is 2 already).
failed() { [ $rc -eq 2 ] || rc=1; }

# patch_ok FILE: every H patch row hit once, every objfile is #f.
patch_ok() {
  awk -F '\t' '$1 == "H" && $2 == "patch" && $5 != 1 { bad = 1 }
    $1 == "H" && $2 == "objfile" && $4 != "#f" { bad = 1 }
    END { exit bad }' "$1"
}

# 1. entry.ss. Mode window: X head|reread FORCES FIRES BAD; head must
# have BAD = FORCES (a check on every force between the read and the
# claim: a Chez change that moves it shows here), reread BAD 0. The
# race (X race-head|race-reread THUNKS FORCES RUN-TWICE WRONG ERRORS):
# race-head's counts are the finding (reported, not checked: a timing
# race); race-reread must be 0 0 0.
entry_ok=1
for m in window race-head race-reread; do
  if run_scheme "entry-$m" 300 "$O/entry-$m.tsv" "$HERE/entry.ss" "$M2_ROOT" "$HERE" "$m" \
       "$OLD_THUNK"; then
    grep '^X' "$O/entry-$m.tsv" >> "$R/s10.tsv"
    patch_ok "$O/entry-$m.tsv" || entry_ok=0
  else
    rc=2
    entry_ok=0
  fi
done
cat "$O"/entry-*.tsv 2> /dev/null | awk -F '\t' -v ok0="$entry_ok" '
  $1 == "X" && $2 == "head" { head = ($3 == $5) }
  $1 == "X" && $2 == "reread" { rr = ($5 == 0) }
  $1 == "X" && $2 == "race-reread" { race = ($5 == 0 && $6 == 0 && $7 == 0) }
  END {
    bad = ""
    if (!ok0) bad = bad " a-run-or-patch"
    if (!head) bad = bad " head-bad-not-forces"
    if (!rr) bad = bad " reread-bad"
    if (!race) bad = bad " race-reread-not-0"
    printf "N\tentry\t-\t%s\t%s\n", (bad == "" ? "ok" : "FAIL"),
      (bad == "" ? "head trips on every force, reread never; race-reread 0 0 0" : bad)
    exit (bad == "" ? 0 : 1)
  }' >> "$R/s10.tsv" || failed

# 2. The stress. W rows: W MODE KEY VALUE. stress-reread is the clean
# copy: everything 0 or right, and the wake path taken
# (updates-with-waiters > 0). stress (the plan's entry) must trip
# bad-hot (the finding of entry.ss). stress-claim and stress-write
# must trip bad-hot = polls, stress-freeze bad-t2 = polls. These must
# finish with every value and counter right. stress-wakeafter (HEAD's
# wake after the enable) must fail to finish (lost wakeups: not-done >
# 0), with no bad fire.
stress_check() {
  awk -F '\t' -v mode="$1" '
    $1 == "W" { w[$3] = $4 }
    END {
      bad = ""
      hot = w["bad-hot"] + 0; t2 = w["bad-t2"] + 0; polls = w["polls"] + 0
      if (mode == "stress-wakeafter") {
        if (w["finished"] != "#f" || w["not-done"] + 0 == 0) bad = bad " finished:no-lost-wakeup"
        if (hot || t2) bad = bad " bad-hot=" hot " bad-t2=" t2
      } else {
        if (w["finished"] != "#t") bad = bad " not-finished"
        if (w["fires-ge-forces"] != "#t") bad = bad " fires<forces"
        split("wrong bad-exn errors not-done counters-bad running-left", zs, " ")
        for (i in zs) if (w[zs[i]] != "0") bad = bad " " zs[i] "=" w[zs[i]]
        if (w["interrupts-on"] != "#t") bad = bad " interrupts-off"
        if (mode == "stress-reread") {
          if (hot || t2) bad = bad " bad-hot=" hot " bad-t2=" t2
          if (w["updates-with-waiters"] + 0 == 0) bad = bad " wake-path-not-taken"
        }
        else if (mode == "stress-freeze") { if (!t2 || hot || t2 != polls) bad = bad " bad-hot=" hot " bad-t2=" t2 " polls=" polls }
        else if (mode == "stress") { if (!hot || t2) bad = bad " bad-hot=" hot " bad-t2=" t2 }
        else { if (!hot || t2 || hot != polls) bad = bad " bad-hot=" hot " bad-t2=" t2 " polls=" polls }
      }
      printf "N\tstress\t%s\t%s\t%s\n", mode, (bad == "" ? "ok" : "FAIL"),
        (bad == "" ? "bad-hot " hot " bad-t2 " t2 " polls " polls " fires " w["fires"] \
                     " forces " w["forces"] " us-fires " w["us-fires"] \
                     " gap-deliveries " w["gap-deliveries"] \
                     " updates-with-waiters " w["updates-with-waiters"] \
                     " not-done " w["not-done"] : bad)
      exit (bad == "" ? 0 : 1)
    }' "$2"
}
for m in stress-reread stress stress-claim stress-write stress-freeze stress-wakeafter; do
  n=$CHAINS_SMALL
  secs=$STRESS_SECS
  [ $m = stress-reread ] && n=$CHAINS
  # It hangs by design: its bounded wait is the run's length.
  [ $m = stress-wakeafter ] && { n=$CHAINS; secs=$WAKEAFTER_SECS; }
  if run_scheme "$m" "$STRESS_TIMEOUT" "$O/$m.tsv" "$HERE/stress.ss" "$m" "$n" "$secs" \
       "$M2_ROOT" "$HERE"; then
    grep '^W' "$O/$m.tsv" >> "$R/s10.tsv"
    if patch_ok "$O/$m.tsv"; then
      stress_check "$m" "$O/$m.tsv" >> "$R/s10.tsv" || failed
    else
      printf 'N\tstress\t%s\tFAIL\ta patch not hit once, or an object file\n' "$m" >> "$R/s10.tsv"
      failed
    fi
  else
    rc=2
  fi
done

# 3. The bench, after a wait for a quiet machine.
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
printf 'H\tload-bench\t%s\twaited %s s\n' "$load" "$waited" >> "$R/s10.tsv"
mkdir -p "$O/forms" || m2_die "cannot make $O/forms"
if run_scheme bench "$BENCH_TIMEOUT" "$O/bench.tsv" "$HERE/bench.ss" force "$ROUNDS" "$FORCES" \
     "$M2_ROOT" "$HERE" "$O/forms" "$OLD_THUNK"; then
  grep '^[BF]	' "$O/bench.tsv" >> "$R/s10.tsv"
  if awk -v what=rows -f "$HERE/rows.awk" "$O/bench.tsv" > "$O/bench-stats.tsv" &&
     awk -v what=table -f "$HERE/rows.awk" "$O/bench.tsv" > "$R/table.md"; then
    cat "$O/bench-stats.tsv" >> "$R/s10.tsv"
  else
    failed
  fi
  # The structural check: force-thunk after cp0. D A:B same|differs.
  for pair in before-1:before-2 after-1:after-2 before-1:after-1 after-1:reread-1 after-1:fallback-1; do
    a=${pair%%:*} b=${pair#*:}
    if diff -u "$O/forms/force-thunk-$a.ss" "$O/forms/force-thunk-$b.ss" \
         > "$O/forms/$a-$b.diff"; then
      printf 'D\t%s\t%s\tsame\n' "$a" "$b" >> "$R/s10.tsv"
    else
      printf 'D\t%s\t%s\tdiffers\t%s\n' "$a" "$b" \
        "$(grep -c '^[-+][^-+]' "$O/forms/$a-$b.diff") changed lines" >> "$R/s10.tsv"
    fi
  done
else
  rc=2
fi

# 4. The costs and the memory, kf by call/cc (fixed) and by call/1cc.
for m in fixed bench-kf1; do
  if run_scheme "cost-$m" "$BENCH_TIMEOUT" "$O/cost-$m.tsv" "$HERE/bench.ss" cost "$m" "$REPS" \
       "$M2_ROOT" "$HERE"; then
    grep '^[CM]	' "$O/cost-$m.tsv" >> "$R/s10.tsv"
    patch_ok "$O/cost-$m.tsv" || { echo "s10: cost-$m: a patch not hit once" >&2; failed; }
  else
    rc=2
  fi
done

# 5. The native GHC checks: G NAME OPT ARG ok|FAIL.
if [ -n "$GHC" ]; then
  for f in "$HERE"/ghc/*.hs; do
    name=$(basename "$f" .hs)
    case $name in
      nested) runs="CD DC" ;;
      *) runs="-" ;;
    esac
    for opt in O0 O1; do
      d=$R/ghc/$opt/$name
      mkdir -p "$d" || m2_die "cannot make $d"
      if ! timeout -k 10 600 "$GHC" "-$opt" -outputdir "$d" -o "$d/$name" "$f" \
           > "$d/build.log" 2>&1; then
        echo "s10: ghc $name -$opt failed (see $d/build.log)" >&2
        rc=2
        continue
      fi
      for a in $runs; do
        if [ "$a" = - ]; then
          exp=$HERE/ghc/expected/$name.out
          timeout -k 10 60 "$d/$name" > "$d/run.out" 2> "$d/run.err"
        else
          exp=$HERE/ghc/expected/$name-$a.out
          timeout -k 10 60 "$d/$name" "$a" > "$d/run.out" 2> "$d/run.err"
        fi
        if cmp -s "$d/run.out" "$exp"; then
          printf 'G\t%s\t%s\t%s\tok\n' "$name" "$opt" "$a" >> "$R/s10.tsv"
        else
          printf 'G\t%s\t%s\t%s\tFAIL\t%s\n' "$name" "$opt" "$a" "$(tr '\n' ' ' < "$d/run.out")" \
            >> "$R/s10.tsv"
          failed
        fi
      done
    done
  done
fi

printf 'H\tload-end\t%s\n' "$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo unknown)" \
  >> "$R/s10.tsv"
cat "$R/s10.tsv"

[ -z "$(ls -A "$R/noobj")" ] || { echo "s10: $R/noobj is not empty" >&2; rc=2; }
so=$(find "$M2_ROOT/vhc" -name '*.so')
[ -z "$so" ] || { echo "s10: a .so under vhc/: $so" >&2; rc=2; }
exit $rc
