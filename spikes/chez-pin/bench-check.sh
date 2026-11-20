#!/bin/sh
# H5 bench-check (P/S07.T05: spec §2.1 H5, §4 M0, §13 S1, D155). Not in
# the build, not in ci.
# Usage: bench-check.sh SCHEME SCRATCH
#   SCHEME: the Chez binary. Only the pinned version (tools/chez-version)
#   runs: check-tools.sh refuses another, no way round it (D179). Any
#   other version gives an n/a row.
#   SCRATCH: where we write: bench/ (BENCH_DIR) and report.txt. The
#   build itself goes to build/ in the repo root, as make does.
# We run `make bench-check SCHEME=...` from the repo root under timeout
# and turn its report into TSV rows (tag chez value min max unit runs
# note), after H rows. The 10.3.0 baseline is D155's reference number:
# 0.89x, 0.053 s per 1000 lines (2026-11-17).
# Environment:
#   BENCH_CPUS    if set, a taskset -c list for make. Off by default.
#   BENCH_RUNS    counted rounds (make's default 5)
#   BENCH_REPORT  FILE: parse that report, run nothing (for tests).
#   H5_TIMEOUT total limit in s (default 1800)
# Exit: 1 if make fails or the report cannot be read, 2 for a bad setup.
# Takes 5-10 min (Long run). Needs an idle machine (D117).
set -u

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(dirname "$(dirname "$here")")

die() { echo "bench-check.sh: $*" >&2; exit 2; }
bad() { echo "bench-check.sh: $*" >&2; exit 1; }

[ $# -eq 2 ] || die "usage: bench-check.sh SCHEME SCRATCH"
SCHEME=$1
SCRATCH=$2
CPU=${BENCH_CPUS:-}
RUNS=${BENCH_RUNS:-}
LIMIT=${H5_TIMEOUT:-1800}
REPORT=${BENCH_REPORT:-}
pin=
if [ -n "$CPU" ]; then
  case $CPU in *[!0-9,-]*) die "BENCH_CPUS must be a taskset list" ;; esac
  command -v taskset > /dev/null || die "BENCH_CPUS set but no taskset"
  pin="taskset -c $CPU"
fi
case $RUNS in *[!0-9]*) die "BENCH_RUNS must be a number" ;; esac
[ "${RUNS:-1}" -ge 1 ] || die "BENCH_RUNS must be >= 1"
case $LIMIT in '' | *[!0-9]*) die "H5_TIMEOUT must be a number" ;; esac
[ -n "$REPORT" ] && [ ! -f "$REPORT" ] && die "no report: $REPORT"
case $SCHEME in
  /*) ;;
  *) SCHEME=$(pwd)/$SCHEME ;;
esac
[ -x "$SCHEME" ] || die "not executable: $SCHEME"
case $SCHEME in
  *[[:space:]]*) die "no spaces in SCHEME: $SCHEME" ;;
esac
pinned=$(tr -d ' \t\r\n' < "$root/tools/chez-version") ||
  die "cannot read tools/chez-version"
chez=$(timeout 20 "$SCHEME" --version 2>&1) || die "cannot run $SCHEME --version"
chez=$(printf '%s' "$chez" | tr -d '\r\n')

row() {
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$chez" "$2" "$3" "$4" \
    "$5" "$6" "$7"
}
base="10.3.0 (D155, 2026-11-17): 0.89x, 0.053 s per 1000 lines"

printf 'H\tchez\t%s\n' "$chez"
printf 'H\tdate\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
printf 'H\tbinary\t%s\n' "$SCHEME"
printf 'H\tcpu\t%s\n' "${CPU:-any}"
printf 'H\tnproc\t%s\n' "$($pin nproc 2> /dev/null || echo 0)"
printf 'H\tload-start\t%s\n' "$(cut -d ' ' -f 1 /proc/loadavg 2> /dev/null)"

if [ "$chez" != "$pinned" ]; then
  row h5.ratio n/a - - x 0 \
    "check-tools.sh refuses Chez $chez (D179); baseline $base"
  row h5.per-1000-lines n/a - - s 0 "same; baseline $base"
  exit 0
fi

mkdir -p "$SCRATCH" || die "cannot make $SCRATCH"
SCRATCH=$(cd "$SCRATCH" && pwd) || die "bad SCRATCH"
case $SCRATCH in
  *[[:space:]]*) die "no spaces in SCRATCH: $SCRATCH" ;;
  /?*) ;;
  *) die "bad SCRATCH: $SCRATCH" ;;
esac
out=$SCRATCH/report.txt
printf 'H\treport\t%s\n' "$out"

if [ -n "$REPORT" ]; then
  cp "$REPORT" "$out" || bad "cannot copy the report"
else
  B=$SCRATCH/bench-check.bench
  case $B in /?*/bench-check.bench) rm -rf -- "$B" ;; *) die "bad bench dir: $B" ;; esac
  mkdir -p "$B" || die "cannot make $B"
  # make runs in the repo root. $pin is empty or "taskset -c L".
  cd "$root" || die "cannot cd to $root"
  runs_arg=
  [ -n "$RUNS" ] && runs_arg="BENCH_RUNS=$RUNS"
  # The caller's BENCH_COMPILE, BENCH_PATHS and BENCH_TIMEOUT (make's)
  # must not change the workload.
  unset BENCH_COMPILE BENCH_PATHS BENCH_TIMEOUT
  BENCH_DIR=$B timeout "$LIMIT" $pin make bench-check SCHEME="$SCHEME" \
    BENCH_COMPILE=1 $runs_arg > "$out" 2> "$SCRATCH/report.err"
  r=$?
  [ $r -eq 0 ] || bad "make bench-check failed with $r (see $out and $SCRATCH/report.err)"
