#!/bin/sh
# Threaded compile profile (P/S07.T04: spec §10.7, D119, §11): where do
# the 4 threads wait? Not in the build, not in ci.
# Usage: profile.sh SCHEME [SCRATCH [COMPILES [FUNS]]]
#   SCHEME: the Chez binary.
#   SCRATCH: where we write (default build/spikes/chez-pin under the
#   repo root). Everything goes to SCRATCH/profile/VERSION, which is
#   removed first. Raw outputs of every run in its raw/ dir.
#   COMPILES: compile calls per unit (default 40). 6 is the small mode.
#   The GC-off runs use at most 3 (memory).
#   FUNS: functions in the module (default 300).
# Environment:
#   PROFILE_RUNS      counted rounds (default 5), after one warm-up round
#   PROFILE_PIN_FAST  CPU list of 4 cores of one type (e.g. 0-3)
#   PROFILE_PIN_SLOW  the same for the other type (e.g. 4-7)
#                     Neither set: every run unpinned, rows "-any".
#   PROFILE_ZEN5      CPUs counted as Zen 5 by the placement rows
#                     (default 0-3,12-15: a guess, see README)
#   PROFILE_PLACE     0 skips the unpinned placement runs (default 1)
#   PROFILE_SAMPLE_TICKS  ticks between two samples of the Scheme
#                     sampler (default 10000)
#   PROFILE_LONG      1 adds gdb sampling (E3) and perf record (E7);
#                     they perturb timing, so they give no time rows
#   PROFILE_GDB_SAMPLES   gdb attaches (default 60)
#   PROFILE_GDB_COMPILES  compiles per unit of the gdb run (default 200)
#   MICRO_CPU         if set, a pin list must not contain it
# stdout: TSV. H rows first, then rows tag chez value min max unit runs
# note. A row that cannot run says n/a (runs 0) and why.
# Exit: 1 if a check or a run fails, 2 for a bad setup.
# Small mode (COMPILES 6, PROFILE_RUNS=3) is about 1 min per binary; the
# full size is a Long run (about 12 min per binary, 2 more with
# PROFILE_LONG=1). Two runs with the same SCRATCH and Chez version
# remove each other's files. Sandbox numbers are relative only (D117).
# The last row, profile.conclusion, applies the README's D39 rule to
# the rows (see conclude below).
set -u
LC_ALL=C
export LC_ALL

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(dirname "$(dirname "$here")")
THR=$here/threads.ss

die() { echo "profile.sh: $*" >&2; exit 2; }
bad() { echo "profile.sh: $*" >&2; exit 1; }

num() {
  case $2 in
    '' | *[!0-9]*) die "$1 must be a number: $2" ;;
  esac
}

[ $# -ge 1 ] && [ $# -le 4 ] ||
  die "usage: profile.sh SCHEME [SCRATCH [COMPILES [FUNS]]]"
SCHEME=$1
SCRATCH=${2:-$root/build/spikes/chez-pin}
COMPILES=${3:-40}
FUNS=${4:-300}
RUNS=${PROFILE_RUNS:-5}
FAST=${PROFILE_PIN_FAST:-}
SLOW=${PROFILE_PIN_SLOW:-}
ZEN5=${PROFILE_ZEN5:-0-3,12-15}
PLACE=${PROFILE_PLACE:-1}
TICKS=${PROFILE_SAMPLE_TICKS:-10000}
LONG=${PROFILE_LONG:-0}
GDB_N=${PROFILE_GDB_SAMPLES:-60}
GDB_C=${PROFILE_GDB_COMPILES:-200}
num COMPILES "$COMPILES"
num PROFILE_SAMPLE_TICKS "$TICKS"
num PROFILE_GDB_SAMPLES "$GDB_N"
num PROFILE_GDB_COMPILES "$GDB_C"
[ "$TICKS" -ge 100 ] || die "PROFILE_SAMPLE_TICKS must be >= 100"
[ "$GDB_N" -ge 1 ] && [ "$GDB_C" -ge 1 ] || die "PROFILE_GDB_* must be >= 1"
case $LONG in 0 | 1) ;; *) die "PROFILE_LONG must be 0 or 1" ;; esac
num FUNS "$FUNS"
num PROFILE_RUNS "$RUNS"
[ "$COMPILES" -ge 2 ] || die "COMPILES must be >= 2 (compile 0 is apart)"
[ "$FUNS" -ge 2 ] && [ "$FUNS" -le 100000 ] || die "FUNS must be 2..100000"
[ "$RUNS" -ge 1 ] || die "PROFILE_RUNS must be >= 1"
case $PLACE in 0 | 1) ;; *) die "PROFILE_PLACE must be 0 or 1" ;; esac
[ -x "$SCHEME" ] || die "not executable: $SCHEME"
[ -x /usr/bin/time ] || die "no /usr/bin/time"
NOGC_C=3
# The pinned Chez (spec D179): only its rows can stop D39.
PINNED=10.4.1
[ "$COMPILES" -lt 3 ] && NOGC_C=$COMPILES

# cpus LIST: "0-3,8" -> "0 1 2 3 8".
cpus() {
  echo "$1" | awk -F, '{
    for (i = 1; i <= NF; i++) {
      n = split($i, r, "-")
      if (n == 1) printf "%d ", r[1]
      else for (c = r[1] + 0; c <= r[2] + 0; c++) printf "%d ", c
    } }'
}
listok() {
  case $2 in
    '' | *[!0-9,-]* | ,* | *, | -* | *-) die "$1 must be a CPU list: $2" ;;
  esac
}
pinlist() {
  listok "$1" "$2"
  set -- "$1" "$(cpus "$2")"
  set -- "$1" $2
  [ $# -ge 5 ] || die "$1 must have at least 4 CPUs"
}
[ -n "$FAST" ] && pinlist PROFILE_PIN_FAST "$FAST"
[ -n "$SLOW" ] && pinlist PROFILE_PIN_SLOW "$SLOW"
listok PROFILE_ZEN5 "$ZEN5"
if [ -n "$FAST$SLOW" ]; then
  command -v taskset > /dev/null || die "PROFILE_PIN_* set but no taskset"
  if [ -n "${MICRO_CPU:-}" ]; then
    for c in $(cpus "$FAST") $(cpus "$SLOW"); do
      for m in $(cpus "$MICRO_CPU"); do
        [ "$c" = "$m" ] && die "a PROFILE_PIN_* list has MICRO_CPU $m"
      done
    done
  fi
  LABELS="fast slow"
else
  LABELS=any
fi
# The first 4 CPUs of a label (empty: not pinned).
set_of() {
  case $1 in
    fast) echo "$(cpus "$FAST")" | awk '{ print $1, $2, $3, $4 }' ;;
    slow) echo "$(cpus "$SLOW")" | awk '{ print $1, $2, $3, $4 }' ;;
    *) echo ;;
  esac
}
set_ok() {
  case $1 in fast) [ -n "$FAST" ] ;; slow) [ -n "$SLOW" ] ;; *) true ;; esac
}
# P1: the label of the GC, GC-off and futex sections.
if [ -n "$FAST" ]; then P1=fast
elif [ -n "$SLOW" ]; then P1=slow
else P1=any; fi

info=$(timeout 60 "$SCHEME" -q --script "$here/package.ss" info) ||
  die "package.ss info failed"
tab=$(printf '\t')
IFS=$tab read -r chez mt threaded <<EOF
$info
EOF
[ -n "$chez" ] && [ -n "$threaded" ] || die "bad info: $info"
probe=$(echo '(printf "~a ~a\n" (top-level-bound? (quote thread-preserve-ownership!)) (collect-trip-bytes))' |
  timeout 60 "$SCHEME" -q) || die "probe failed"
set -- $probe
own_ok=$1
trip_default=$2
date=$(date -u +%Y-%m-%dT%H:%M:%SZ)
load0=$(cut -d ' ' -f 1-3 /proc/loadavg 2> /dev/null) || load0=unknown
NPROC=$(nproc 2> /dev/null) || NPROC=0
HALF=$((NPROC / 2))

mkdir -p "$SCRATCH" || die "cannot make $SCRATCH"
SCRATCH=$(cd "$SCRATCH" && pwd) || die "bad SCRATCH"
W=$SCRATCH/profile/$chez
case $W in
  *[[:space:]]*) die "no spaces in SCRATCH: $W" ;;
  /?*/profile/?*) rm -rf -- "$W" ;;
  *) die "bad work dir: $W" ;;
esac
G=$W/gen
R=$W/raw
L=$W/log
mkdir -p "$G" "$R" "$L" || die "cannot make $W"

row() {
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$chez" "$2" "$3" "$4" \
    "$5" "$6" "$7"
}
na() { row "$1" n/a - - "$2" 0 "$3"; }

if [ "$threaded" != threaded ]; then
  printf 'H\tchez\t%s\nH\tdate\t%s\nH\tbinary\t%s\nH\tthreaded\t%s\n' \
    "$chez" "$date" "$SCHEME" "$threaded"
  na profile.all - "$chez is not threaded"
  exit 0
fi

timeout 60 "$SCHEME" -q --script "$here/gen-program.ss" 0 "$FUNS" "$G" ||
  bad "gen-program failed"
MOD=$G/module.ss
EXP=$G/module.expect

# perf: hardware counters, user space only (the sandbox has no
# software events, see README).
EV=cycles:u,instructions:u,cache-misses:u,cache-references:u
perf_ok=no
if command -v perf > /dev/null; then
  if timeout 30 perf stat -x, -e "$EV" -o "$W/perf-probe" -- true \
    > /dev/null 2>&1 && grep -q '^[0-9][0-9]*,.*instructions' "$W/perf-probe"
  then perf_ok=yes; else perf_why="perf stat does not work here"; fi
else
  perf_why="no perf"
fi
strace_ok=no
if command -v strace > /dev/null; then
  if timeout 30 strace -f -c -o "$W/strace-probe" -e trace=futex true \
    > /dev/null 2>&1
  then strace_ok=yes; else strace_why="strace does not work here"; fi
else
  strace_why="no strace"
fi
if command -v gdb > /dev/null; then gdb_h=present; else gdb_h=absent; fi
# C symbols: a stripped binary (10.3.0's /usr/bin/scheme) keeps only the
# exported S_* names, not the collector's static functions.
if command -v nm > /dev/null && nm "$SCHEME" 2> /dev/null |
  grep -q ' start_sweeper$'
