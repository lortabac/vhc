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
#   MICRO_CPU         if set, a pin list must not contain it
# stdout: TSV. H rows first, then rows tag chez value min max unit runs
# note. A row that cannot run says n/a (runs 0) and why.
# Exit: 1 if a check or a run fails, 2 for a bad setup.
# Small mode (COMPILES 6, PROFILE_RUNS=3) is about 45 s per binary; the
# full size is a Long run (about 10 min per binary). Two runs with the same SCRATCH and Chez version
# remove each other's files. Sandbox numbers are relative only (D117).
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
num COMPILES "$COMPILES"
num FUNS "$FUNS"
num PROFILE_RUNS "$RUNS"
[ "$COMPILES" -ge 2 ] || die "COMPILES must be >= 2 (compile 0 is apart)"
[ "$FUNS" -ge 2 ] && [ "$FUNS" -le 100000 ] || die "FUNS must be 2..100000"
[ "$RUNS" -ge 1 ] || die "PROFILE_RUNS must be >= 1"
case $PLACE in 0 | 1) ;; *) die "PROFILE_PLACE must be 0 or 1" ;; esac
[ -x "$SCHEME" ] || die "not executable: $SCHEME"
[ -x /usr/bin/time ] || die "no /usr/bin/time"
NOGC_C=3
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

# Setups: kind units workers compiles trip work own. kind one: one
# process (workers 0: units in the main thread; 1: in a row on one
# forked thread; 4: a thread each). group: units processes of one unit.
# boot: package.ss info only (Chez start-up, for the perf baseline).
T64=67108864
T256=268435456
TNOGC=1500000000
setup() {
  c=$COMPILES
  case $1 in
    seq) echo "one 4 0 $c default compile 0" ;;
    thr4) echo "one 4 4 $c default compile 0" ;;
    proc4) echo "group 4 0 $c default compile 0" ;;
    proc1) echo "group 1 0 $c default compile 0" ;;
    t64-seq) echo "one 4 0 $c $T64 compile 0" ;;
    t64-thr4) echo "one 4 4 $c $T64 compile 0" ;;
    t64-proc4) echo "group 4 0 $c $T64 compile 0" ;;
    t64-proc1) echo "group 1 0 $c $T64 compile 0" ;;
    t256-seq) echo "one 4 0 $c $T256 compile 0" ;;
    t256-thr4) echo "one 4 4 $c $T256 compile 0" ;;
    t256-proc4) echo "group 4 0 $c $T256 compile 0" ;;
    own-thr4) echo "one 4 4 $c default compile 1" ;;
    nogc-seq) echo "one 4 0 $NOGC_C $TNOGC compile 0" ;;
    nogc-thr4) echo "one 4 4 $NOGC_C $TNOGC compile 0" ;;
    nogc-proc4) echo "group 4 0 $NOGC_C $TNOGC compile 0" ;;
    nogc-alloc-4) echo "one 4 4 $NOGC_C $TNOGC alloc 0" ;;
    boot) echo "boot 1 0 0 default none 0" ;;
    ctl-*-1) w=${1#ctl-}; echo "one 1 1 $c default ${w%-1} 0" ;;
    ctl-*-4) w=${1#ctl-}; echo "one 4 4 $c default ${w%-4} 0" ;;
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
# files at OUT*. WRAP: perf, strace or none.
exe() {
  o=$1
  set -- "$1" "$2" "$3" "$4" $(setup "$2")
  # $5 kind $6 units $7 workers $8 compiles $9 trip ${10} work ${11} own
  set_=$(set_of "$3")
  case $4 in
    perf) wrap="perf stat -x, -e $EV -o $o.perf --" ;;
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
      0 "$o" "${10}" 0 "${11}" > "$o.log" 2>&1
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

# 3. Rows, into rows.tsv (the H rows come first and need the load at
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
for s in seq thr4 proc1 t64-seq t64-thr4 t64-proc1; do
  case $s in t64-*) n=${s#t64-}-trip64 ;; *) n=$s ;; esac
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

row profile.runs-off-set "$offset_runs" - - - "$RUNS" \
  "counted runs left out: a compile ended on a CPU outside the pin set"
if [ -n "$bad_runs" ]; then
  row profile.failed-runs "$(echo $bad_runs | wc -w)" - - - - \
    "failed:$bad_runs (see raw/*.log); their rows are n/a"
else
  row profile.failed-runs 0 - - - - "no run failed"
fi
if [ "$checked" -gt 0 ] && [ -z "$bad_runs" ]; then v=pass; else v=fail; fi
row profile.checks "$v" - - - "$checked" \
  "every compile checked: (fE 7) of the new code (controls: a checksum)"
} > "$W/rows.tsv"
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
[ -z "$bad_runs" ] || bad "runs failed:$bad_runs (see $R/*.log)"
exit 0
