#!/bin/sh
# Threaded compile (P/S07.T03: spec §10.7, §9.1 collect-trip-bytes).
# Not in the build, not in ci.
# Usage: threads.sh SCHEME [SCRATCH [COMPILES [FUNS]]]
#   SCHEME: the Chez binary.
#   SCRATCH: where we write (default build/spikes/chez-pin under the
#   repo root). Everything goes to SCRATCH/threads/VERSION, which is
#   removed first. Raw outputs of every run in its raw/ dir.
#   COMPILES: compile calls per unit (default 40, the spec's). 2 is the
#   small mode.
#   FUNS: functions in the module (default 300).
# Environment:
#   THREADS_RUNS  counted rounds (default 5), after one warm-up round
#   THREADS_CPUS  if set, every child runs under taskset -c LIST. Off
#                 by default. README: which CPUs (Zen 5, not Zen 5c).
#   MICRO_CPU     ignored: one CPU would make the table meaningless.
# stdout: TSV. H rows first, then rows tag chez value min max unit runs
# note. A row that cannot run on this Chez says n/a (runs 0) and why.
# Exit: 1 if a check or a run fails, 2 for a bad setup.
# About 12 s per binary in small mode, 3-5 min at full size (Long run).
# Two runs with the same SCRATCH and Chez version remove each other's
# files. Sandbox numbers are relative only (D117).
set -u

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(dirname "$(dirname "$here")")
THR=$here/threads.ss

die() { echo "threads.sh: $*" >&2; exit 2; }
bad() { echo "threads.sh: $*" >&2; exit 1; }

num() {
  case $2 in
    '' | *[!0-9]*) die "$1 must be a number: $2" ;;
  esac
}

[ $# -ge 1 ] && [ $# -le 4 ] ||
  die "usage: threads.sh SCHEME [SCRATCH [COMPILES [FUNS]]]"
SCHEME=$1
SCRATCH=${2:-$root/build/spikes/chez-pin}
COMPILES=${3:-40}
FUNS=${4:-300}
RUNS=${THREADS_RUNS:-5}
CPUS=${THREADS_CPUS:-}
num COMPILES "$COMPILES"
num FUNS "$FUNS"
num THREADS_RUNS "$RUNS"
[ "$COMPILES" -ge 1 ] || die "COMPILES must be >= 1"
[ "$FUNS" -ge 2 ] && [ "$FUNS" -le 100000 ] || die "FUNS must be 2..100000"
[ "$RUNS" -ge 1 ] || die "THREADS_RUNS must be >= 1"
[ -x "$SCHEME" ] || die "not executable: $SCHEME"
[ -x /usr/bin/time ] || die "no /usr/bin/time"
pin=
if [ -n "$CPUS" ]; then
  case $CPUS in *[!0-9,-]*) die "THREADS_CPUS must be a CPU list" ;; esac
  command -v taskset > /dev/null || die "THREADS_CPUS set but no taskset"
  pin="taskset -c $CPUS"
fi

info=$(timeout 60 "$SCHEME" -q --script "$here/package.ss" info) ||
  die "package.ss info failed"
tab=$(printf '\t')
IFS=$tab read -r chez mt threaded <<EOF
$info
EOF
[ -n "$chez" ] && [ -n "$threaded" ] || die "bad info: $info"
date=$(date -u +%Y-%m-%dT%H:%M:%SZ)
load0=$(cut -d ' ' -f 1-3 /proc/loadavg 2> /dev/null) || load0=unknown

mkdir -p "$SCRATCH" || die "cannot make $SCRATCH"
SCRATCH=$(cd "$SCRATCH" && pwd) || die "bad SCRATCH"
W=$SCRATCH/threads/$chez
case $W in
  *[[:space:]]*) die "no spaces in SCRATCH: $W" ;;
  /?*/threads/?*) rm -rf -- "$W" ;;
  *) die "bad work dir: $W" ;;
esac
G=$W/gen
R=$W/raw
L=$W/log
mkdir -p "$G" "$R" "$L" || die "cannot make $W"

timeout 60 "$SCHEME" -q --script "$here/gen-program.ss" 0 "$FUNS" "$G" ||
  bad "gen-program failed"
MOD=$G/module.ss
EXP=$G/module.expect

status=0
failed() {
  echo "threads.sh: check failed: $*" >&2
  status=1
}