then syms=yes; else syms=no; fi
# E3: gdb sampling needs the symbols (else every C frame is a guess).
gdb_ok=no
if [ "$LONG" != 1 ]; then gdb_why="PROFILE_LONG is not 1"
elif [ "$gdb_h" != present ]; then gdb_why="no gdb"
elif [ "$syms" != yes ]; then gdb_why="stripped binary (no C symbols)"
else gdb_ok=yes; fi
# E7: perf record and perf report (no /sys here: try them once).
prec_ok=no
if [ "$LONG" != 1 ]; then prec_why="PROFILE_LONG is not 1"
elif [ "$perf_ok" != yes ]; then prec_why=$perf_why
elif timeout 60 perf record -q -F 999 -e cycles:u -o "$W/prec-probe.data" \
  -- true > /dev/null 2>&1 &&
  timeout 60 perf report -i "$W/prec-probe.data" --stdio > /dev/null 2>&1
then prec_ok=yes
else prec_why="perf record or perf report does not work here"; fi

# Setups: kind units workers compiles trip work own sample. kind one: one
# process (workers 0: units in the main thread; 1: in a row on one
# forked thread; 4: a thread each). group: units processes of one unit.
# boot: package.ss info only (Chez start-up, for the perf baseline).
# sample: the sampler's ticks, 0 = off (smp-*).
T64=67108864
T256=268435456
TNOGC=1500000000
setup() {
  c=$COMPILES
  case $1 in
    seq) echo "one 4 0 $c default compile 0 0" ;;
    thr4) echo "one 4 4 $c default compile 0 0" ;;
    proc4) echo "group 4 0 $c default compile 0 0" ;;
    proc1) echo "group 1 0 $c default compile 0 0" ;;
    t64-seq) echo "one 4 0 $c $T64 compile 0 0" ;;
    t64-thr4) echo "one 4 4 $c $T64 compile 0 0" ;;
    t64-proc4) echo "group 4 0 $c $T64 compile 0 0" ;;
    t64-proc1) echo "group 1 0 $c $T64 compile 0 0" ;;
    t256-seq) echo "one 4 0 $c $T256 compile 0 0" ;;
    t256-thr4) echo "one 4 4 $c $T256 compile 0 0" ;;
    t256-proc4) echo "group 4 0 $c $T256 compile 0 0" ;;
    own-thr4) echo "one 4 4 $c default compile 1 0" ;;
    smp-seq) echo "one 4 0 $c default compile 0 $TICKS" ;;
    smp-thr4) echo "one 4 4 $c default compile 0 $TICKS" ;;
    nogc-seq) echo "one 4 0 $NOGC_C $TNOGC compile 0 0" ;;
    nogc-thr4) echo "one 4 4 $NOGC_C $TNOGC compile 0 0" ;;
    nogc-proc4) echo "group 4 0 $NOGC_C $TNOGC compile 0 0" ;;
    nogc-alloc-4) echo "one 4 4 $NOGC_C $TNOGC alloc 0 0" ;;
    boot) echo "boot 1 0 0 default none 0 0" ;;
    ctl-*-1) w=${1#ctl-}; echo "one 1 1 $c default ${w%-1} 0 0" ;;
    ctl-*-4) w=${1#ctl-}; echo "one 4 4 $c default ${w%-4} 0 0" ;;
    *) die "no setup $1" ;;
  esac
}
CTLS="ctl-compute-1 ctl-compute-4 ctl-alloc-1 ctl-alloc-4 ctl-intern-1"
CTLS="$CTLS ctl-intern-4"
# The (setup, label) pairs of a round, in order.
PAIRS=
for p in $LABELS; do
  set_ok "$p" || continue
  for s in seq thr4 proc4 $CTLS; do PAIRS="$PAIRS $s@$p"; done
  [ "$perf_ok" = yes ] && PAIRS="$PAIRS boot@$p"
done
for s in proc1 t64-seq t64-thr4 t64-proc4 t64-proc1 t256-seq t256-thr4 \
  t256-proc4 nogc-seq nogc-thr4 nogc-proc4; do
  PAIRS="$PAIRS $s@$P1"
done
[ "$own_ok" = "#t" ] && PAIRS="$PAIRS own-thr4@$P1"
PAIRS="$PAIRS smp-seq@$P1 smp-thr4@$P1"
# The D39 rule wants the slow pin's word on the 256 MB runs too.
[ "$P1" = fast ] && [ -n "$SLOW" ] &&
  PAIRS="$PAIRS t256-thr4@slow t256-proc4@slow t64-proc4@slow"
[ "$PLACE" = 1 ] && [ "$LABELS" != any ] && PAIRS="$PAIRS thr4@any proc4@any"

# PROCS N SCHEME THR MOD EXP C TRIP WORK OWN OUT CPUS: N processes of
# one unit at once (as threads.sh), child i under taskset -c of the
# i-th of CPUS (if CPUS is not empty). Waits for each PID.
PROCS='n=$1; s=$2; thr=$3; mod=$4; exp=$5; c=$6; trip=$7; work=$8; own=$9
out=${10}; set -- ${11}; i=0; pids=
while [ "$i" -lt "$n" ]; do
  tp=; [ $# -gt 0 ] && { tp="taskset -c $1"; shift; }
  timeout 600 /usr/bin/time -f "%e %U %S %M" -o "$out.$i.time" $tp "$s" -q \
    --script "$thr" prof "$mod" "$exp" 1 0 "$c" "$trip" "$i" "$out.$i" \
    "$work" 0 "$own" > "$out.$i.log" 2>&1 &
  pids="$pids $!"; i=$((i + 1))
done
rc=0
for p in $pids; do wait "$p" || rc=1; done
exit $rc'

# mhz CPUS: "min max" of their cpu MHz now (nothing if CPUS is empty).
mhz() {
  [ -n "$1" ] || return 0
  awk -v set="$1" '
    BEGIN { n = split(set, a, " "); for (i = 1; i <= n; i++) s[a[i]] = 1 }
    /^processor/ { p = $NF }
    /^cpu MHz/ { if (p in s) { v = $NF + 0
      if (mn == "" || v < mn) mn = v; if (v > mx) mx = v } }
    END { if (mn != "") print mn, mx }' /proc/cpuinfo
}

# exe OUT NAME LABEL WRAP: run setup NAME pinned by LABEL once, its
# files at OUT*. WRAP: perf (stat), record (perf record), strace or
# none.
exe() {
  o=$1
  set -- "$1" "$2" "$3" "$4" $(setup "$2")
  # $5 kind $6 units $7 workers $8 compiles $9 trip ${10} work ${11} own
  # ${12} sample
  set_=$(set_of "$3")
  case $4 in
    perf) wrap="perf stat -x, -e $EV -o $o.perf --" ;;
    record) wrap="perf record -q -F 999 -e cycles:u -o $o.data --" ;;
    strace) wrap="strace -f -c -o $o.strace -e trace=futex" ;;
    *) wrap= ;;
  esac
  if [ "$5" = boot ]; then
    tp=
    [ -n "$set_" ] && tp="taskset -c ${set_%% *}"
    timeout 600 /usr/bin/time -f '%e %U %S %M' -o "$o.time" $wrap $tp \
      "$SCHEME" -q --script "$here/package.ss" info > "$o.log" 2>&1
  elif [ "$5" = group ]; then
    # $wrap: no quotes, on purpose (empty or a command prefix).
    timeout 600 /usr/bin/time -f '%e %U %S %M' -o "$o.time" $wrap sh -c \
      "$PROCS" sh "$6" "$SCHEME" "$THR" "$MOD" "$EXP" "$8" "$9" "${10}" \
      "${11}" "$o" "$set_"
  else
    tp=
    if [ -n "$set_" ]; then
      if [ "$7" -le 1 ]; then tp="taskset -c ${set_%% *}"
      else tp="taskset -c $(echo "$set_" | tr ' ' ,)"; fi
    fi
    timeout 600 /usr/bin/time -f '%e %U %S %M' -o "$o.time" $wrap $tp \
      "$SCHEME" -q --script "$THR" prof "$MOD" "$EXP" "$6" "$7" "$8" "$9" \
      0 "$o" "${10}" "${12}" "${11}" > "$o.log" 2>&1
  fi
}

# The raw files of one run (one per process).
files_of() {
  case $(setup "$2") in
    boot*) ;;
    group*)
      set -- "$1" $(setup "$2")
      i=0
      while [ "$i" -lt "$3" ]; do echo "$1.$i"; i=$((i + 1)); done
      ;;
    *) echo "$1" ;;
  esac
}

# Per-run values, from the raw lines (threads.ss: run, thread,
# compile, sched, gc). Output: "KEY VALUE" lines.
METRICS='
BEGIN {
  n = split(set, a, " "); for (i = 1; i <= n; i++) inset[a[i]] = 1
  m = split(zen5, b, " "); for (i = 1; i <= m; i++) isz5[b[i]] = 1
}
$1 == "t0" { t0f[FILENAME] = $2; nf++ }
$1 == "run" {
  rw[FILENAME] = $6
  if ($6 > inproc) inproc = $6
  reg += $6; gn += $8; gcpu += $9; greal += $10; al += $11
  ok += $13; tot += $14
}
$1 == "thread" {
  k = FILENAME " " $2; nt++; tk[nt] = k
  ts[k] = $3; te[k] = $4; tc[k] = $5; tn[k] = $10; tf[k] = FILENAME
}
$1 == "compile" {
  nc++; k = FILENAME " " $2; cc[nc] = $7; ck[nc] = k
  if ($7 >= 0) { used[$7, k] = 1; if (n > 0 && !($7 in inset)) off++ }
  else nocore++
  if ($3 >= 1) { ss += $6; sn++ } else { fs += $6; fn++ }
}
$1 == "sched" {
  k = FILENAME " " $2; hs[k] = 1
  sr[k] = $3; sq[k] = $4; sv[k] = $5; snv[k] = $6; sct[k] = $7
  if ($3 < 0 || $4 < 0 || $5 < 0 || $6 < 0) sbad = 1
}
$1 == "gc" {
  ng++; gf[ng] = FILENAME; gt[ng] = $3; g0[ng] = $4; g1[ng] = $5
  gw += $5 - $4; gu += $6
}
END {
  print "inproc", inproc; print "gc-count", gn; print "gc-cpu", gcpu
  print "gc-real", greal; print "alloc", al; print "ok", ok; print "tot", tot
  print "offset", off + 0; print "nocore", nocore + 0
  # Processes: their regions on one clock (t0 lines).
  if (nf > 1) {
    first = 1
    for (f in t0f) {
      a0 = t0f[f]; a1 = t0f[f] + rw[f]
      if (first || a0 < lo) lo = a0; if (first || a1 > hi) hi = a1
      if (first || a0 > slo) slo = a0; if (first || a1 < shi) shi = a1
      first = 0
    }
    print "together", hi - lo; print "apart", (slo < shi) ? 0 : 1
  }
  for (i = 1; i <= nt; i++) {
    k = tk[i]; w = te[k] - ts[k]; if (w > 0) { busy += tc[k] / w; nb++ }
  }
  if (nb > 0) print "busy", 100 * busy / nb
  if (sn > 0) print "steady-cpu", ss / sn
  if (fn > 0) print "first-cpu", fs / fn
  if (sn > 0 && fn > 0 && ss > 0) print "first-ratio", (fs / fn) / (ss / sn)
  # Placement: core of each compile at its end.
  for (i = 1; i <= nc; i++) {
    c = cc[i]; if (c < 0) continue
    kn++; if (!(c in isz5)) n5++
    if (half > 0) {
      sib = (c + half) % (2 * half)
      for (j = 1; j <= nt; j++)
        if (tk[j] != ck[i] && ((sib, tk[j]) in used)) { np++; break }
    }
  }
  if (kn > 0) { print "5c-share", 100 * n5 / kn; print "smt-pair-share", 100 * np / kn }
  # The wrapped collect-request-handler.
  print "hgc-count", ng
  if (ng > 0) {
    print "per-coll-real", gw / ng; print "per-coll-cpu", gu / ng
    print "stopped-share", 100 * gw / reg
  }
  # Per thread: idle = wall - cpu = rq + stopped by others + rest.
  if (sbad) exit
  for (i = 1; i <= nt; i++) {
    k = tk[i]; if (!(k in hs)) continue
    w = te[k] - ts[k]; if (w <= 0 || tn[k] <= 0) continue
    st = 0; oc = 0
    for (g = 1; g <= ng; g++) {
      if (gf[g] != tf[k] || gt[g] == sct[k]) continue
      lo = g0[g] > ts[k] ? g0[g] : ts[k]; hi = g1[g] < te[k] ? g1[g] : te[k]
      if (hi > lo) { st += hi - lo; oc++ }
    }
    idle = w - tc[k]
    si += 100 * idle / w; sq_ += 100 * sq[k] / w; so += 100 * st / w
    sre += 100 * (idle - sq[k] - st) / w
    svol += sv[k] / tn[k]; snon += snv[k] / tn[k]; sng += (sv[k] - oc) / tn[k]
    if (100 * sq[k] / w > rqm) rqm = 100 * sq[k] / w
    ns++
  }
  if (ns > 0) {
    print "idle", si / ns; print "rqwait", sq_ / ns; print "stopped-other", so / ns
    print "rest", sre / ns; print "vol-pc", svol / ns; print "nonvol-pc", snon / ns
    print "vol-nongc-pc", sng / ns; print "rq-max", rqm
  }
}'

