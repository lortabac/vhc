#!/bin/sh
# H5 scale spike: does the checker's time grow linearly with the size
# of one library? Throwaway, not part of make build.
#
# Method: gen.ss writes one library per shape and size (1k, 2k, 5k,
# 10k, 20k lines), each made of copies of one unit of code. Each file
# goes through tools/bench-check.ss on its own (one warm-up, then
# RUNS rounds, medians; no compile, except for flat), one process per
# file. From the medians of types_ms t(L) (L the real line count):
#   low    = (t(5k) - t(2k)) / (L(5k) - L(2k)), ms per 1000 lines
#   high   = (t(20k) - t(10k)) / (L(20k) - L(10k))
#   growth = high / low   (marginal costs, so the fixed cost drops out)
#   slope  = log-log least squares over the five points (for the record)
# low starts at 2k, not 1k: one GC is 13-15 ms, and at 1k it is a
# large share of a small time. The same numbers for front_ms, for
# reading only: it is a few ms per 1000 lines and its growth flips with
# where a GC lands. The rule is on types_ms only: growth <= 1.5
# linear; 1.5-2 borderline, run that shape again with 5 rounds; still
# over 1.5, or > 2, or a timeout: non-linear. Shapes:
#   flat      two small defines per unit, a growing top-level env
#   locals    one define with a let* of 40 bindings and two lambdas
#   group20   20 mutually recursive defines (one group of 20)
#   groupall  the same chain closed over the whole file: one group
#             (about 2500 defines at 20k lines). A worst case
#   deferred  opt tests, or on opts, value-of, find, when, quasiquote
#   match     a match on sx quoted data, 10 clauses, nested patterns
# No (ychr generated X) import in any shape: its source is read once
# per run, a fixed cost.
#
# Needs the tools of make build. Run from the repo root:
#   sh spikes/h5-checker/run.sh
# Env: RUNS (default 3), FLAT_COMPILE (1: also time Chez's compile of
# flat; default 1). Writes only under build/h5-scale.
set -eu
SCHEME=${SCHEME:-scheme}
RUNS=${RUNS:-3}
FLAT_COMPILE=${FLAT_COMPILE:-1}
out=build/h5-scale
shapes="flat locals group20 groupall deferred match"
sizes="1000 2000 5000 10000 20000"
timeout -k 10 900 make --no-print-directory build >/dev/null
# The YCHR runtime make build used.
ychr_dir=$(sed -n 's/^ychr dir: //p' build/.toolchain)
libdirs=".::build/obj:build/gen:$ychr_dir/scheme::build/ychr-rt"
rm -rf "$out"
mkdir -p "$out"
timeout -k 10 60 "$SCHEME" --script spikes/h5-checker/gen.ss "$out" >/dev/null

# bench SHAPE N RUNS: runs bench-check on one file. Its summary is in
# $out/res/SHAPE-nN/summary.txt, or the word timeout / failed there.
bench() {
  dir="$out/res/$1-n$2"
  rm -rf "$dir"
  mkdir -p "$dir"
  compile=0
  if [ "$1" = flat ] && [ "$FLAT_COMPILE" = 1 ]; then compile=1; fi
  status=0
  SCHEME="$SCHEME" VHC_LIBDIRS="$libdirs" BENCH_RUNS="$3" BENCH_COMPILE=$compile \
    BENCH_DIR="$dir" BENCH_CHILD_TIMEOUT="timeout -k 5 120" \
    timeout -k 10 900 "$SCHEME" --libdirs "$libdirs" --libexts .sls \
    --program tools/bench-check.ss "$out/$1/n$2.sls" >"$dir/report.txt" 2>&1 \
    || status=$?
  case $status in
    0) ;;
    3|124) echo timeout >"$dir/summary.txt" ;;
    *) echo failed >"$dir/summary.txt" ;;
  esac
}

# table SHAPE...: one row per size, then the growth lines per shape.
table() {
  printf '%-9s %6s %6s %5s %7s %7s %6s %6s %6s %8s %8s %8s\n' \
    shape N lines tops plain front types match store alloc_kb plain/kl types/kl
  for s in "$@"; do
    for n in $sizes; do
      f="$out/res/$s-n$n/summary.txt"
      if [ "$(cat "$f")" = timeout ] || [ "$(cat "$f")" = failed ]; then
        printf '%-9s %6s %s\n' "$s" "$n" "$(cat "$f")"
        continue
      fi
      tops=$(grep -c '^  (define' "$out/$s/n$n.sls")
      awk -v s="$s" -v n="$n" -v tops="$tops" '{
        for (i = 1; i < NF; i += 2) v[$i] = $(i + 1)
        kl = v["lines"] / 1000
        printf "%-9s %6s %6s %5s %7s %7s %6s %6s %6s %8s %8.1f %8.1f\n", s, n, v["lines"], tops,
          v["plain_ms"], v["front_ms"], v["types_ms"], v["match_ms"], v["store"],
          v["alloc_kb"], v["plain_ms"] / kl, v["types_ms"] / kl
      }' "$f"
    done
  done
  echo
  printf '%-9s %-6s %8s %8s %7s %7s %10s %9s %s\n' \
    shape what low high growth slope store/kl gc/run verdict
  for s in "$@"; do
    growth "$s"
  done
}