# Setups: name units workers trip. Workers 1: the units in a row on
# one forked thread. proc4 and proc1 are processes of one unit each
# (proc4: 4 at once). weak-4 is thr4 (not run twice).
T64=67108864
THREAD_SETUPS="seq-fork thr4 thr4-trip64 weak-1 weak-2 weak-8"
SETUPS="seq seq-fork thr4 seq-trip64 thr4-trip64 proc4 proc1 weak-1 weak-2"
SETUPS="$SETUPS weak-8"
setup() {
  case $1 in
    seq) echo "4 0 default" ;;
    seq-fork) echo "4 1 default" ;;
    thr4) echo "4 4 default" ;;
    seq-trip64) echo "4 0 $T64" ;;
    thr4-trip64) echo "4 4 $T64" ;;
    proc4 | proc1) echo "1 0 default" ;;
    weak-1) echo "1 1 default" ;;
    weak-2) echo "2 2 default" ;;
    weak-8) echo "8 8 default" ;;
  esac
}
is_thread() {
  case " $THREAD_SETUPS " in *" $1 "*) true ;; *) false ;; esac
}
can_run() { is_thread "$1" && [ "$threaded" != threaded ] && return 1; true; }

# one OUT TIME UNITS WORKERS TRIP UNIT0: one threads.ss process.
one() {
  # $pin is empty or "taskset -c LIST": no quotes, on purpose.
  timeout 600 /usr/bin/time -f '%e %U %S %M' -o "$2" $pin "$SCHEME" -q \
    --script "$THR" run "$MOD" "$EXP" "$3" "$4" "$COMPILES" "$5" "$6" "$1" \
    > "$1.log" 2>&1
}

# PROCS N SCHEME THR MOD EXP COMPILES OUT: N processes of one unit at
# once, each under its own /usr/bin/time (%M of a group is only the
# largest child), each under its own timeout (the outer one only stops
# this sh). Waits for each PID, so no exit code is lost.
PROCS='n=$1; s=$2; thr=$3; mod=$4; exp=$5; c=$6; out=$7; i=0; pids=
while [ "$i" -lt "$n" ]; do
  timeout 600 /usr/bin/time -f "%e %U %S %M" -o "$out.$i.time" "$s" -q \
    --script "$thr" run "$mod" "$exp" 1 0 "$c" default "$i" "$out.$i" \
    > "$out.$i.log" 2>&1 &
  pids="$pids $!"; i=$((i + 1))
done
rc=0
for p in $pids; do wait "$p" || rc=1; done
exit $rc'

# group OUT TIME N: N processes, one /usr/bin/time around them all.
group() {
  timeout 600 /usr/bin/time -f '%e %U %S %M' -o "$2" $pin sh -c "$PROCS" sh \
    "$3" "$SCHEME" "$THR" "$MOD" "$EXP" "$COMPILES" "$1"
}

# runone NAME ROUND: run setup NAME once, its files under raw/.
runone() {
  set -- "$1" "$2" $(setup "$1")
  o=$R/$1.$2
  case $1 in
    proc4) group "$o" "$o.time" 4 ;;
    proc1) group "$o" "$o.time" 1 ;;
    *) one "$o" "$o.time" "$3" "$4" "$5" 0 ;;
  esac
}

# log NAME ROUND: append one run's values to L/NAME.*.
log() {
  o=$R/$1.$2
  p=$L/$1
  # /usr/bin/time: wall user sys rss_kb.
  tail -n 1 "$o.time" | awk -v p="$p" '
    { print $1 >> (p ".wall"); print $2 + $3 >> (p ".cpu") }'
  case $1 in
    proc4 | proc1)
      files=$(ls "$o".[0-9] 2> /dev/null)
      tfiles=$(ls "$o".[0-9].time 2> /dev/null)
      ;;
    *)
      files=$o
      tfiles=$o.time
      ;;
  esac
  # $files: no spaces in our paths, no quotes on purpose. Sums over the
  # processes; inproc is the longest region.
  awk -v p="$p" '
    $1 == "run" {
      if ($6 > in_) in_ = $6
      pc += $7; gn += $8; gc += $9; gr += $10; al += $11; li += $12
      ok += $13; tot += $14; reg += $6
    }
    $1 == "thread" && $3 < $4 { busy += $5 / ($4 - $3); nt++ }
    END {
      print in_ >> (p ".inproc"); print pc >> (p ".pcpu")
      print gn >> (p ".gc-count"); print gc >> (p ".gc-cpu")
      print gr >> (p ".gc-real"); print 100 * gr / reg >> (p ".gc-share")
      print al >> (p ".alloc"); print li >> (p ".live")
      if (nt > 0) print 100 * busy / nt >> (p ".busy")
      print ok " " tot >> (p ".checks")
    }' $files
  awk -v p="$p" '{ s += $4; if ($4 > m) m = $4 }
    END { print s >> (p ".rss"); print m >> (p ".rss-max") }' $tfiles
}