fi
printf 'H\tload-end\t%s\n' "$(cut -d ' ' -f 1 /proc/loadavg 2> /dev/null)"

# The report's lines:
#   total (N units)   LINES ...
#   plain typed     X s  [MIN MAX]
#   compile sum     X s  [MIN MAX]  (whole process Y s)
#   ratio  plain / compile sum     R
#   s per 1000 lines (plain)       V ...
#   H5 threshold: under|OVER ...
awk -v chez="$chez" -v base="$base" '
function row(tag, v, lo, hi, unit, note) {
  printf "%s\t%s\t%s\t%s\t%s\t%s\t%d\t%s\n", tag, chez, v, lo, hi, unit, runs, note
}
function rng(s,   t) { t = s; gsub(/[\[\]]/, "", t); return t }
/^runs: / { runs = $2 }
/^total \(/ { sub(/^[^)]*\)[ ]*/, ""); lines = $1 }
/^plain typed / { pv = $3; pl = rng($5); ph = rng($6) }
/^compile sum / { cv = $3; cl = rng($5); ch = rng($6) }
/^ratio  plain \/ compile sum/ { rv = $6 }
/^s per 1000 lines \(plain\)/ { lv = $6 }
/^H5 threshold:/ { th = $3 }
END {
  if (cv == "-") {
    print "bench-check.sh: the report has no compile step (BENCH_COMPILE=0?)" > "/dev/stderr"; exit 1
  }
  if (runs == "" || lines == "" || pv == "" || cv == "" || rv == "" || lv == "" || th == "") {
    print "bench-check.sh: cannot read the report" > "/dev/stderr"; exit 1
  }
  kl = lines / 1000
  # min and max come from the rounded numbers of the report (2 or 3 decimals): about +-0.01.
  note = "plain / compile sum, min = best plain over worst compile; baseline " base
  row("h5.ratio", rv, sprintf("%.2f", pl / ch), sprintf("%.2f", ph / cl), "x", note)
  row("h5.per-1000-lines", lv, sprintf("%.3f", pl / kl), sprintf("%.3f", ph / kl), "s",
      "plain typed check, " lines " lines; baseline " base)
  row("h5.plain", pv, pl, ph, "s", "make check workload, wall")
  row("h5.compile-sum", cv, cl, ch, "s", "Chez compile of the same files")
  row("h5.lines", lines, lines, lines, "lines", "units counted")
  printf "h5.threshold\t%s\t%s\t-\t-\t-\t%d\tD155: flag if ratio > 10 or > 2 s per 1000 lines\n", chez, th, runs
}' "$out" || bad "bad report in $out"
