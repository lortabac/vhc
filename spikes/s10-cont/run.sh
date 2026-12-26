#!/bin/sh
# Spike S10 part 2 (M4/S05.T01): prompt#/control0# prototyped on the
# real runtime, patched in memory (patches.ss, cont.ss). Not in the
# build, not in ci. Plan: goals/m4/plans/s05-t01-plan.md (vhc-dev).
#
# Usage: run.sh [--quick] [--ghc GHC] SCHEME R
#   SCHEME     the Chez binary (absolute)
#   R          absolute dir outside the repo. We write only there:
#              v/VARIANT/build/gen (the generated config and platform),
#              noobj/ (an object dir that must stay empty), out/ (each
#              process's rows, stderr, /usr/bin/time line), ghc/ (the
#              native builds), s10c.tsv (all the rows), table.md (the
#              Q1 table)
#   --quick    the agents' mode: the sizes below marked quick. Not a
#              result.
#   --ghc GHC  also build ghc/*.hs with GHC (non-threaded, -O0 and
#              -O1, -outputdir under R/ghc) and compare their stdout,
#              stderr and exit status with ghc/expected/
# Steps: 1. the cases (both variants x fixed, mask-frames, kf1-outer,
# no-mask-frames; the stress at 2000 iterations quick, 10^4 full);
# 2. the Q1 bench (bench.ss mask: 3 rounds of 10^5 calls quick, 15 of
# 10^6 full; then rows.awk); 3. the costs (bench.ss cost, fixed and
# kf1-outer: 21 reps quick, 101 full); 4. GHC (--ghc). Before the
# bench, full mode waits up to S10C_LOAD_WAIT s (default 1200, quick
# 0) for the 1-minute load to go under 1. BENCH_CPU pins every
# Chez process (taskset).
# stdout: s10c.tsv (H, N, K, B, S, E, C, M, P, G rows; README).
# Exit 0 ok; 1 a check failed (a K row FAIL in fixed or mask-frames, a
# negative mode that did not fail its key rows or failed elsewhere, a
# patch that did not hit once, a library with an object file, a GHC
# output not as expected); 2 anything else (setup, a timeout, the
# guard).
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
MODES="fixed mask-frames kf1-outer no-mask-frames"

# The sizes.
if [ "$M2_QUICK" -eq 1 ]; then
  STRESS=2000; ROUNDS=3; CALLS=100000; REPS=21
  loadwait=${S10C_LOAD_WAIT:-0}
else
  STRESS=10000; ROUNDS=15; CALLS=1000000; REPS=101
  loadwait=${S10C_LOAD_WAIT:-1200}
fi
case $loadwait in
  ''|*[!0-9]*) m2_die "S10C_LOAD_WAIT must be a number of seconds: $loadwait" ;;
esac

# What each negative mode must break. key: rows (CASE:NAME) that must
# be FAIL. cases: the only cases where a FAIL row may be (kf1-outer:
# nondet re-enters a prompt frame copied into a region, as case 4).
neg_key() {
  case $1 in
    kf1-outer) echo "4:resume-2" ;;
    no-mask-frames) echo "5:mask-between-2 5:mask-between-delivery" ;;
  esac
}
neg_cases() {
  case $1 in
    kf1-outer) echo "2 4" ;;
    no-mask-frames) echo "5" ;;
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
      -v key="$(neg_key "$2")" -v cases="$(neg_cases "$2")" '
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
      if (mode == "fixed" || mode == "mask-frames") {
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
      ok = (mode == "fixed" || mode == "mask-frames")
      printf "N\t%s\t%s\t%s\t%s\n", variant, mode, (bad == "" ? "ok" : "FAIL"),
             (bad == "" ? (ok ? "all K rows ok" : nf " FAIL rows, key rows failed") : bad)
      exit (bad == "" ? 0 : 1)
    }
  ' "$3" "$1"
}

rc=0
: > "$R/s10c.tsv"
m2_h_rows run.sh >> "$R/s10c.tsv"

# failed: a check failed (rc 1, unless rc is 2 already).
failed() { [ $rc -eq 2 ] || rc=1; }

# run_scheme TAG SECS OUT VARIANT SCRIPT ARG...: one Chez process at
# level 2, pinned by BENCH_CPU, under /usr/bin/time. Adds its P row
# (P TAG wall_s cpu_s rss_kb). Status: Chez's, or 2 on a timeout.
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
    "$O/$rs_tag.time" >> "$R/s10c.tsv" 2> /dev/null
  case $rs_rc in
    0) return 0 ;;
    124|137) echo "s10c: $rs_tag: timeout after $rs_secs s" >&2; return 2 ;;
    *) echo "s10c: $rs_tag: exit $rs_rc (see $O/$rs_tag.err)" >&2; return 2 ;;
  esac
}

# 1. The cases.
for v in $VARIANTS; do
  for m in $MODES; do
    out=$O/cases-$v-$m.tsv
    if ! run_scheme "cases-$v-$m" 600 "$out" "$v" "$HERE/cases.ss" "$m" "$M2_ROOT" "$HERE" \
         "$STRESS"; then
      rc=2
      continue
    fi
    awk -F '\t' -v v="$v" -v m="$m" '$1 == "K" { print "K\t" v "\t" m "\t" $2 "\t" $3 "\t" $4 "\t" $5 }' \
      "$out" >> "$R/s10c.tsv"
    check_run "$out" "$m" "$O/cases-$v-fixed.tsv" "$v" >> "$R/s10c.tsv" || failed
  done