row() {
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$chez" "$2" "$3" "$4" \
    "$5" "$6" "$7"
}
na() { row "$1" n/a - - "$2" 0 "$3"; }

# srow TAG FILE DIV FMT UNIT NOTE: median, min, max of the numbers in
# FILE (one per line), each divided by DIV.
srow() {
  sort -g "$2" | awk -v tag="$1" -v chez="$chez" -v div="$3" -v fmt="$4" \
    -v unit="$5" -v note="$6" '
    { a[NR] = $1 / div }
    END {
      if (NR == 0) exit 1
      m = NR % 2 ? a[(NR + 1) / 2] : (a[NR / 2] + a[NR / 2 + 1]) / 2
      printf "%s\t%s\t" fmt "\t" fmt "\t" fmt "\t%s\t%d\t%s\n",
        tag, chez, m, a[1], a[NR], unit, NR, note
    }' || bad "no data for $1"
}

# median FILE: the median of FILE's numbers.
median() {
  sort -g "$1" | awk '
    { a[NR] = $1 }
    END { print NR % 2 ? a[(NR + 1) / 2] : (a[NR / 2] + a[NR / 2 + 1]) / 2 }'
}

# The spec's old value of the main row (10.3).
spec() {
  case $1 in
    seq) echo "spec 11.9 s (10.3)" ;;
    thr4) echo "spec 7.2 s (10.3)" ;;
    seq-trip64) echo "spec 10.3 s (10.3)" ;;
    thr4-trip64) echo "spec 5.1 s (10.3)" ;;
    proc4) echo "spec 3.4 s (10.3)" ;;
    proc1) echo "spec 3.1 s (10.3)" ;;
    *) echo "added (no spec value)" ;;
  esac
}
what() {
  set -- $(setup "$1") "$1"
  case $4 in
    proc4) echo "4 processes of 1 unit, at once" ;;
    proc1) echo "1 process of 1 unit" ;;
    weak-1) echo "1 unit on 1 thread" ;;
    seq-fork) echo "4 units in a row on 1 forked thread" ;;
    *) if [ "$2" = 0 ]; then echo "$1 units in the main thread"
       else echo "$1 units on $2 threads"; fi ;;
  esac
}

# 1. One warm-up round, then RUNS counted ones. In each round every
# setup runs once in turn, so drift is spread over the rows.
# The load average before each round goes in an H row.
bad_runs=
loads=
i=0
while [ "$i" -le "$RUNS" ]; do
  l=$(cut -d ' ' -f 1-3 /proc/loadavg 2> /dev/null) || l=unknown
  loads="$loads$i $l
"
  for s in $SETUPS; do
    can_run "$s" || continue
    if runone "$s" "$i"; then
      [ "$i" -gt 0 ] && log "$s" "$i"
    else
      bad_runs="$bad_runs $s.$i"
    fi
  done
  i=$((i + 1))
done
[ -z "$bad_runs" ] ||
  bad "runs failed:$bad_runs (see $R/*.log)"