# E3: classify gdb's "thread apply all bt 8" output, one thread at a
# time. "=== sample N PID" lines start an attach. The main thread (LWP
# = PID) is in thread-join: left out. A thread with start_sweeper is a
# collector sweeper (a pthread of S_gc_par, c/gc.c). Any other is a
# worker: its C frames are the ones above the first "??" (Scheme code
# has no symbols), and the first rule that matches them wins:
#   none                    scheme-code
#   a collector function    gc-collecting (S_do_gc, S_gc_*, sweep*, copy)
#   S_condition_wait        rendezvous-wait (the collect rendezvous:
#                           compile waits on no other condition)
#   a mutex lock            by the caller under the lock frames:
#                           S_intern* ... tc-mutex-wait; S_get_more_room*
#                           ... alloc-mutex-wait; Scheme (mutex-acquire,
#                           with-tc-mutex) scheme-mutex-wait; else
#                           other-mutex-wait
#   an allocator function   alloc-c (allocator work, no wait)
#   mmap, munmap, ...       os-memory
#   else                    other-c
# Sweepers: sweeper-idle (cond wait), -lock (mutex), else -work.
# Names are 10.4.1's (nm of the pinned binary). Output: "samples N",
# "workers N", "sweepers N", "class C N", "lock CALLER N", "otherc F N".
GDBCLASS='
BEGIN {
  GC = "^(S_do_gc|S_gc|S_gc_.*|run_sweeper|sweep.*|copy|mark.*|resweep.*|S_collect.*)$"
  LOCK = "^(__lll_lock_wait|__lll_lock_wait_private|lll_lock_wait|pthread_mutex_lock|___pthread_mutex_lock|__pthread_mutex_lock.*)$"
  WRAP = "^(__lll_lock_wait|__lll_lock_wait_private|lll_lock_wait|pthread_mutex_lock|___pthread_mutex_lock|__pthread_mutex_lock.*|S_mutex_acquire|s_mutex_acquire)$"
  TC = "^(S_intern.*|S_resize_oblist|S_strerror|s_threads|S_fire_collector|S_maybe_fire_collector)$"
  ALLOC = "^(S_find_more_gc_room|S_get_more_room|S_get_more_room_help|S_find_segments|S_reset_allocation_pointer|S_record_new_dirty_card|S_dirty_set|S_scan_remembered_set|S_scan_dirty|S_compute_bytes_allocated|S_close_off_thread_local_segment)$"
  OSMEM = "^(mmap|mmap64|__mmap|munmap|__munmap|madvise|__madvise|mprotect|brk|sbrk|S_getmem|S_freemem)$"
}
function flush(   i, j, k, c, sw, cl, caller) {
  if (lwp == "" || lwp == pid || nf == 0) { lwp = ""; nf = 0; return }
  sw = 0
  for (i = 1; i <= nf; i++) if (fr[i] == "start_sweeper") sw = 1
  if (sw) {
    cl = "sweeper-work"
    for (i = 1; i <= nf; i++) {
      if (fr[i] ~ /^pthread_cond_(timed)?wait$/) { cl = "sweeper-idle"; break }
      if (fr[i] ~ LOCK) { cl = "sweeper-lock"; break }
      if (fr[i] ~ GC) break
    }
    n[cl]++; nsw++
  } else {
    for (j = 1; j <= nf && fr[j] != "??"; j++) ;
    c = j - 1; cl = ""
    if (c == 0) cl = "scheme-code"
    for (i = 1; i <= c && cl == ""; i++) if (fr[i] ~ GC) cl = "gc-collecting"
    for (i = 1; i <= c && cl == ""; i++)
      if (fr[i] == "S_condition_wait") cl = "rendezvous-wait"
    for (i = 1; i <= c && cl == ""; i++) if (fr[i] ~ LOCK) {
      for (k = i + 1; k <= c && fr[k] ~ WRAP; k++) ;
      caller = k <= c ? fr[k] : "Scheme"
      if (caller ~ TC) cl = "tc-mutex-wait"
      else if (caller ~ ALLOC) cl = "alloc-mutex-wait"
      else if (caller == "Scheme") cl = "scheme-mutex-wait"
      else cl = "other-mutex-wait"
      lock[caller]++
    }
    for (i = 1; i <= c && cl == ""; i++) if (fr[i] ~ ALLOC) cl = "alloc-c"
    for (i = 1; i <= c && cl == ""; i++) if (fr[i] ~ OSMEM) cl = "os-memory"
    if (cl == "") { cl = "other-c"; other[fr[1]]++ }
    n[cl]++; nw++
  }
  lwp = ""; nf = 0
}
/^=== sample / { flush(); pid = $4; ns++; next }
/^Thread [0-9]+ \(/ {
  flush()
  if (match($0, /LWP [0-9]+/)) lwp = substr($0, RSTART + 4, RLENGTH - 4)
  next
}
/^#[0-9]+ / {
  if (lwp != "") {
    f = $0; sub(/^#[0-9]+ +/, "", f); sub(/^0x[0-9a-f]+ in /, "", f)
    sub(/[ (].*/, "", f); sub(/@.*/, "", f); fr[++nf] = f
  }
  next
}
{ flush() }
END {
  flush()
  print "samples", ns + 0; print "workers", nw + 0; print "sweepers", nsw + 0
  for (k in n) print "class", k, n[k]
  for (k in lock) print "lock", k, lock[k]
  for (k in other) print "otherc", k, other[k]
}'

# E7: classify perf report -n lines (tab separated: overhead, samples,
# dso, sym).
# Scheme code is in anonymous memory: perf calls it [JIT] or
# [unknown]. bin: the scheme binary's name. Output: "samples N",
# "class C PERCENT".
PRECCLASS='
BEGIN {
  GC = "^(S_do_gc|S_gc|S_gc_.*|run_sweeper|sweep.*|copy|mark.*|resweep.*|S_collect.*|S_scan_dirty)$"
  ALLOC = "^(S_find_more_gc_room|S_get_more_room|S_get_more_room_help|S_find_segments|S_reset_allocation_pointer|S_record_new_dirty_card|S_dirty_set|S_scan_remembered_set)$"
  MUTEX = "(pthread_mutex|lll_lock|lll_unlock|futex|^S_mutex_)"
}
/^#/ || NF < 4 { next }
{
  p = $1; sub(/%.*/, "", p); p += 0; ns += $2
  d = $3; gsub(/^ +| +$/, "", d)
  y = $4; sub(/^ *\[[.k]\] */, "", y); sub(/ +$/, "", y); sub(/@.*/, "", y)
  if (d ~ /^\[JIT\]/ || d == "[unknown]" || d ~ /anon/) c = "scheme-code"
  else if (y ~ MUTEX) c = "mutex"
  else if (d == bin && y ~ GC) c = "gc"
  else if (d == bin && y ~ ALLOC) c = "alloc"
  else if (d == bin && y ~ /^S_intern/) c = "intern"
  else if (d ~ /^libc/) c = "libc-other"
  else c = "other"
  s[c] += p
}
END {
  print "samples", ns + 0
  for (c in s) printf "class %s %.2f\n", c, s[c]
}'

# The conclusion: the README's D39 rule ("The D39 stop") and the
# exclusion test of each candidate, applied to rows.tsv. Prints one
# row, profile.conclusion: value a token, note the sentence.
#   stop-ask         a removable setting brings thr4 to proc4 (D39):
#                    stop and ask the human
#   gc-stop, locks, placement, memory, joined by +: the causes that
#                    passed their test (the collections, lock waits,
#                    core placement when not pinned, memory and caches)
#   not-established  no cause passed its test
#   undecided        not a full run (the note says why and what this
#                    run reads)
# A test whose rows are n/a gives "not established (... n/a)", never a
# verdict. Needs: chez pinned compiles funs runs fast slow p1.
CONCLUDE='
function has(t) { return (t in v) && v[t] != "n/a" && v[t] != "" && v[t] != "-" }
function val(t) { return v[t] + 0 }
function disj(t) { return nt[t] ~ /ranges disjoint/ }
function short(t) { sub(/^profile\./, "", t); return t }
function q(t, u) { return short(t) " " (has(t) ? v[t] u : "n/a") }
function add(l, x) { return l == "" ? x : l "; " x }
function both(l, x) { return l == "" ? x : l " and " x }
# The rows of the list ts (tags split at spaces) that are n/a, or "".
function missing(ts,   n, i, T, m) {
  n = split(ts, T, " "); m = ""
  for (i = 1; i <= n; i++) if (!has(T[i])) m = m (m == "" ? "" : ", ") short(T[i])
  return m
}
# The name in a note "NAME: ..." or "frame NAME: ...".
function name(t,   s) { s = nt[t]; sub(/^frame /, "", s); sub(/[:;].*/, "", s); return s }
BEGIN { FS = "\t" }
{ v[$1] = $3; nt[$1] = $8 }
END {
  P = p1
  why = ""
  if (compiles < 40) why = add(why, "COMPILES " compiles " < 40")
  if (funs != 300) why = add(why, "FUNS " funs " is not 300")
  if (runs < 5) why = add(why, "PROFILE_RUNS " runs " < 5")
  if (fast == "" || slow == "") why = add(why, "PROFILE_PIN_FAST or _SLOW unset")
  if (val("profile.runs-off-set") != 0) why = add(why, "runs off their pin set")
  if (val("profile.failed-runs") != 0) why = add(why, "failed runs")
  hr = "profile.sched.hot-runs"
  if (!has(hr)) why = add(why, "load not checked (sched.hot-runs n/a)")
  else if (val(hr) > 0) why = add(why, v[hr] " counted runs with run-queue wait over 5% (load)")

  cause = ""; tok = ""; exc = ""; ne = ""; stop = ""; nostop = ""; check = ""

  # The D39 stop, the 256 MB trip. Always quoted.
  A = "profile.gc.thr4-over-proc4-trip256"
  B = "profile.gc.thr4-trip256-over-proc4-trip64"
  As = A "-slow"; Bs = B "-slow"
  rss = "profile.mem.t256-thr4-" P "-rss"
  cnt = "profile.gc.thr4-trip256-count"
  ab = q(A) ", " q(B) ", slow pin " q(As) ", " q(Bs)
  m = missing(A " " B)
  if (m != "") ne = add(ne, "the D39 stop (" m " n/a; " ab ")")
  else if (val(A) > 1.15 || val(B) > 1.15)
    nostop = add(nostop, "trip 256 MB does not close the gap (" ab ")")
  else {
    dis = disj(A) && disj(B)
    low = val(A) <= 1.10 && val(B) <= 1.10
    sm = missing(As " " Bs)
    slowok = sm == "" && val(As) <= 1.15 && val(Bs) <= 1.15
    # Both fast ranges disjoint: the slow pin is not read (the rule).
    if (!dis && !slowok && low && sm != "")
      ne = add(ne, "the D39 stop: fast ranges overlap and " sm " n/a (" ab ")")
    else if (!dis && !(low && slowok)) {
      r = ""
      if (!low) r = "medians above 1.10 with ranges overlapping"
      if (!slowok) r = both(r, sm == "" ? "the slow pin does not agree" : sm " n/a")
      nostop = add(nostop, "trip 256 MB: " r " (" ab ")")
    } else if (!has(rss))
      ne = add(ne, "the D39 stop: trip 256 MB closes the gap, " short(rss) " n/a (" ab ")")
    else if (val(rss) > 512)
      nostop = add(nostop, "trip 256 MB closes the gap but needs " q(rss, " MiB") " (> 512): a cause, not removable (" ab ")")
    else if (!has(cnt))
      ne = add(ne, "the D39 stop: trip 256 MB closes the gap, " short(cnt) " n/a (" ab ")")
    else if (val(cnt) < 30)
      nostop = add(nostop, "trip 256 MB: " q(cnt) " collections (< 30), close to GC off (" ab ")")
    else stop = add(stop, ab ", " q(rss, " MiB") ", " q(cnt) ", whole-process CPU " \
      q("profile.mem.t256-thr4-" P "-cpu", " s") " against " q("profile.mem.t64-proc4-" P "-cpu", " s"))
  }
  # The other removable settings have no slow-pin rows: they stop only
  # with disjoint ranges; <= 1.10 with overlap is for a human to check.
  n = split("profile.gc.thr4-own-over-proc4 profile.cpu.thr4-over-proc4-" P "-inproc profile.gc.thr4-over-proc4-trip64", R, " ")
  for (i = 1; i <= n; i++) {
    if (!has(R[i]) || val(R[i]) > 1.15) continue
    if (disj(R[i])) stop = add(stop, q(R[i]))
    else if (val(R[i]) <= 1.10)
      check = add(check, "the pattern also shows on " q(R[i]) " (ranges overlap); check by hand")
  }

  # (a), (h), (j): the collections.
  g = "profile.nogc.thr4-over-proc4"; bz = "profile.nogc.thr4-" P "-busy"
  pt = "profile.gc.thr4-per-collection-real"; pq = "profile.gc.seq-per-collection-real"
  ev = q(g) ", " q(bz, "%") ", " q("profile.sched.thr4-" P "-stopped-other", "%") \
    ", " q("profile.gc.thr4-stopped-share", "%") ", " q("profile.gc.thr4-over-proc4-trip8") \
    ", " q("profile.gc.thr4-over-proc4-trip64") ", " q(A) ", " q(pt, " ms") \
    " against " q(pq, " ms")
  if (has("profile.gdb.thr4-rendezvous-wait"))
    ev = ev ", " q("profile.gdb.thr4-rendezvous-wait", "%") ", " q("profile.gdb.thr4-gc-collecting", "%")
  if (has("profile.perf-record.thr4-gc"))
    ev = ev ", " q("profile.perf-record.thr4-gc", "% of cycles") " against " q("profile.perf-record.proc4-gc", "%")
  if (has(pt) && has(pq) && val(pt) >= 2 * val(pq))
    kind = "longer stop-the-world collections of the parallel collector"
  else kind = "serialized stop-the-world collections of one shared nursery"
  m = missing(g " " bz)
  if (m != "") ne = add(ne, "the collections as the main cause (" m " n/a)")
  else if (val(g) <= 1.15 && val(bz) >= 85) { cause = kind " (" ev ")"; tok = "gc-stop" }
  else if (val(g) >= 1.5) exc = add(exc, "the collections as the main cause (" q(g) ")")
  else ne = add(ne, "the collections as the main cause (" ev ")")

  # (i) placement. Excluded when not pinned only if the pinned CPU per
  # compile matches proc4 and thr4 does not land on other cores more.
  cr = "profile.cpu.thr4-over-proc4-" P
  p5t = "profile.place.thr4-5c-share"; p5p = "profile.place.proc4-5c-share"
  inb = has(cr) && val(cr) >= 0.85 && val(cr) <= 1.15
  if (!has(cr)) ne = add(ne, "core placement for the pinned gap (" short(cr) " n/a)")
  else if (inb) exc = add(exc, "core placement for the pinned gap (" q(cr) ", " q(cr "-inproc") ")")
  else ne = add(ne, "CPU per compile under the same pin (" q(cr) ")")
  m = missing(p5t " " p5p)
  pl = q(p5t, "%") " against " q(p5p, "%") ", " q(cr)
  plconf = 0
  if (m != "") ne = add(ne, "core placement when not pinned (" m " n/a)")
  else if (inb && val(p5t) < val(p5p) + 10)
    exc = add(exc, "core placement when not pinned (" pl ")")
  else if (inb) { plconf = 1; cause = both(cause, "core placement when not pinned (" pl ")") }
  else ne = add(ne, "core placement when not pinned (" pl ")")

  # (b) locks, and the futex calls that are not allocation.
  rs = "profile.sched.thr4-" P "-rest"
  fn = "profile.futex.nogc-thr4-calls-per-compile"; fa = "profile.futex.nogc-alloc-4-calls-per-compile"
  fk = (has(fn) && has(fa)) ? sprintf("the ~%d", val(fn) - val(fa)) : "the"
  lk = 0; lnames = ""
  split("tc-mutex-wait alloc-mutex-wait scheme-mutex-wait other-mutex-wait", M, " ")
  for (i = 1; i <= 4; i++) if (has("profile.gdb.thr4-" M[i])) lk += val("profile.gdb.thr4-" M[i])
  for (i = 1; i <= 3; i++) {
    t = "profile.gdb.lock-top" i
    if (has(t)) lnames = lnames (lnames == "" ? "" : ", ") name(t) " " v[t] "%"
  }
  gdbok = has("profile.gdb.thr4-scheme-code")
  linfo = ""
  if (gdbok) linfo = sprintf("gdb: %.1f%% of worker samples wait on a mutex", lk) \
    (lnames == "" ? "" : ", callers " lnames) ", for " fk " non-alloc futex calls per compile"
  mx = "profile.perf-record.thr4-mutex"
  if (has(mx)) linfo = add(linfo, q(mx, "% of cycles") " in lock code (an upper bound on their CPU)")
  m = missing(rs " " cr)
  if (m != "") ne = add(ne, "locks as the main cause (" m " n/a)")
  else if (val(rs) <= 10 && val(cr) <= 1.15)
    exc = add(exc, "locks as the main cause (" q(rs, "%") ", " q(cr) (linfo == "" ? "" : "; " linfo) ")")
  else if (val(rs) >= 25 && gdbok && lk >= 10) {
    cause = both(cause, "lock waits (" q(rs, "%") "; " linfo ")")
    tok = tok (tok == "" ? "" : "+") "locks"
  } else ne = add(ne, "locks as the main cause (" q(rs, "%") ", " q(cr) (linfo == "" ? "" : "; " linfo) ")")
  if (!gdbok) ne = add(ne, "which lock " fk " non-alloc futex calls per compile wait on (gdb: " \
    (("profile.gdb.samples" in nt) ? nt["profile.gdb.samples"] : "no row") ")")

  # (c) the allocation mutex.
  ga = "profile.gdb.thr4-alloc-mutex-wait"; ae = "profile.ctl.alloc-eff4-" P
  m = missing(ga " " ae)
  if (m != "") ne = add(ne, "the allocation mutex (" m " n/a)")
  else if (val(ga) < 3 && val(ae) >= 0.85)
    exc = add(exc, "the allocation mutex (" q(ga, "%") ", " q(ae) ")")
  else ne = add(ne, "the allocation mutex (" q(ga, "%") ", " q(ae) "; excluded needs < 3% and >= 0.85)")

  # (d) memory and caches.
  it = "profile.perf.thr4-" P "-ipc"; ip = "profile.perf.proc4-" P "-ipc"
  cm = "profile.perf.thr4-over-proc4-" P "-cache-misses"
  memconf = 0
  m = missing(it " " ip)
  if (m != "") ne = add(ne, "memory and caches (" m " n/a)")
  else if (val(it) > 0.8 * val(ip)) exc = add(exc, "memory and caches (" q(it) " against " q(ip) ")")
  else if (has(cm) && val(cm) > 1) {
    memconf = 1
    cause = both(cause, "memory and caches (" q(it) " against " q(ip) ", " q(cm) ")")
  } else ne = add(ne, "memory and caches (" q(it) " against " q(ip) ", " q(cm) ")")

  # (e) global state inside compile: the sampler sees Scheme work only
  # (blocking in C on a shared lock is E3).
  ms = "profile.sampler.max-shift"
  if (!has(ms)) ne = add(ne, "extra Scheme work on global state (" short(ms) " n/a)")
  else if (val(ms) <= 5)
    exc = add(exc, "extra Scheme work on global state (" q(ms, " points") ", frame " name(ms) ")")
  else ne = add(ne, "extra Scheme work on global state (" q(ms, " points") ", frame " name(ms) ": check by hand)")

  if (plconf) tok = tok (tok == "" ? "" : "+") "placement"
  if (memconf) tok = tok (tok == "" ? "" : "+") "memory"
  if (tok == "") tok = "not-established"
  s = cause == "" ? "" : "cause: " cause
  if (exc != "") s = add(s, "excluded: " exc)
  if (ne != "") s = add(s, "not established: " ne)
  if (nostop != "") s = add(s, "D39 stands: " nostop)
  if (check != "") s = add(s, check)

  if (stop != "" && chez != pinned)
    s = "the D39 stop pattern shows on " chez " only, which never stops (" stop "); " s
  else if (stop != "") {
    tok = "stop-ask"
    s = "threads may be viable (D39): " stop "; stop and ask the human; " s
  }
  if (why != "") {
    s = "not a full run (" why "); this run reads: " tok "; " s
    tok = "undecided"
  }
  printf "profile.conclusion\t%s\t%s\t-\t-\t-\t%d\t%s\n", chez, tok, runs, s
}'

# perf CSV: value,unit,event,...
PERFKEYS='
$3 ~ /^cycles/ && $1 ~ /^[0-9]+$/ { print "cycles", $1; c = $1 }
$3 ~ /^instructions/ && $1 ~ /^[0-9]+$/ { print "instructions", $1; i = $1 }
$3 ~ /^cache-misses/ && $1 ~ /^[0-9]+$/ { print "cache-misses", $1; m = $1 }
$3 ~ /^cache-references/ && $1 ~ /^[0-9]+$/ { r = $1 }
END { if (c > 0) print "ipc", i / c; if (r > 0) print "miss-rate", 100 * m / r }'

offset_runs=0
checked=0
cores_seen=yes
# log O NAME LABEL: the values of one run into L/NAME-LABEL.KEY. A run
# with a compile outside its pin set is left out (counted).
log() {
  o=$1; p=$L/$2-$3
  fs=$(files_of "$o" "$2")
  vals=
  # $fs: no spaces in our paths, no quotes on purpose.
  [ -n "$fs" ] && vals=$(awk -v set="$(set_of "$3")" -v zen5="$(cpus "$ZEN5")" \
    -v half="$HALF" "$METRICS" $fs)
  nc=$(echo "$vals" | awk '$1 == "nocore" { print $2 }')
  [ "${nc:-0}" != 0 ] && cores_seen=no
  t=$(echo "$vals" | awk '$1 == "tot" { print $2 }')
  checked=$((checked + ${t:-0}))
  off=$(echo "$vals" | awk '$1 == "offset" { print $2 }')
  if [ "${off:-0}" != 0 ]; then
    offset_runs=$((offset_runs + 1))
    return 0
  fi
  [ -n "$vals" ] && echo "$vals" | while read -r k v; do echo "$v" >> "$p.$k"; done
  # Sampler counts (smp-*): "NAME COUNT", summed later.
  [ -n "$fs" ] && awk '$1 == "sample" { print $3, $4 }' $fs >> "$p.samples"
  # Groups: the sum of the children's max RSS too (the group's %M is
  # the largest child only).
  for f in $fs; do [ -f "$f.time" ] && tail -n 1 "$f.time"; done |
    awk -v p="$p" -v n="$(echo "$fs" | wc -w)" '{ s += $4 }
      END { if (n > 1 && NR > 0) print s >> (p ".rss-sum") }'
  tail -n 1 "$o.time" | awk -v p="$p" '
    { print $1 >> (p ".wall"); print $2 + $3 >> (p ".cpu"); print $4 >> (p ".rss") }'
  if [ -f "$o.perf" ]; then
    awk -F, "$PERFKEYS" "$o.perf" | while read -r k v; do
      echo "$v" >> "$p.$k"
    done
  fi
  if [ -f "$o.mhz" ]; then
    awk -v p="$L/mhz-$3" 'NR == 1 { mn = $1; mx = $2 }
      { if ($1 < mn) mn = $1; if ($2 > mx) mx = $2 }
      END { if (NR > 0) { print mn >> (p ".min"); print mx >> (p ".max") } }' \
      "$o.mhz"
  fi
}

# 1. One warm-up round, then RUNS counted ones; every pair once per
# round, in turn. E0 runs (seq, thr4, proc4) go under perf stat.
bad_runs=
# E3/E7 runs that failed: their rows are n/a, a row says so, but they
# are extras (not timed), so they do not fail the run or its checks.
long_bad=
loads=
i=0
while [ "$i" -le "$RUNS" ]; do
  l=$(cut -d ' ' -f 1-3 /proc/loadavg 2> /dev/null) || l=unknown
  loads="$loads$i $l
"
  for sp in $PAIRS; do
    s=${sp%@*}; p=${sp#*@}
    [ -f "$L/$s-$p.failed" ] && continue
    o=$R/$s-$p.$i
    wrap=none
    case $s in seq | thr4 | proc4 | boot) [ "$perf_ok" = yes ] && wrap=perf ;; esac
    st=$(set_of "$p")
    mhz "$st" > "$o.mhz"
    if exe "$o" "$s" "$p" "$wrap"; then
      mhz "$st" >> "$o.mhz"
      [ "$i" -gt 0 ] && log "$o" "$s" "$p"
    else
      # Its rows become n/a; the other setups still give theirs.
      bad_runs="$bad_runs $s-$p.$i"
      for f in "$L/$s-$p".*; do [ -f "$f" ] && rm -f -- "$f"; done
      : > "$L/$s-$p.failed"
    fi
  done
  i=$((i + 1))
done
# 2. E4: one strace run of each (counts only, not timed). nogc-thr4 and
# nogc-alloc-4 have no collection: what is left is mutex traffic.
STRACED="seq thr4 nogc-thr4 ctl-alloc-4 nogc-alloc-4 ctl-intern-4"
if [ "$strace_ok" = yes ]; then
  for s in $STRACED; do
    o=$R/strace-$s-$P1
    if exe "$o" "$s" "$P1" strace; then
      t=$(awk '$1 == "run" { print $14 }' "$o")
      checked=$((checked + ${t:-0}))
    else
      bad_runs="$bad_runs strace-$s"
      : > "$o.failed"
    fi
  done
fi

# 3. E3: gdb sampling of one thr4 run on <P1>, GDB_C compiles per unit.
# Attach, take every thread's innermost 8 frames, detach; again every
# 0.1 s until GDB_N attaches or the run ends. ptrace stops the process:
# no time rows from it. The pid file holds the scheme pid (exec).
gdb_done=0
if [ "$gdb_ok" = yes ]; then
  o=$R/gdb-thr4-$P1
  st=$(set_of "$P1")
  tp=
  [ -n "$st" ] && tp="taskset -c $(echo "$st" | tr ' ' ,)"
  : > "$o.gdb"
  # $tp: no quotes, on purpose (empty or a command prefix).
  timeout 1800 sh -c 'echo $$ > "$1"; shift; exec "$@"' sh "$o.pid" $tp \
    "$SCHEME" -q --script "$THR" prof "$MOD" "$EXP" 4 4 "$GDB_C" default 0 \
    "$o" compile 0 0 > "$o.log" 2>&1 &
  bg=$!
  k=0
  while [ ! -s "$o.pid" ] && [ "$k" -lt 100 ]; do sleep 0.05; k=$((k + 1)); done
  pid=$(cat "$o.pid" 2> /dev/null)
  while [ -n "$pid" ] && [ "$gdb_done" -lt "$GDB_N" ] && kill -0 "$pid" 2> /dev/null
  do
    echo "=== sample $gdb_done $pid" >> "$o.gdb"
    timeout 60 gdb -p "$pid" -batch -ex 'thread apply all bt 8' \
      >> "$o.gdb" 2> /dev/null
    gdb_done=$((gdb_done + 1))
    sleep 0.1
  done
  if wait "$bg"; then
    t=$(awk '$1 == "run" { print $14 }' "$o")
    checked=$((checked + ${t:-0}))
  else
    long_bad="$long_bad gdb-thr4"
    : > "$o.failed"
  fi
fi
# 4. E7: perf record of one thr4 and one proc4 run on <P1>, then a flat
# perf report (no -g: Chez has no frame pointers). Not timed.
if [ "$prec_ok" = yes ]; then
  for s in thr4 proc4; do
    o=$R/record-$s-$P1
    if exe "$o" "$s" "$P1" record; then
      for f in $(files_of "$o" "$s"); do
        t=$(awk '$1 == "run" { print $14 }' "$f")
        checked=$((checked + ${t:-0}))
      done
      timeout 600 perf report -i "$o.data" --stdio -n --sort dso,sym -t "$tab" \
        > "$o.report" 2> "$o.report.err" || : > "$o.failed"
    else
      : > "$o.failed"
    fi
    [ -f "$o.failed" ] && long_bad="$long_bad record-$s"
  done
fi

# why FILE...: why rows from these log files are n/a, or nothing.
why() {
  for f; do
    case $f in *-any.*) ;; *)
      [ "$cores_seen" = no ] && [ "$LABELS" != any ] && {
        echo "pin not verified (no sched_getcpu)"; return; } ;;
    esac
    [ -f "${f%.*}.failed" ] && { echo "a run of this setup failed (see raw/)"; return; }
    [ -s "$f" ] || { echo "no data (runs off their pin set?)"; return; }
  done
}

