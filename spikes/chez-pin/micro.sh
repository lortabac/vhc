#!/bin/sh
# Micro-benchmarks (P/S07.T01). Not in the build, not in ci.
# Usage: micro.sh SCHEME [SCRATCH]
#   SCHEME: the Chez binary.
#   SCRATCH: where we write (default build/spikes/chez-pin under the
#   repo root). We write only micro.out and micro.time there.
# Environment:
#   MICRO_CPU  if set, run on that CPU (taskset -c MICRO_CPU). Off by
#              default. The 2026-11 feasibility runs used CPU 2.
#   MICRO_N, MICRO_RUNS  passed to micro.ss (development only).
# stdout: TSV. H rows first (H key value: chez, date, binary, cpu),
# then rows tag chez value min max unit runs note: micro.ss's rows and
# the process rows (wall, user + sys, max RSS of the whole run).
# Exit: micro.ss's exit code (1 wrong result, 2 bad setup), or 1 for a
# bad argument. Takes about 30 s.
# Sandbox numbers are relative only (D117).
set -u

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(dirname "$(dirname "$here")")

die() { echo "micro.sh: $*" >&2; exit 1; }

[ $# -ge 1 ] && [ $# -le 2 ] || die "usage: micro.sh SCHEME [SCRATCH]"
SCHEME=$1
SCRATCH=${2:-$root/build/spikes/chez-pin}
CPU=${MICRO_CPU:-}
[ -x "$SCHEME" ] || die "not executable: $SCHEME"
[ -x /usr/bin/time ] || die "no /usr/bin/time"
pin=
if [ -n "$CPU" ]; then
  case $CPU in *[!0-9]*) die "MICRO_CPU must be a CPU number" ;; esac
  command -v taskset > /dev/null || die "MICRO_CPU set but no taskset"
  pin="taskset -c $CPU"
fi
mkdir -p "$SCRATCH" || die "cannot make $SCRATCH"

# $pin is empty or "taskset -c N": no quotes, on purpose.
timeout 600 /usr/bin/time -f '%e %U %S %M' -o "$SCRATCH/micro.time" \
  $pin "$SCHEME" -q --optimize-level 3 --script "$here/micro.ss" \
  > "$SCRATCH/micro.out"
rc=$?
if [ $rc -ne 0 ]; then
  echo "micro.sh: micro.ss failed (exit $rc)" >&2
  exit $rc
fi

chez=$(sed -n '1s/^[^	]*	\([^	]*\)	.*/\1/p' "$SCRATCH/micro.out")
[ -n "$chez" ] || die "no rows in $SCRATCH/micro.out"

printf 'H\tchez\t%s\n' "$chez"
printf 'H\tdate\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
printf 'H\tbinary\t%s\n' "$SCHEME"
printf 'H\tcpu\t%s\n' "${CPU:-any}"
cat "$SCRATCH/micro.out"
# /usr/bin/time writes one line: wall user sys rss_kb.
awk -v chez="$chez" '
  function row(tag, v, unit, note) {
    printf "%s\t%s\t%s\t%s\t%s\t%s\t1\t%s\n", tag, chez, v, v, v, unit, note
  }
  NF == 4 {
    row("micro.process-wall", $1, "s", "whole micro.ss run")
    row("micro.process-cpu", sprintf("%.2f", $2 + $3), "s", "user + sys")
    row("micro.process-rss", $4, "KiB", "max RSS (D117)")
    found = 1
  }
  END { if (!found) exit 1 }
' "$SCRATCH/micro.time" || die "bad $SCRATCH/micro.time"