done

# patch_ok FILE: every H patch row hit once, every objfile is #f.
patch_ok() {
  awk -F '\t' '$1 == "H" && $2 == "patch" && $5 != 1 { bad = 1 }
    $1 == "H" && $2 == "objfile" && $4 != "#f" { bad = 1 }
    END { exit bad }' "$1"
}

# The bench waits for a quiet machine.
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
printf 'H\tload-bench\t%s\twaited %s s\n' "$load" "$waited" >> "$R/s10c.tsv"

# 2. The Q1 bench, per variant. S and E rows get the variant after
# their tag.
: > "$R/table.md"
for v in $VARIANTS; do
  if run_scheme "bench-$v" 3600 "$O/bench-$v.tsv" "$v" "$HERE/bench.ss" mask "$ROUNDS" \
       "$CALLS" "$M2_ROOT" "$HERE"; then
    patch_ok "$O/bench-$v.tsv" || { echo "s10c: bench-$v: a patch not hit once" >&2; failed; }
    awk -F '\t' -v v="$v" '$1 == "B" { print "B\t" v "\t" $2 "\t" $3 "\t" $4 "\t" $5 }' \
      "$O/bench-$v.tsv" >> "$R/s10c.tsv"
    if awk -v what=rows -f "$HERE/rows.awk" "$O/bench-$v.tsv" > "$O/bench-stats-$v.tsv" &&
       { printf '### %s\n\n' "$v"; awk -v what=table -f "$HERE/rows.awk" "$O/bench-$v.tsv"; echo; } \
         >> "$R/table.md"; then
      awk -F '\t' -v v="$v" 'BEGIN { OFS = "\t" } { $1 = $1 "\t" v; print }' \
        "$O/bench-stats-$v.tsv" >> "$R/s10c.tsv"
    else
      failed
    fi
  else
    rc=2
  fi
done

# 3. The costs and the memory, per variant, fixed and kf1-outer.
for v in $VARIANTS; do
  for m in fixed kf1-outer; do
    if run_scheme "cost-$v-$m" 3600 "$O/cost-$v-$m.tsv" "$v" "$HERE/bench.ss" cost "$m" \
         "$REPS" "$M2_ROOT" "$HERE"; then
      patch_ok "$O/cost-$v-$m.tsv" || { echo "s10c: cost-$v-$m: a patch not hit once" >&2; failed; }
      awk -F '\t' -v v="$v" 'BEGIN { OFS = "\t" } $1 == "C" || $1 == "M" { $1 = $1 "\t" v; print }' \
        "$O/cost-$v-$m.tsv" >> "$R/s10c.tsv"
    else
      rc=2
    fi
  done
done

# 4. The native GHC checks: G NAME OPT ok|FAIL. thunk_between at -O0
# only (GHC's Note [Detecting illegal captures is not guaranteed]).
# cont_stack_overflow gets its all.T RTS options (small stack chunks).
if [ -n "$GHC" ]; then
  for f in "$HERE"/ghc/*.hs; do
    name=$(basename "$f" .hs)
    [ "$name" = ContIO ] && continue
    for opt in O0 O1; do
      [ "$name" = thunk_between ] && [ "$opt" = O1 ] && continue
      d=$R/ghc/$opt/$name
      rm -rf "$d"
      mkdir -p "$d" || m2_die "cannot make $d"
      if [ "$name" = cont_stack_overflow ]; then
        set -- "-with-rtsopts=-ki1k -kc2k -kb256"
      else
        set --
      fi
      if ! timeout -k 10 600 "$GHC" "-$opt" "-i$HERE/ghc" -outputdir "$d" -o "$d/$name" "$@" \
           "$f" > "$d/build.log" 2>&1; then
        echo "s10c: ghc $name -$opt failed (see $d/build.log)" >&2
        rc=2
        continue
      fi
      (cd "$d" && timeout -k 10 60 "./$name" > run.out 2> run.err; echo $? > run.exit)
      exp=$HERE/ghc/expected/$name
      bad=
      cmp -s "$d/run.out" "$exp.out" || bad="$bad stdout"
      if [ -f "$exp.err" ]; then
        cmp -s "$d/run.err" "$exp.err" || bad="$bad stderr"
      else
        [ -s "$d/run.err" ] && bad="$bad stderr"
      fi
      want=0
      [ -f "$exp.exit" ] && want=$(cat "$exp.exit")
      [ "$(cat "$d/run.exit")" = "$want" ] || bad="$bad exit:$(cat "$d/run.exit")"
      if [ -z "$bad" ]; then
        printf 'G\t%s\t%s\tok\n' "$name" "$opt" >> "$R/s10c.tsv"
      else
        printf 'G\t%s\t%s\tFAIL\t%s\n' "$name" "$opt" "$bad" >> "$R/s10c.tsv"
        failed
      fi
    done
  done
fi

printf 'H\tload-end\t%s\n' "$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo unknown)" \
  >> "$R/s10c.tsv"
cat "$R/s10c.tsv"

[ -z "$(ls -A "$R/noobj")" ] || { echo "s10c: $R/noobj is not empty" >&2; rc=2; }
so=$(find "$M2_ROOT/vhc" -name '*.so')
[ -z "$so" ] || { echo "s10c: a .so under vhc/: $so" >&2; rc=2; }
exit $rc