# srow TAG FILE DIV FMT UNIT NOTE: median, min, max of the numbers in
# FILE, each divided by DIV. n/a if FILE has none.
srow() {
  y=$(why "$2")
  if [ -n "$y" ]; then na "$1" "$5" "$y"; return; fi
  sort -g "$2" | awk -v tag="$1" -v chez="$chez" -v div="$3" -v fmt="$4" \
    -v unit="$5" -v note="$6" '
    { a[NR] = $1 / div }
    END {
      m = NR % 2 ? a[(NR + 1) / 2] : (a[NR / 2] + a[NR / 2 + 1]) / 2
      printf "%s\t%s\t" fmt "\t" fmt "\t" fmt "\t%s\t%d\t%s\n",
        tag, chez, m, a[1], a[NR], unit, NR, note
    }'
}

# stats FILE: "median min max n".
stats() {
  sort -g "$1" | awk '{ a[NR] = $1 }
    END { if (NR == 0) exit 1
      print (NR % 2 ? a[(NR + 1) / 2] : (a[NR / 2] + a[NR / 2 + 1]) / 2), a[1], a[NR], NR }'
}

# ratio TAG FA FB FMT UNIT NOTE: median(FA) / median(FB). The note says
# whether the min-max ranges of A and B overlap.
ratio() {
  y=$(why "$2" "$3")
  if [ -n "$y" ]; then na "$1" "$5" "$y"; return; fi
  set -- "$1" "$2" "$3" "$4" "$5" "$6" $(stats "$2") $(stats "$3")
  # $7-$10: A median min max n; $11-$14: B.
  awk -v tag="$1" -v chez="$chez" -v f="$4" -v unit="$5" -v note="$6" \
    -v am="$7" -v alo="$8" -v ahi="$9" -v an="${10}" \
    -v bm="${11}" -v blo="${12}" -v bhi="${13}" -v bn="${14}" 'BEGIN {
      o = (alo <= bhi && blo <= ahi) ? "ranges overlap" : "ranges disjoint"
      n = an < bn ? an : bn
      printf "%s\t%s\t" f "\t-\t-\t%s\t%d\t%s; %s\n", tag, chez, am / bm, unit, n,
        note, o }'
}