# 2. Rows, into rows.tsv: the H rows come first and need the load at
# the end. Sums over the processes for proc4 (said in the notes).
checked=0
{
for s in $SETUPS; do
  t=threads.$s
  w=$(what "$s")
  if ! can_run "$s"; then
    for x in "" -inproc -cpu -pcpu -rss -gc-count -gc-cpu -gc-real \
      -gc-share -alloc -live -busy; do
      na "$t$x" - "$chez is not threaded"
    done
    continue
  fi
  case $s in proc4) sum="; sum over the 4" ;; *) sum= ;; esac
  p=$L/$s
  srow "$t" "$p.wall" 1 %.3f s "whole process, wall; $w; $(spec "$s")"
  if [ "$s" = proc4 ]; then
    srow "$t-inproc" "$p.inproc" 1e9 %.3f s "timed region, the longest of the 4"
  else
    srow "$t-inproc" "$p.inproc" 1e9 %.3f s "timed region (threads.ss)"
  fi
  srow "$t-cpu" "$p.cpu" 1 %.2f s "user + sys (/usr/bin/time)"
  srow "$t-pcpu" "$p.pcpu" 1e9 %.3f s "time-process over the region$sum"
  srow "$t-rss" "$p.rss" 1 %d KiB "max RSS$sum"
  [ "$s" = proc4 ] && srow "$t-rss-max" "$p.rss-max" 1 %d KiB \
    "max RSS, the largest of the 4"
  srow "$t-gc-count" "$p.gc-count" 1 %.1f - "collections in the region$sum"
  srow "$t-gc-cpu" "$p.gc-cpu" 1e9 %.3f s "sstats gc-cpu$sum"
  srow "$t-gc-real" "$p.gc-real" 1e9 %.3f s \
    "sstats gc-real (without the wait for the rendezvous)$sum"
  srow "$t-gc-share" "$p.gc-share" 1 %.1f % "gc-real / timed region$sum"
  srow "$t-alloc" "$p.alloc" 1e6 %.1f MB "allocated in the region$sum"
  srow "$t-live" "$p.live" 1e6 %.1f MB "heap after the last collect$sum"
  if is_thread "$s"; then
    srow "$t-busy" "$p.busy" 1 %.1f % "mean of thread CPU / thread wall"
  fi
  # Every compile is checked: ok must equal total.
  n=$(awk '$1 != $2 { bad = 1 } { t += $2 }
    END { if (bad) exit 1; print t }' "$p.checks") ||
    failed "$s: a check failed (see $R/$s.*)"
  checked=$((checked + ${n:-0}))
done
if can_run thr4; then
  srow threads.weak-4 "$L/thr4.wall" 1 %.3f s \
    "= threads.thr4 (the same runs, not run twice)"
else
  na threads.weak-4 s "$chez is not threaded"
fi

# 3. Ratios of the medians.
ratio() {
  # ratio TAG A B FMT UNIT NOTE: A / B (the medians of their walls).
  if can_run "$2" && can_run "$3"; then
    v=$(awk -v a="$(median "$L/$2.wall")" -v b="$(median "$L/$3.wall")" \
      -v f="$4" 'BEGIN { printf f, a / b }')
    row "$1" "$v" - - "$5" "$RUNS" "$6"
  else
    na "$1" "$5" "$chez is not threaded"
  fi
}
ratio threads.speedup-thr4 seq thr4 %.2f x "seq / thr4; spec 1.65 (11.9 / 7.2)"
ratio threads.speedup-thr4-fork seq-fork thr4 %.2f x \
  "seq-fork / thr4: both on forked threads (no spec value)"
ratio threads.speedup-thr4-trip64 seq-trip64 thr4-trip64 %.2f x \
  "seq-trip64 / thr4-trip64; spec 2.0 (10.3 / 5.1)"
ratio threads.speedup-proc4 seq proc4 %.2f x "seq / proc4; spec 3.5 (11.9 / 3.4)"
v=$(awk -v a="$(median "$L/seq-trip64.wall")" -v b="$(median "$L/seq.wall")" \
  'BEGIN { printf "%.1f", 100 * (1 - a / b) }')
row threads.trip-saving "$v" - - % "$RUNS" \
  "1 - seq-trip64 / seq; spec 13% (§9.1, 1 - 10.3 / 11.9)"
for n in 2 4 8; do
  if [ "$n" = 4 ]; then b=thr4; else b=weak-$n; fi
  ratio "threads.weak-eff-$n" weak-1 "$b" %.2f x \
    "weak-1 / weak-$n; ideal 1 (constant time)"
done
if [ "$status" = 0 ]; then v=pass; else v=fail; fi
row threads.checks "$v" - - - "$checked" \
  "every compile checked: (fE 7) of the new code, in its thread"

} > "$W/rows.tsv"
load1=$(cut -d ' ' -f 1-3 /proc/loadavg 2> /dev/null) || load1=unknown

if [ -n "$CPUS" ]; then cpu=$CPUS; else cpu="any (MICRO_CPU ignored)"; fi
printf 'H\tchez\t%s\n' "$chez"
printf 'H\tdate\t%s\n' "$date"
printf 'H\tbinary\t%s\n' "$SCHEME"
printf 'H\tthreaded\t%s\n' "$threaded"
printf 'H\tcpu\t%s\n' "$cpu"
printf 'H\tfuns\t%s\n' "$FUNS"
printf 'H\tcompiles\t%s\n' "$COMPILES"
printf 'H\tunits\t%s\n' "4 (weak-N: N)"
printf 'H\truns\t%s\n' "$RUNS"
printf 'H\tnproc\t%s\n' "$(nproc 2> /dev/null || echo unknown)"
printf 'H\tload-start\t%s\n' "$load0"
printf '%s' "$loads" | while read -r n l; do
  [ -n "$n" ] && printf 'H\tload-round-%s\t%s\n' "$n" "$l"
done
printf 'H\tload-end\t%s\n' "$load1"
cat "$W/rows.tsv"
exit $status
