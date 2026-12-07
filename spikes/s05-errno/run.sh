#!/bin/sh
# Cost of errno per foreign call (M3/S05.T03). Not in ci.
# Usage: spikes/s05-errno/run.sh SCHEME, from the repo root, after
# make build.
# Environment: MICRO_CPU, if set, runs on that CPU (taskset -c).
# stdout: H rows (chez, date, cpu, load), then bench.ss's TSV.
# Sandbox numbers are relative only (D117).
set -u

die() { echo "run.sh: $*" >&2; exit 1; }

[ $# -eq 1 ] || die "usage: run.sh SCHEME"
SCHEME=$1
CPU=${MICRO_CPU:-}
[ -x "$SCHEME" ] || die "not executable: $SCHEME"
[ -d build/obj/vhc/runtime ] || die "run make build first, from the repo root"
pin=
if [ -n "$CPU" ]; then
  case $CPU in *[!0-9]*) die "MICRO_CPU must be a CPU number" ;; esac
  command -v taskset > /dev/null || die "MICRO_CPU set but no taskset"
  pin="taskset -c $CPU"
fi

printf 'H\tchez\t%s\n' "$("$SCHEME" --version 2>&1)"
printf 'H\tdate\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
printf 'H\tcpu\t%s\n' "${CPU:-any}"
printf 'H\tload\t%s\n' "$(cut -d' ' -f1-3 /proc/loadavg)"
printf 'tag\tvalue\tmin\tmax\tunit\truns\n'
# $pin is empty or "taskset -c N": no quotes, on purpose.
timeout -s KILL 60 $pin "$SCHEME" -q --libdirs '.::build/obj:build/gen' --libexts .sls \
  --optimize-level 2 --script spikes/s05-errno/bench.ss