median_of() {
  if [ -s "$1" ]; then stats "$1" | awk '{ print $1 }'; else echo -; fi
}

pin_note() {
  case $1 in
    fast) echo "pinned to $(set_of fast) (PROFILE_PIN_FAST)" ;;
    slow) echo "pinned to $(set_of slow) (PROFILE_PIN_SLOW)" ;;
    *) echo "not pinned: core placement is a confound" ;;
  esac
}
label_na() {
  case $1 in fast) echo "PROFILE_PIN_FAST not set" ;;
    slow) echo "PROFILE_PIN_SLOW not set" ;; esac
}

# 5. Rows, into rows.tsv (the H rows come first and need the load at
# the end).
{
# E0: placement (unpinned runs).
if [ "$LABELS" = any ]; then PL=any
elif [ "$PLACE" = 1 ]; then PL=any
else PL=; fi
for s in thr4 proc4; do
  t=profile.place.$s
  if [ -z "$PL" ]; then
    for x in -5c-share -smt-pair-share -inproc; do
      na "$t$x" - "skipped (PROFILE_PLACE=0)"
    done
    continue
  fi
  srow "$t-5c-share" "$L/$s-$PL.5c-share" 1 %.1f % \
    "compiles on CPUs outside PROFILE_ZEN5 ($ZEN5, a guess); not pinned"
  srow "$t-smt-pair-share" "$L/$s-$PL.smt-pair-share" 1 %.1f % \
    "compiles whose SMT sibling (CPU +- nproc/2) ran another unit in the run (not checked for overlap in time); not pinned"
  srow "$t-inproc" "$L/$s-$PL.inproc" 1e9 %.3f s "timed region; not pinned"
done
if [ -n "$PL" ]; then
  ratio profile.place.thr4-over-proc4 "$L/thr4-$PL.inproc" \
    "$L/proc4-$PL.inproc" %.2f x "inproc thr4 / proc4; not pinned"
else
  na profile.place.thr4-over-proc4 x "skipped (PROFILE_PLACE=0)"
fi

# E0: per-compile thread CPU under the same pin; MHz.
for p in $LABELS; do
  if ! set_ok "$p"; then
    for s in seq thr4 proc4; do
      na "profile.cpu.$s-$p-per-compile-cpu" ms "$(label_na "$p")"
      na "profile.cpu.$s-$p-inproc" s "$(label_na "$p")"
    done
    na "profile.cpu.thr4-over-proc4-$p" x "$(label_na "$p")"
    na "profile.cpu.thr4-over-proc4-$p-inproc" x "$(label_na "$p")"
    na "profile.cpu.proc4-$p-together" s "$(label_na "$p")"
    na "profile.mhz.$p-min" MHz "$(label_na "$p")"
    na "profile.mhz.$p-max" MHz "$(label_na "$p")"
    continue
  fi
  pn=$(pin_note "$p")
  for s in seq thr4 proc4; do
    srow "profile.cpu.$s-$p-per-compile-cpu" "$L/$s-$p.steady-cpu" 1e6 %.1f \
      ms "thread CPU per compile, compiles 1.. (mean per run); $pn"
    srow "profile.cpu.$s-$p-inproc" "$L/$s-$p.inproc" 1e9 %.3f s \
      "timed region (proc4: the longest); under perf stat; $pn"
  done
  ap=-
  [ -s "$L/proc4-$p.apart" ] && ap=$(awk '{ s += $1 } END { print s }' "$L/proc4-$p.apart")
  srow "profile.cpu.proc4-$p-together" "$L/proc4-$p.together" 1e9 %.3f s \
    "proc4: last region end - first region start (monotonic t0 lines); runs where the 4 regions do not all overlap: $ap; $pn"
  ratio "profile.cpu.thr4-over-proc4-$p" "$L/thr4-$p.steady-cpu" \
    "$L/proc4-$p.steady-cpu" %.2f x "per-compile CPU thr4 / proc4; $pn"
  ratio "profile.cpu.thr4-over-proc4-$p-inproc" "$L/thr4-$p.inproc" \
    "$L/proc4-$p.inproc" %.2f x "inproc thr4 / proc4 (D39 stop at <= 1.15); $pn"
  if [ "$p" = any ]; then
    na "profile.mhz.$p-min" MHz "not pinned"
    na "profile.mhz.$p-max" MHz "not pinned"
  else
    srow "profile.mhz.$p-min" "$L/mhz-$p.min" 1 %.0f MHz \
      "lowest cpu MHz of the pin set before or after a run (per run)"
    srow "profile.mhz.$p-max" "$L/mhz-$p.max" 1 %.0f MHz \
      "highest cpu MHz of the pin set before or after a run (per run)"
  fi
done
srow profile.cpu.first-compile-ratio "$L/thr4-$P1.first-ratio" 1 %.2f x \
  "thr4: compile 0 CPU / compiles 1.. CPU; $(pin_note "$P1")"

# E0b: perf stat on the same runs.
for p in $LABELS; do
  for s in seq thr4 proc4; do
    t=profile.perf.$s-$p
    if ! set_ok "$p" || [ "$perf_ok" != yes ]; then
      if set_ok "$p"; then wy=$perf_why; else wy=$(label_na "$p"); fi
      na "$t-instructions" 1e9 "$wy"; na "$t-cycles" 1e9 "$wy"
      na "$t-ipc" - "$wy"; na "$t-cache-misses" 1e6 "$wy"
      na "$t-miss-rate" % "$wy"
      continue
    fi
    pn="whole process, user space; $(pin_note "$p")"
    srow "$t-instructions" "$L/$s-$p.instructions" 1e9 %.3f 1e9 \
      "instructions:u; $pn"
    srow "$t-cycles" "$L/$s-$p.cycles" 1e9 %.3f 1e9 "cycles:u; $pn"
    srow "$t-ipc" "$L/$s-$p.ipc" 1 %.3f - "instructions / cycles; $pn"
    srow "$t-cache-misses" "$L/$s-$p.cache-misses" 1e6 %.2f 1e6 \
      "cache-misses:u; $pn"
    srow "$t-miss-rate" "$L/$s-$p.miss-rate" 1 %.1f % \
      "cache-misses / cache-references; $pn"
  done
  for x in instructions cycles cache-misses; do
    t=profile.perf.thr4-over-proc4-$p-$x
    if ! set_ok "$p" || [ "$perf_ok" != yes ]; then
      if set_ok "$p"; then wy=$perf_why; else wy=$(label_na "$p"); fi
      na "$t" x "$wy"
    else
      ratio "$t" "$L/thr4-$p.$x" "$L/proc4-$p.$x" %.2f x \
        "thr4 / proc4, whole process: proc4 boots Chez 4 times; $(pin_note "$p")"
    fi
  done
  # The boot baseline: package.ss info alone (start-up and boot files).
  for x in instructions cycles; do
    t=profile.perf.boot-$p-$x
    if ! set_ok "$p" || [ "$perf_ok" != yes ]; then
      if set_ok "$p"; then wy=$perf_why; else wy=$(label_na "$p"); fi
      na "$t" 1e9 "$wy"; na "profile.perf.thr4-over-proc4-$p-$x-noboot" x "$wy"
      continue
    fi
    srow "$t" "$L/boot-$p.$x" 1e9 %.3f 1e9 \
      "$x:u of scheme --script package.ss info; $(pin_note "$p")"
    y=$(why "$L/boot-$p.$x" "$L/thr4-$p.$x" "$L/proc4-$p.$x")
    if [ -n "$y" ]; then
      na "profile.perf.thr4-over-proc4-$p-$x-noboot" x "$y"
    else
      v=$(awk -v b="$(median_of "$L/boot-$p.$x")" \
        -v t="$(median_of "$L/thr4-$p.$x")" -v q="$(median_of "$L/proc4-$p.$x")" \
        'BEGIN { printf "%.2f", (t - b) / (q - 4 * b) }')
      row "profile.perf.thr4-over-proc4-$p-$x-noboot" "$v" - - x "$RUNS" \
        "(thr4 - 1 boot) / (proc4 - 4 boots), medians; $(pin_note "$p")"
    fi
  done
done

# E2: per-thread kernel counters and the GC stops.
for p in $LABELS; do
  for s in seq thr4; do
    t=profile.sched.$s-$p
    if ! set_ok "$p"; then
      for x in idle rqwait stopped-other rest; do na "$t-$x" % "$(label_na "$p")"; done
      for x in vol nonvol vol-nongc; do
        na "$t-$x-per-compile" - "$(label_na "$p")"
      done
      continue
    fi
    if [ ! -s "$L/$s-$p.idle" ]; then
      y=$(why "$L/$s-$p.inproc")
      [ -n "$y" ] || y="no /proc/thread-self counters"
      for x in idle rqwait stopped-other rest; do na "$t-$x" % "$y"; done
      for x in vol nonvol vol-nongc; do na "$t-$x-per-compile" - "$y"; done
      continue
    fi
    pn=$(pin_note "$p")
    hot=$(awk '$1 > 5 { n++ } END { print n + 0 }' "$L/$s-$p.rq-max")
    srow "$t-idle" "$L/$s-$p.idle" 1 %.1f % \
      "(thread wall - thread CPU) / thread wall, mean over units; $pn"
    srow "$t-rqwait" "$L/$s-$p.rqwait" 1 %.1f % \
      "run-queue wait (schedstat) / thread wall; $hot runs with a unit over 5%; $pn"
    srow "$t-stopped-other" "$L/$s-$p.stopped-other" 1 %.1f % \
      "wall of collections run by other threads, inside the unit / thread wall; $pn"
    srow "$t-rest" "$L/$s-$p.rest" 1 %.1f % \
      "idle - rqwait - stopped-other: rendezvous arrival, mutex, page faults; $pn"
    srow "$t-vol-per-compile" "$L/$s-$p.vol-pc" 1 %.1f - \
      "voluntary context switches per compile; $pn"
    srow "$t-nonvol-per-compile" "$L/$s-$p.nonvol-pc" 1 %.1f - \
      "involuntary context switches per compile; $pn"
    srow "$t-vol-nongc-per-compile" "$L/$s-$p.vol-nongc-pc" 1 %.1f - \
      "(voluntary - collections by other threads in the unit) per compile; $pn"
  done
done

# E1: GC off.
pn=$(pin_note "$P1")
nogc_bad=
for s in seq thr4 proc4; do
  f=$L/nogc-$s-$P1.gc-count
  if [ -s "$f" ]; then
    n=$(awk '{ s += $1 } END { print s + 0 }' "$f")
    [ "$n" != 0 ] && nogc_bad="$nogc_bad nogc-$s: $n"
  fi
done
for s in seq thr4 proc4; do
  t=profile.nogc.$s-$P1
  if [ -n "$nogc_bad" ]; then
    na "$t" s "void: collections in the region:$nogc_bad"
    na "$t-inproc" s "void: collections in the region:$nogc_bad"
    continue
  fi
  srow "$t" "$L/nogc-$s-$P1.wall" 1 %.3f s \
    "whole process, collect-trip-bytes $TNOGC, $NOGC_C compiles per unit; $pn"
  srow "$t-inproc" "$L/nogc-$s-$P1.inproc" 1e9 %.3f s \
    "timed region, no collection in it; $pn"
done
if [ -n "$nogc_bad" ]; then
  na "profile.nogc.thr4-$P1-busy" % "void:$nogc_bad"
  na profile.nogc.speedup-thr4 x "void:$nogc_bad"
  na profile.nogc.thr4-over-proc4 x "void:$nogc_bad"
else
  srow "profile.nogc.thr4-$P1-busy" "$L/nogc-thr4-$P1.busy" 1 %.1f % \
    "mean of thread CPU / thread wall; $pn"
  ratio profile.nogc.speedup-thr4 "$L/nogc-seq-$P1.inproc" \
    "$L/nogc-thr4-$P1.inproc" %.2f x "inproc seq / thr4, GC off; $pn"
  ratio profile.nogc.thr4-over-proc4 "$L/nogc-thr4-$P1.inproc" \
    "$L/nogc-proc4-$P1.inproc" %.2f x "inproc thr4 / proc4, GC off; $pn"
fi

# E2b: per-collection cost from the wrapped handler.
for s in seq thr4 proc1 t64-seq t64-thr4 t64-proc1 t256-thr4; do
  case $s in
    t64-*) n=${s#t64-}-trip64 ;;
    t256-*) n=${s#t256-}-trip256 ;;
    *) n=$s ;;
  esac
  t=profile.gc.$n
  f=$L/$s-$P1
  srow "$t-per-collection-real" "$f.per-coll-real" 1e6 %.2f ms \
    "handler wall per collection (mean per run); $pn"
  srow "$t-per-collection-cpu" "$f.per-coll-cpu" 1e6 %.2f ms \
    "time-process per collection, sweepers too (mean per run); $pn"
  srow "$t-count" "$f.hgc-count" 1 %.1f - \
    "collections seen by the handler (sstats: median $(median_of "$f.gc-count")); $pn"
  srow "$t-stopped-share" "$f.stopped-share" 1 %.1f % \
    "sum of handler wall / timed region; $pn"