# growth SHAPE: the marginal costs and the growth for types_ms and
# front_ms, and the verdict for types_ms only: front_ms is a few ms
# per 1000 lines and its growth flips with where a GC lands. Also store per 1000 lines at 1k and 20k, and
# gc_ms / run_ms at 20k.
growth() {
  files=""
  for n in $sizes; do files="$files $out/res/$1-n$n/summary.txt"; done
  # shellcheck disable=SC2086
  if grep -qE '^(timeout|failed)' $files; then
    printf '%-9s %-6s %s\n' "$1" all "non-linear (timeout or failed)"
    return
  fi
  # shellcheck disable=SC2086
  cat $files | awk -v s="$1" '
    { for (i = 1; i < NF; i += 2) v[NR, $i] = $(i + 1) }
    function line(what, judge,   lo, hi, g, sx, sy, sxx, sxy, k, x, y, b, verdict) {
      lo = (v[3, what] - v[2, what]) / (v[3, "lines"] - v[2, "lines"]) * 1000
      hi = (v[5, what] - v[4, what]) / (v[5, "lines"] - v[4, "lines"]) * 1000
      g = (lo > 0) ? hi / lo : 999
      sx = sy = sxx = sxy = 0
      for (k = 1; k <= 5; k++) {
        x = log(v[k, "lines"]); y = log(v[k, what] > 0 ? v[k, what] : 0.1)
        sx += x; sy += y; sxx += x * x; sxy += x * y
      }
      b = (5 * sxy - sx * sy) / (5 * sxx - sx * sx)
      verdict = (g <= 1.5) ? "linear" : (g <= 2) ? "borderline" : "non-linear"
      if (!judge) verdict = "-"
      printf "%-9s %-6s %8.2f %8.2f %7.2f %7.2f %4.0f->%-5.0f %8.2f %s\n", s, what, lo, hi, g, b,
        v[1, "store"] / v[1, "lines"] * 1000, v[5, "store"] / v[5, "lines"] * 1000,
        v[5, "gc_ms"] / v[5, "run_ms"], verdict
    }
    END { line("types_ms", 1); line("front_ms", 0) }'
}

for s in $shapes; do
  for n in $sizes; do bench "$s" "$n" "$RUNS"; done
done

# Borderline on types_ms: run the shape again with 5 rounds.
again=""
for s in $shapes; do
  if growth "$s" | grep -q 'types_ms.*borderline'; then again="$again $s"; fi
done
for s in $again; do
  for n in $sizes; do bench "$s" "$n" 5; done
done

echo "h5-scale $(date -u +%Y-%m-%dT%H:%M:%SZ) runs $RUNS load $(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo ?)"
# shellcheck disable=SC2086
sed -n 2,4p "$out/res/flat-n1000/report.txt"
# shellcheck disable=SC2086
table $shapes
echo
echo "tops: top-level defines. store/kl: alive constraints per 1000 lines at 1k -> 20k."
echo "gc/run: gc_ms / run_ms at 20k. Times in ms, medians."
if [ -n "$again" ]; then echo "borderline at $RUNS rounds, run again with 5:$again"; fi
if [ "$FLAT_COMPILE" = 1 ]; then
  echo
  echo "flat, Chez compile of the same file (ratio plain / compile sum):"
  for n in $sizes; do
    printf '%6s ' "$n"
    grep -E 'compile sum|ratio  plain' "$out/res/flat-n$n/report.txt" | tr -s ' ' | tr '\n' ' '
    echo
  done
fi
echo
echo "plain wall over 2 s per 1000 lines (a stop):"
over=$(grep -H 's per 1000 lines (plain)' "$out"/res/*/report.txt |
  sed 's/^\([^:]*\):s per 1000 lines (plain) *\([0-9.]*\).*/\1 \2/' |
  awk '$2 > 2 { print "  " $1 " " $2 }')
echo "${over:-  none}"