done

# E2c: thread-preserve-ownership!.
if [ "$own_ok" = "#t" ]; then
  srow profile.gc.thr4-own-inproc "$L/own-thr4-$P1.inproc" 1e9 %.3f s \
    "thr4, each unit calls (thread-preserve-ownership!) first; $pn"
  srow profile.gc.thr4-own-per-collection-real \
    "$L/own-thr4-$P1.per-coll-real" 1e6 %.2f ms "handler wall per collection; $pn"
  ratio profile.gc.thr4-own-over-thr4 "$L/own-thr4-$P1.inproc" \
    "$L/thr4-$P1.inproc" %.2f x "inproc; $pn"
  ratio profile.gc.thr4-own-over-proc4 "$L/own-thr4-$P1.inproc" \
    "$L/proc4-$P1.inproc" %.2f x "inproc (D39 stop at <= 1.15); $pn"
else
  for x in thr4-own-inproc thr4-own-per-collection-real thr4-own-over-thr4 \
    thr4-own-over-proc4; do
    na "profile.gc.$x" - "thread-preserve-ownership! absent"
  done
fi

# E2d: the trip series (8 MB: the E0 runs).
for tr in 8 64 256; do
  case $tr in 8) pre= ;; *) pre=t$tr- ;; esac
  ratio "profile.gc.speedup-thr4-trip$tr" "$L/${pre}seq-$P1.inproc" \
    "$L/${pre}thr4-$P1.inproc" %.2f x \
    "inproc seq / thr4, collect-trip-bytes $tr MB; $pn"
  gt=$(median_of "$L/${pre}thr4-$P1.gc-count")
  gp=$(median_of "$L/${pre}proc4-$P1.gc-count")
  ratio "profile.gc.thr4-over-proc4-trip$tr" "$L/${pre}thr4-$P1.inproc" \
    "$L/${pre}proc4-$P1.inproc" %.2f x \
    "inproc thr4 / proc4, collect-trip-bytes $tr MB (D39 stop at <= 1.15); collections thr4 $gt, proc4 $gp (sum of 4); $pn"
done
# The same nursery per worker: 256 MB shared by 4 threads, 64 MB each
# process.
gt=$(median_of "$L/t256-thr4-$P1.gc-count")
gp=$(median_of "$L/t64-proc4-$P1.gc-count")
ratio profile.gc.thr4-trip256-over-proc4-trip64 "$L/t256-thr4-$P1.inproc" \
  "$L/t64-proc4-$P1.inproc" %.2f x \
  "inproc, 64 MB of trip per worker (D39 stop at <= 1.15); collections thr4 $gt, proc4 $gp (sum of 4); $pn"
# The same two on the slow pin (the D39 rule reads them when the fast
# pin's ranges overlap).
if [ "$P1" = fast ] && [ -n "$SLOW" ]; then
  ps_=$(pin_note slow)
  ratio profile.gc.thr4-over-proc4-trip256-slow "$L/t256-thr4-slow.inproc" \
    "$L/t256-proc4-slow.inproc" %.2f x "inproc thr4 / proc4, collect-trip-bytes 256 MB; $ps_"
  ratio profile.gc.thr4-trip256-over-proc4-trip64-slow \
    "$L/t256-thr4-slow.inproc" "$L/t64-proc4-slow.inproc" %.2f x \
    "inproc, 64 MB of trip per worker; $ps_"
else
  for x in thr4-over-proc4-trip256-slow thr4-trip256-over-proc4-trip64-slow; do
    na "profile.gc.$x" x "needs PROFILE_PIN_FAST and PROFILE_PIN_SLOW"
  done
fi

# E5: control workloads, 1 thread against 4.
for p in $LABELS; do
  for w in compute alloc intern; do
    t=profile.ctl.$w
    if ! set_ok "$p"; then
      na "$t-eff4-$p" x "$(label_na "$p")"
      na "$t-1-$p-per-call-cpu" ms "$(label_na "$p")"
      na "$t-4-$p-per-call-cpu" ms "$(label_na "$p")"
      continue
    fi
    pn2=$(pin_note "$p")
    ratio "$t-eff4-$p" "$L/ctl-$w-1-$p.inproc" "$L/ctl-$w-4-$p.inproc" %.2f x \
      "inproc 1 unit on 1 thread / 4 units on 4 threads; ideal 1; $pn2"
    srow "$t-1-$p-per-call-cpu" "$L/ctl-$w-1-$p.steady-cpu" 1e6 %.1f ms \
      "thread CPU per pseudo-compile, 1 thread; $pn2"
    srow "$t-4-$p-per-call-cpu" "$L/ctl-$w-4-$p.steady-cpu" 1e6 %.1f ms \
      "thread CPU per pseudo-compile, 4 threads; $pn2"
  done
done

# E4: futex calls under strace.
for s in $STRACED; do
  t=profile.futex.$s
  o=$R/strace-$s-$P1
  if [ "$strace_ok" != yes ]; then
    na "$t-calls" - "$strace_why"; na "$t-calls-per-compile" - "$strace_why"
    continue
  fi
  if [ -f "$o.failed" ]; then
    na "$t-calls" - "the strace run failed (see raw/)"
    na "$t-calls-per-compile" - "the strace run failed (see raw/)"
    continue
  fi
  calls=$(awk '$NF == "futex" { print $4 }' "$o.strace")
  set -- $(awk '$1 == "run" { print $8, $14 }' "$o")
  row "$t-calls" "${calls:-0}" - - - 1 \
    "strace -f -c, one run, not timed; $1 collections in it; $pn"
  v=$(awk -v c="${calls:-0}" -v n="$2" 'BEGIN { printf "%.1f", c / n }')
  row "$t-calls-per-compile" "$v" - - - 1 \
    "over the $2 (pseudo-)compiles of the run; $pn"
done

# E6: the Scheme sampler. Shares of all samples of the counted rounds,
# by the name of the innermost named frame.
for s in seq thr4; do
  t=profile.sampler.$s
  f=$L/smp-$s-$P1.samples
  y=$(why "$f")
  if [ -n "$y" ]; then
    for i in 1 2 3; do na "$t-top$i" % "$y"; done
    na "$t-samples" - "$y"
    continue
  fi
  awk '{ c[$1] += $2; n += $2 } END { for (k in c) print 100 * c[k] / n, k, c[k], n }' \
    "$f" | sort -k1,1gr -k2,2 > "$f.top"
  n=$(awk 'NR == 1 { print $4 }' "$f.top")
  row "$t-samples" "$n" - - - "$RUNS" \
    "samples, every $TICKS ticks, Scheme code only; $(pin_note "$P1")"
  for i in 1 2 3; do
    # read, not set --: names like asm-size* would glob.
    read -r a b <<EOF
$(awk -v i="$i" 'NR == i { printf "%.1f %s", $1, $2 }' "$f.top")
EOF
    if [ -n "$b" ]; then
      row "$t-top$i" "$a" - - % "$RUNS" "frame $b; $(pin_note "$P1")"
    else
      na "$t-top$i" % "fewer than $i frame names"
    fi
  done
done
# The largest change of share, seq to thr4, over the top 10 of each.
y=$(why "$L/smp-seq-$P1.samples" "$L/smp-thr4-$P1.samples")
if [ -n "$y" ]; then
  na profile.sampler.max-shift % "$y"
else
  read -r a b c d <<EOF
$(awk 'FNR == 1 { f++ } { sh[f, $2] = $1; if (FNR <= 10) top[$2] = 1 }
    END { for (k in top) { d = sh[2, k] - sh[1, k]; a = d < 0 ? -d : d
        if (a > m || nm == "") { m = a; nm = k } }
      printf "%.1f %s %.1f %.1f", m, nm, sh[1, nm], sh[2, nm] }' \
    "$L/smp-seq-$P1.samples.top" "$L/smp-thr4-$P1.samples.top")
EOF
  row profile.sampler.max-shift "$a" - - % "$RUNS" \
    "frame $b: $c% in seq, $d% in thr4 (excluded <= 5, suspect >= 15); $(pin_note "$P1")"
fi
# The runs without the sampler are the E0 ones (under perf stat, and
# seq is the first of a round): only a rough figure.
ratio profile.sampler.overhead "$L/smp-seq-$P1.inproc" "$L/seq-$P1.inproc" \
  %.2f x "inproc seq with the sampler / without (under perf stat, first of the round); $(pin_note "$P1")"
ratio profile.sampler.overhead-thr4 "$L/smp-thr4-$P1.inproc" "$L/thr4-$P1.inproc" \
  %.2f x "inproc thr4 with the sampler / without (under perf stat); $(pin_note "$P1")"

# E3: gdb samples, classified per thread (GDBCLASS).
G3=$R/gdb-thr4-$P1
if [ "$gdb_ok" != yes ]; then g3why=$gdb_why
elif [ -f "$G3.failed" ]; then g3why="the gdb run failed (see raw/)"
else
  g3why=
  awk "$GDBCLASS" "$G3.gdb" > "$G3.class"
fi
gv() { awk -v k="$1" -v n="$2" '$1 == k && $2 == n { print $3 }' "$G3.class"; }
if [ -z "$g3why" ]; then
  gw_=$(awk '$1 == "workers" { print $2 }' "$G3.class")
  gs_=$(awk '$1 == "sweepers" { print $2 }' "$G3.class")
  row profile.gdb.samples "$gdb_done" - - - 1 \
    "attaches; worker samples ${gw_:-0}, sweeper samples ${gs_:-0}; thr4, $GDB_C compiles per unit, not timed; $(pin_note "$P1")"
else
  gw_=0
  gs_=0
  na profile.gdb.samples - "$g3why"
fi
for c in scheme-code gc-collecting rendezvous-wait tc-mutex-wait \
  alloc-mutex-wait scheme-mutex-wait other-mutex-wait alloc-c os-memory \
  other-c; do
  if [ -n "$g3why" ]; then na "profile.gdb.thr4-$c" % "$g3why"; continue; fi
  if [ "${gw_:-0}" -eq 0 ]; then na "profile.gdb.thr4-$c" % "no worker samples"; continue; fi
  v=$(gv class "$c")
  row "profile.gdb.thr4-$c" "$(awk -v v="${v:-0}" -v n="$gw_" 'BEGIN { printf "%.1f", 100 * v / n }')" \
    - - % 1 "${v:-0} of $gw_ worker samples"
done
for c in work idle lock; do
  if [ -n "$g3why" ]; then na "profile.gdb.sweeper-$c" % "$g3why"; continue; fi
  if [ "${gs_:-0}" -eq 0 ]; then na "profile.gdb.sweeper-$c" % "no sweeper samples"; continue; fi
  v=$(gv class "sweeper-$c")
  row "profile.gdb.sweeper-$c" "$(awk -v v="${v:-0}" -v n="$gs_" 'BEGIN { printf "%.1f", 100 * v / n }')" \
    - - % 1 "${v:-0} of $gs_ sweeper samples"
done
# Who waits on a mutex: the C function that took it ("Scheme": the
# mutex-acquire primitive, with-tc-mutex in compile), and the innermost
# function of other-c.
for k in lock otherc; do
  case $k in lock) t=profile.gdb.lock ;; *) t=profile.gdb.other-c ;; esac
  if [ -n "$g3why" ] || [ "${gw_:-0}" -eq 0 ]; then
    for i in 1 2 3; do na "$t-top$i" % "${g3why:-no worker samples}"; done
    continue
  fi
  awk -v k="$k" '$1 == k { print $3, $2 }' "$G3.class" | sort -k1,1nr -k2,2 \
    > "$G3.$k"
  for i in 1 2 3; do
    read -r a b <<EOF
$(awk -v i="$i" 'NR == i { print $1, $2 }' "$G3.$k")
EOF
    if [ -n "$b" ]; then
      row "$t-top$i" "$(awk -v v="$a" -v n="$gw_" 'BEGIN { printf "%.1f", 100 * v / n }')" \
        - - % 1 "$b: $a of $gw_ worker samples"
    else
      na "$t-top$i" % "no name at rank $i (none sampled)"
    fi
  done
done

# E7: perf record split (PRECCLASS), % of all samples of the run.
for s in thr4 proc4; do
  o=$R/record-$s-$P1
  t=profile.perf-record.$s
  if [ "$prec_ok" != yes ]; then y=$prec_why
  elif [ -f "$o.failed" ]; then y="the perf record run failed (see raw/)"
  else
    y=
    awk -F "$tab" -v bin="$(basename "$SCHEME")" "$PRECCLASS" "$o.report" \
      > "$o.class"
  fi
  if [ -n "$y" ]; then
    na "$t-samples" - "$y"
  else
    row "$t-samples" "$(awk '$1 == "samples" { print $2 }' "$o.class")" - - - 1 \
      "perf record -F 999 -e cycles:u, not timed; $(pin_note "$P1")"
  fi
  for c in scheme-code gc alloc intern mutex libc-other other; do
    if [ -n "$y" ]; then na "$t-$c" % "$y"; continue; fi
    case $c in gc | alloc | intern | other)
      if [ "$syms" != yes ]; then na "$t-$c" % "stripped binary (no C symbols)"; continue; fi ;;
    esac
    v=$(awk -v c="$c" '$1 == "class" && $2 == c { print $3 }' "$o.class")
    row "$t-$c" "$(awk -v v="${v:-0}" 'BEGIN { printf "%.1f", v }')" - - % 1 \
      "% of the run's cycles:u (perf report --sort dso,sym is weighted by cycles)"
  done
done

# Memory and whole-process CPU of every setup.
for sp in $PAIRS; do
  s=${sp%@*}; p=${sp#*@}
  [ "$s" = boot ] && continue
  t=profile.mem.$s-$p
  case $(setup "$s") in
    group*)
      srow "$t-rss" "$L/$s-$p.rss" 1024 %.1f MiB \
        "max RSS of the largest process (the group's %M); sum of all: median $(median_of "$L/$s-$p.rss-sum") KiB; $(pin_note "$p")"
      ;;
    *) srow "$t-rss" "$L/$s-$p.rss" 1024 %.1f MiB "max RSS; $(pin_note "$p")" ;;
  esac
  srow "$t-cpu" "$L/$s-$p.cpu" 1 %.2f s \
    "user + sys of the whole process (sweepers too; groups: all children); $(pin_note "$p")"
done

# Load: counted runs (every setup) with a unit over 5% run-queue wait.
set -- "$L"/*.rq-max
if [ -f "$1" ]; then
  row profile.sched.hot-runs "$(cat "$@" | awk '$1 > 5 { n++ } END { print n + 0 }')" \
    - - - "$(cat "$@" | wc -l)" \
    "counted runs with a unit over 5% run-queue wait (another process took the CPU)"
else
  na profile.sched.hot-runs - "no /proc/thread-self counters"
fi
row profile.runs-off-set "$offset_runs" - - - "$RUNS" \
  "counted runs left out: a compile ended on a CPU outside the pin set"
if [ -n "$bad_runs" ]; then
  row profile.failed-runs "$(echo $bad_runs | wc -w)" - - - - \
    "failed:$bad_runs (see raw/*.log); their rows are n/a"
else
  row profile.failed-runs 0 - - - - "no run failed"
fi
if [ -n "$long_bad" ]; then
  row profile.long-failed "$(echo $long_bad | wc -w)" - - - - \
    "PROFILE_LONG runs that failed:$long_bad (see raw/); their rows are n/a, the rest stands"
else
  row profile.long-failed 0 - - - - "no PROFILE_LONG run failed (or none ran)"
fi
if [ "$checked" -gt 0 ] && [ -z "$bad_runs" ]; then v=pass; else v=fail; fi
row profile.checks "$v" - - - "$checked" \
  "every compile checked: (fE 7) of the new code (controls: a checksum)"
} > "$W/rows.tsv"
# The last row: the conclusion, from the rows above.
awk -v chez="$chez" -v pinned="$PINNED" -v compiles="$COMPILES" \
  -v funs="$FUNS" -v runs="$RUNS" -v fast="$FAST" -v slow="$SLOW" -v p1="$P1" \
  "$CONCLUDE" "$W/rows.tsv" > "$W/conclusion.tsv"
cat "$W/conclusion.tsv" >> "$W/rows.tsv"
load1=$(cut -d ' ' -f 1-3 /proc/loadavg 2> /dev/null) || load1=unknown

printf 'H\tchez\t%s\n' "$chez"
printf 'H\tdate\t%s\n' "$date"
printf 'H\tbinary\t%s\n' "$SCHEME"
printf 'H\tthreaded\t%s\n' "$threaded"
printf 'H\tpin-fast\t%s\n' "${FAST:-unset}"
printf 'H\tpin-slow\t%s\n' "${SLOW:-unset}"
printf 'H\tzen5\t%s\n' "$ZEN5 (a guess from clocks)"
printf 'H\tperf\t%s\n' "$perf_ok"
printf 'H\tstrace\t%s\n' "$strace_ok"
printf 'H\tgdb\t%s\n' "$gdb_h"
printf 'H\tsymbols\t%s\n' "$syms"
printf 'H\tlong\t%s\n' "$LONG (gdb: $gdb_ok, perf record: $prec_ok)"
printf 'H\tsample-ticks\t%s\n' "$TICKS"
printf 'H\tcores-seen\t%s\n' "$cores_seen"
printf 'H\tpreserve-ownership\t%s\n' "$own_ok"
printf 'H\tcollect-trip-bytes\t%s\n' "$trip_default"
printf 'H\tfuns\t%s\n' "$FUNS"
printf 'H\tcompiles\t%s\n' "$COMPILES (GC off: $NOGC_C)"
printf 'H\truns\t%s\n' "$RUNS"
printf 'H\tnproc\t%s\n' "$NPROC"
printf 'H\tload-start\t%s\n' "$load0"
printf '%s' "$loads" | while read -r n l; do
  [ -n "$n" ] && printf 'H\tload-round-%s\t%s\n' "$n" "$l"
done
printf 'H\tload-end\t%s\n' "$load1"
cat "$W/rows.tsv"
[ -z "$long_bad" ] ||
  echo "profile.sh: PROFILE_LONG runs failed:$long_bad (see $R)" >&2
[ -z "$bad_runs" ] || bad "runs failed:$bad_runs (see $R/*.log)"
exit 0
