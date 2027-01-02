#!/bin/sh
# M4/S07.T03b: the human's reference run of the M4 spikes, in one go
# (from spikes/s07-reference.sh). Run it on the quiet machine from a
# checkout of m4/s07 (a worktree is fine). Not in the build, not in ci.
# About 2.5 h, plus the load waits.
#
# Usage: m4-reference.sh [--fresh] [--check] OUT [STEP...]
#        m4-reference.sh --summary OUT
#        m4-reference.sh --help
#   OUT   absolute dir outside the repo and the main checkout. Each
#         step writes in its own subdir and leaves OUT/<step>.done
#         when it passes; a rerun skips the done steps. Setup runs
#         whenever some step runs (also for a step list without it):
#         it is quick when nothing changed, and it makes sure the
#         objects are of this HEAD. Before a step runs, its old
#         outputs are removed (the spikes want a fresh R), so a failed
#         or old run is no problem. OUT/head has the git HEAD (and
#         -dirty) of the last run; if it differs, all the .done files
#         and OUT/setup are removed first, so results of different
#         commits never mix. Steps run in the fixed order, whatever
#         order STEPS has. A failed step stops the run, but the
#         summary and the tarball are still written.
#   --fresh    forget the done steps: run them all again
#   --check    check the args, OUT, the tools and dirs; print what each
#              step would run and remove. Writes nothing.
#   --summary  print the summary block again (from the files in OUT),
#              and write summary.txt and the tarball again
#   STEP  setup s4 s2 micro h10 tc (default: all, in this order)
#     setup  make bench-import GROUP=a, make build plugin, then
#            make trunk-build under /usr/bin/time -v (OUT/setup).
#            trunk-build comes after build: a build rebuilds the
#            runtime and makes the store stale. The first setup of a
#            HEAD empties OUT/trunk-obj, so trunk-build.time is the
#            cost of a build from empty (D261). Later setups are
#            incremental (trunk-build-incr.time, not a cost number).
#            A TRUNK_OBJ you set is never emptied.      (~1 min)
#     s4     spikes/s4-timer/run.sh      OUT/s4  (~1 h 50 min, plus its
#            own load wait of up to 20 min)
#     s2     spikes/s2-trunk/run.sh      OUT/s2     (~20 min)
#     micro  spikes/m4-micro/run.sh      OUT/micro  (~15 min)
#     h10    spikes/h10-startup/run.sh   OUT/h10, rows in OUT/h10.tsv,
#            H10_GROUPA=bench/a/rewrite             (~3 min)
#     tc     make trunk-check under /usr/bin/time -v, then a copy of
#            build/trunk-check/programs.tsv (OUT/tc). Last: it writes
#            in the checkout.                       (~5 min)
#   Before s4, s2, micro and h10 it waits up to 20 min (polling every
#   30 s) for the 1-minute load to go under 1, then goes on anyway and
#   logs it in machine.txt.
# Env (all optional; defaults work from a worktree of the main checkout):
#   SCHEME         default ~/.local/share/chez/10.4.1/bin/scheme
#   BOOT_DIR       default <main checkout>/build/boot
#   NOFIB_DIR      default <main checkout>/deps/nofib
#   TRUNK_OBJ      default OUT/trunk-obj (emptied by the first setup of
#                  a HEAD). Setup and the steps use the same one.
#   BENCH_CPU      default 0
#   S2_BUILD_CPUS  default 0-3
#   BENCH_JOBS     default 4
#   M4_REF_STUB=1  a test of this script: each step is a stub that
#                  writes a few rows in the real formats. No make, no
#                  spike, no load wait. Env problems are only warnings.
#                  M4_REF_STUB=fail-STEP: that stub fails (exit 1).
#                  The stub rows fire the summary's stop-and-ask lines.
#   CABAL_DIR and every spike knob (S4_*, S2_*, M4_*, H10_GROUPA) are
#   unset, except the ones above.
# Logs in OUT/logs/<step>.log; OUT/machine.txt has the git HEAD, the
# tools, and the load at each step's start and end. Keep the machine
# idle while it runs, and don't run make in this checkout.
#
# At the end (also after a failed step) it prints a summary block
# (also in OUT/summary.txt) and writes OUT/m4-reference.tgz (the rows,
# tables, logs, machine.txt, head and summary; no exes, no trunk-obj).
# For T04, copy back the tarball OUT/m4-reference.tgz (and paste the
# summary block).
# Exit 0 ok; 2 a usage or setup problem; else the failed step's exit.
set -u
# No global LC_ALL: make, ghc and ychr need the caller's locale (ychr
# writes UTF-8). Only our own awk runs with LC_ALL=C, so it reads
# 6.349 as a number under any locale. The spikes set their own.
awk() { LC_ALL=C command awk "$@"; }

die() { echo "m4-reference: $*" >&2; exit 2; }
warn() { echo "m4-reference: warning: $*" >&2; }

usage="usage: m4-reference.sh [--fresh] [--check] OUT [STEP...] | --summary OUT | --help"
ALL_STEPS="setup s4 s2 micro h10 tc"

FRESH='' CHECK='' SUMMARY=''
while [ $# -gt 0 ]; do
  case $1 in
    --fresh) FRESH=1; shift ;;
    --check) CHECK=1; shift ;;
    --summary) SUMMARY=1; shift ;;
    --help|-h) sed -n '2,/^set -u/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) die "unknown option $1 ($usage)" ;;
    *) break ;;
  esac
done
[ $# -ge 1 ] || die "$usage"
OUT=$1; shift
case $OUT in /*) ;; *) die "OUT must be absolute: $OUT" ;; esac
case $OUT in *[\ :\;\'\"\\]*) die "OUT has a bad char (space : ; quote backslash): $OUT" ;; esac
OUT=$(realpath -m "$OUT") || die "realpath failed for $OUT"
if [ -n "$SUMMARY" ]; then
  [ $# -eq 0 ] || die "--summary takes only OUT"
  [ -z "$FRESH$CHECK" ] || die "--summary goes alone"
fi
STEPS=${*:-$ALL_STEPS}
for s in $STEPS; do
  case " $ALL_STEPS " in *" $s "*) ;; *) die "unknown step $s ($ALL_STEPS)" ;; esac
done

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(git -C "$HERE" rev-parse --show-toplevel) || die "not in a git checkout"
MAIN=$(dirname "$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir)")
case $OUT/ in "$ROOT"/*|"$MAIN"/*) die "OUT must be outside the repo: $OUT" ;; esac

# ---- the summary ----

# tv FILE: /usr/bin/time -v's wall (s), CPU (user + sys, s) and peak
# RSS (KiB), or "missing".
tv() {
  [ -s "$1" ] || { echo "wall missing cpu missing peak-rss missing"; return; }
  awk -F': ' '
    /User time \(seconds\)/ { u = $NF; fu = 1 }
    /System time \(seconds\)/ { s = $NF; fs = 1 }
    /Elapsed \(wall clock\)/ {
      n = split($NF, a, ":"); w = 0
      for (i = 1; i <= n; i++) w = w * 60 + a[i]
      fw = 1 }
    /Maximum resident set size/ { r = $NF; fr = 1 }
    END {
      printf "wall %s cpu %s peak-rss %s\n",
        (fw ? sprintf("%.1f s", w) : "missing"),
        (fu && fs ? sprintf("%.1f s", u + s) : "missing"),
        (fr ? sprintf("%d KiB (%.2f GiB)", r, r / 1048576) : "missing") }' "$1"
}

# row FILE PREFIX NAME AWK-COND: the first row of FILE (TSV) where
# COND holds, as "PREFIX row", or "PREFIX NAME missing".
row() {
  r=
  [ -s "$1" ] && r=$(awk -F '\t' "$4 { \$1 = \$1; print; exit }" "$1")
  echo "$2 ${r:-$3 missing}"
}

# qrow NAME: micro's Q row NAME, or "Q internal NAME missing".
qrow() {
  r=
  [ -s "$Q" ] && r=$(awk -F '\t' -v n="$1" \
    '$1 == "Q" && $2 == "internal" && $3 == n { $1 = $1; print; exit }' "$Q")
  echo "micro ${r:-Q internal $1 missing}"
}

# hrow TAG: h10's row TAG as "TAG median (min to max) unit n=N [word]".
# TAG CHEZ MEDIAN MIN MAX UNIT N NOTE; the budget word ends NOTE.
hrow() {
  r=
  [ -s "$H" ] && r=$(awk -F '\t' -v t="$1" '$1 == t {
      w = $8; sub(/.*: /, "", w)
      if (w != "over" && w != "near" && w != "under") w = ""
      printf "%s %s (%s to %s) %s n=%s%s\n", $1, $3, $4, $5, $6, $7, (w == "" ? "" : " " w)
      exit }' "$H")
  echo "h10 ${r:-$1 missing}"
}

summary() {
  echo "== m4-reference summary: copy from here =="
  echo "head $(cat "$OUT/head" 2>/dev/null || echo missing)"
  echo "out $OUT"
  d='' n=''
  for s in $ALL_STEPS; do
    if [ -e "$OUT/$s.done" ]; then d="$d $s"; else n="$n $s"; fi
  done
  echo "done:${d:- none}; not done:${n:- none} (the rows of a step not done are old, partial or missing)"
  echo "failed: $(cat "$OUT/failed" 2>/dev/null || echo none)"
  # The loads: the last start of each step, and the wait before it.
  if [ -s "$OUT/machine.txt" ]; then
    awk '$1 == "wait-quiet" { wq = $0; next }
      $1 == "step" && $3 == "start" { st[$2] = $0; w[$2] = wq; wq = ""; next }
      { wq = "" }
      END {
        n = split("setup s4 s2 micro h10 tc", o, " ")
        for (i = 1; i <= n; i++) {
          if (!(o[i] in st)) continue
          printf "load %s: start load %s", o[i], st[o[i]] ~ /load / ? substr(st[o[i]], index(st[o[i]], "load ") + 5) : "?"
          if (w[o[i]] != "") { x = w[o[i]]; sub(/^wait-quiet [^ ]* /, "", x); printf "; wait-quiet %s", x }
          printf "\n"
        } }' "$OUT/machine.txt"
  else
    echo "load missing (no machine.txt)"
  fi
  r=
  [ -s "$OUT/machine.txt" ] && r=$(grep '^trunk_obj ' "$OUT/machine.txt" | tail -n 1)
  echo "setup ${r:-trunk_obj missing}"
  K=$(cat "$OUT/setup/trunk-build-kind.txt" 2>/dev/null || echo "no from-empty build of this HEAD")
  if [ -s "$OUT/setup/trunk-build.time" ]; then
    echo "setup trunk-build from empty ($K): $(tv "$OUT/setup/trunk-build.time")"
  else
    echo "setup trunk-build from empty: missing ($K)"
  fi
  if [ -s "$OUT/setup/trunk-build-incr.time" ]; then
    echo "setup trunk-build last incremental (not a cost number): $(tv "$OUT/setup/trunk-build-incr.time")"
  fi
  r=
  [ -s "$OUT/logs/setup.log" ] && r=$(grep '^trunk-build: status' "$OUT/logs/setup.log" | tail -n 1)
  echo "setup ${r:-trunk-build: status missing}"
  T=$OUT/s4/timer.tsv
  row "$T" s4 "H load-rounds" '$1 == "H" && $2 == "load-rounds"'
  row "$T" s4 "E on" '$1 == "E" && $2 == "on"'
  # E: c effect_% noise_% reliable verdict role ...
  e='' ev=''
  [ -s "$T" ] && e=$(awk -F '\t' '$1 == "E" && $2 == "on" { print $3, $6; exit }' "$T")
  if [ -n "$e" ]; then
    ev=${e% *}
    case ${e#* } in below) ;; *) echo "s4 stop-and-ask (D267): E on verdict ${e#* } (E $ev %)" ;; esac
  fi
  row "$T" s4 "U all on" '$1 == "U" && $2 == "all" && $3 == "on"'
  u=
  [ -s "$T" ] && u=$(awk -F '\t' '$1 == "U" && $2 == "all" && $3 == "on" { print $NF; exit }' "$T")
  echo "s4 us-per-expiry all on ${u:-missing}"
  row "$T" s4 "U all nok" '$1 == "U" && $2 == "all" && $3 == "nok"'
  row "$T" s4 "W all" '$1 == "W" && $2 == "all"'
  v=
  [ -s "$OUT/logs/s4.log" ] &&
    v=$(grep -E 'stop-and-ask|note|leak|differs|warning' "$OUT/logs/s4.log" | head -n 20)
  if [ -n "$v" ]; then echo "$v" | sed 's/^/s4 stderr: /'; else echo "s4 stderr: none"; fi
  S=$OUT/s2/sandbox.tsv
  r=
  [ -s "$S" ] && r=$(awk -F '\t' '$1 == "RATIO" { $1 = $1; print }' "$S")
  if [ -n "$r" ]; then echo "$r" | sed 's/^/s2 /'; else echo "s2 RATIO missing"; fi
  row "$S" s2 GEOMEAN '$1 == "GEOMEAN"'
  Q=$OUT/micro/m4.tsv
  row "$Q" micro "H load-bench" '$1 == "H" && $2 == "load-bench"'
  for n in q4-A q4-B q4 ctrl-force-A ctrl-force-B abs-A abs-B whnf-B on-claim-A on-claim-B \
           q2 hooks copy collect-safe vhc-old dyn callback leak q5 \
           mask-mask mask-bracket mask-same mask-handler \
           event-bound ns-per-event-call ns-per-event-loop pct-at-rate-call \
           pct-at-rate-loop us-per-expiry runtime-vs-bare-call runtime-vs-bare-loop; do
    qrow "$n"
  done
  r=
  [ -s "$Q" ] && r=$(awk -F '\t' \
    '$1 == "S" && $2 == "internal" && $3 == "export" && $4 == "cold" { $1 = $1; print; exit }' "$Q")
  echo "micro ${r:-S internal export cold missing}"
  v=
  [ -s "$OUT/logs/micro.log" ] && v=$(grep '^m4-micro: ' "$OUT/logs/micro.log" | head -n 30)
  if [ -n "$v" ]; then echo "$v" | sed 's/^/micro stderr: /'; else echo "micro stderr: none"; fi
  # D267's two parts (D314 adds them and compares with 2%).
  b=
  [ -s "$Q" ] && b=$(awk -F '\t' '$1 == "Q" && $2 == "internal" && $3 == "event-bound" { print $4; exit }' "$Q")
  if [ -n "$ev" ] && [ -n "$b" ]; then
    echo "D267 parts: s4 E on $ev % + micro event-bound $b % = $(awk -v a="$ev" -v b="$b" 'BEGIN { printf "%.3f", a + b }') % (2% rule)"
  else
    echo "D267 parts: s4 E on ${ev:-missing} % + micro event-bound ${b:-missing} %"
  fi
  H=$OUT/h10.tsv
  for n in hello.vhc.wall hello.vhc.init conchello.vhc.wall conchello.vhc.init \
           heavy.vhc.wall heavy.vhc.init rtonly.wall rtonly.init \
           groupa.vhc.wall groupa.vhc.init hello.closure-conc-bound \
           conchello.closure-conc-bound; do
    hrow "h10.$n"
  done
  if [ -s "$H" ]; then
    for t in $(awk -F '\t' '$1 ~ /^h10\.[a-z]+\.vfasl[a-z-]*\.(wall|init)$/ { print $1 }' "$H"); do
      hrow "$t"
    done
    # The budget (D100): any start-up row over 0.5 s.
    awk -F '\t' '$8 ~ /budget 0\.5 s/ && $3 + 0 > 0.5 {
      printf "h10 stop-and-ask (budget): %s %s s > 0.5 s\n", $1, $3 }' "$H"
  fi
  L=$OUT/logs/tc.log
  r=
  [ -s "$L" ] && r=$(grep '^trunk-check: status' "$L" | tail -n 1)
  echo "tc ${r:-status missing}"
  P=$OUT/tc/programs.tsv
  if [ -f "$P" ]; then
    awk -F '\t' 'NF > 0 { n++; if ($NF == "ok") ok++ }
      END { printf "tc rows %d (253 expected) ok %d\n", n, ok }' "$P"
  else
    echo "tc rows missing"
  fi
  echo "tc $(tv "$OUT/tc/time.txt")"
  echo "== end of the summary =="
}

# finish: writes summary.txt and the tarball (rows, tables, logs, time
# files; no exes, builds or trunk-obj), and prints the summary.
finish() {
  summary > "$OUT/summary.txt" || warn "can't write $OUT/summary.txt"
  cat "$OUT/summary.txt"
  list=$(cd "$OUT" && {
    for f in summary.txt machine.txt head failed h10.tsv logs ./*.done; do [ -e "$f" ] && echo "$f"; done
    for d in setup s4 s2 micro h10 tc; do
      [ -d "$d" ] && find "$d" -maxdepth 1 -type f \
        \( -name '*.tsv' -o -name '*.md' -o -name '*.txt' -o -name '*.time' \)
    done
    for d in s4/count s2/stats micro/out; do [ -d "$d" ] && echo "$d"; done
  })
  # shellcheck disable=SC2086
  if (cd "$OUT" && tar -czf m4-reference.tgz.part $list && mv m4-reference.tgz.part m4-reference.tgz); then
    echo "== For T04, copy back $OUT/m4-reference.tgz."
  else
    warn "can't write $OUT/m4-reference.tgz"
    return 2
  fi
}

if [ -n "$SUMMARY" ]; then
  [ -d "$OUT" ] || die "no $OUT"
  finish || exit 2
  exit 0
fi

# ---- env ----

STUB=${M4_REF_STUB:-}
export SCHEME=${SCHEME:-$HOME/.local/share/chez/10.4.1/bin/scheme}
export BOOT_DIR=${BOOT_DIR:-$MAIN/build/boot}
export NOFIB_DIR=${NOFIB_DIR:-$MAIN/deps/nofib}
# TRUNK_OBJ: ours (OUT/trunk-obj, emptied for a from-empty build) or
# the user's (never emptied).
OWN_OBJ=$OUT/trunk-obj
if [ -n "${TRUNK_OBJ:-}" ] && [ "$TRUNK_OBJ" != "$OWN_OBJ" ]; then
  OBJ_KIND="TRUNK_OBJ set by the user, never emptied"
else
  TRUNK_OBJ=$OWN_OBJ
  OBJ_KIND="OUT/trunk-obj"
fi
export TRUNK_OBJ
export BENCH_CPU=${BENCH_CPU:-0}
B2=${S2_BUILD_CPUS:-0-3}
export BENCH_JOBS=${BENCH_JOBS:-4}
unset CABAL_DIR
for v in $(env | awk -F= '/^(S4_|S2_|M4_|H10_)[A-Za-z0-9_]*=/ { print $1 }'); do
  unset "$v"
done
export S2_BUILD_CPUS=$B2

bad=
need() { bad="${bad:+$bad; }$*"; }
[ -x "$SCHEME" ] || need "no Chez at $SCHEME"
[ -d "$BOOT_DIR/core" ] || need "no boot store at $BOOT_DIR (no core/)"
[ -d "$NOFIB_DIR" ] || need "no nofib checkout at $NOFIB_DIR"
case $TRUNK_OBJ in /*) ;; *) need "TRUNK_OBJ must be absolute: $TRUNK_OBJ" ;; esac
case $BENCH_CPU in ''|*[!0-9]*) need "BENCH_CPU must be a CPU number: $BENCH_CPU" ;; esac
[ -x /usr/bin/time ] || need "no /usr/bin/time"
case $TRUNK_OBJ/ in "$BOOT_DIR"/*) warn "TRUNK_OBJ is under BOOT_DIR: trunk-build writes in that store: $TRUNK_OBJ" ;; esac
for t in make cabal ghc cc taskset timeout tar awk realpath; do
  command -v "$t" > /dev/null || need "no $t"
done
if [ -n "$bad" ]; then
  if [ -n "$STUB" ]; then warn "$bad (stub: going on)"; else die "$bad"; fi
fi

HEAD_NOW=$(git -C "$ROOT" rev-parse HEAD) || die "git rev-parse failed"
git -C "$ROOT" diff --quiet HEAD || HEAD_NOW=$HEAD_NOW-dirty
M=$OUT/machine.txt

# ---- the steps ----

# old NAME: the old outputs of a step (under OUT). Setup keeps its
# own: run_setup knows which.
old() {
  case $1 in
    setup) ;;
    h10) echo "$OUT/h10 $OUT/h10.tsv" ;;
    *) echo "$OUT/$1" ;;
  esac
}

# cmd NAME: what a step runs (for --check and the log).
cmd() {
  case $1 in
    setup) echo "make bench-import GROUP=a NOFIB_DIR=$NOFIB_DIR && make build plugin &&" \
             "/usr/bin/time -v -o $OUT/setup/trunk-build[-incr].time make trunk-build" \
             "BOOT_DIR=$BOOT_DIR TRUNK_OBJ=$TRUNK_OBJ" ;;
    s4) echo "sh spikes/s4-timer/run.sh $SCHEME $OUT/s4" ;;
    s2) echo "sh spikes/s2-trunk/run.sh $SCHEME $OUT/s2" ;;
    micro) echo "sh spikes/m4-micro/run.sh $SCHEME $OUT/micro" ;;
    h10) echo "H10_GROUPA=$ROOT/bench/a/rewrite sh spikes/h10-startup/run.sh" \
           "$SCHEME $OUT/h10 > $OUT/h10.tsv" ;;
    tc) echo "rm -f build/trunk-check/programs.tsv; /usr/bin/time -v -o $OUT/tc/time.txt" \
          "make trunk-check BOOT_DIR=$BOOT_DIR TRUNK_OBJ=$TRUNK_OBJ;" \
          "cp build/trunk-check/programs.tsv $OUT/tc/" ;;
  esac
}

# todo FORGET: the steps to run, in order. FORGET non-empty: the done
# files are forgotten. Setup comes first whenever some step runs.
todo() {
  td=''
  for s in $ALL_STEPS; do
    [ "$s" != setup ] || continue
    case " $STEPS " in *" $s "*) ;; *) continue ;; esac
    [ -z "$1" ] && [ -e "$OUT/$s.done" ] && continue
    td="$td $s"
  done
  case " $STEPS " in *" setup "*) td="setup$td" ;; *) [ -z "$td" ] || td="setup$td" ;; esac
  echo "$td"
}

if [ -n "$CHECK" ]; then
  echo "== check (writes nothing)"
  echo "root $ROOT"
  echo "main $MAIN"
  echo "out $OUT"
  echo "head $HEAD_NOW"
  forget=$FRESH
  if [ -e "$OUT/head" ] && [ "$(cat "$OUT/head")" != "$HEAD_NOW" ]; then
    echo "head changed ($(cat "$OUT/head")): the done files and $OUT/setup would be forgotten"
    forget=1
  fi
  echo "scheme $SCHEME"
  echo "boot_dir $BOOT_DIR"
  echo "nofib_dir $NOFIB_DIR"
  echo "trunk_obj $TRUNK_OBJ ($OBJ_KIND)"
  echo "pins BENCH_CPU=$BENCH_CPU S2_BUILD_CPUS=$S2_BUILD_CPUS BENCH_JOBS=$BENCH_JOBS"
  echo "stub ${STUB:-0}"
  todo=$(todo "$forget")
  for s in $todo; do
    case $s in s4|s2|micro|h10) echo "step $s: wait for load < 1 (up to 20 min)" ;; esac
    if [ "$s" = setup ]; then
      if [ "$OBJ_KIND" = OUT/trunk-obj ] && { [ -n "$forget" ] || [ ! -s "$OUT/setup/trunk-build.time" ]; }; then
        echo "step setup: removes $TRUNK_OBJ (a build from empty)"
      else
        echo "step setup: trunk-build is incremental (not a cost number)"
      fi
    else
      echo "step $s: removes $(old "$s")"
    fi
    echo "step $s: runs $(cmd "$s")"
  done
  for s in $STEPS; do
    case " $todo " in *" $s "*) ;; *) echo "step $s: done, would skip" ;; esac
  done
  exit 0
fi

mkdir -p "$OUT/logs" || die "can't make $OUT"
rm -f "$OUT/failed"
forget=$FRESH
if [ -e "$OUT/head" ] && [ "$(cat "$OUT/head")" != "$HEAD_NOW" ]; then
  echo "m4-reference: HEAD changed ($(cat "$OUT/head") -> $HEAD_NOW): forgetting the done steps" >&2
  forget=1
fi
# Forget: the done files and setup's numbers (the next trunk-build
# is from empty again).
[ -z "$forget" ] || rm -rf "$OUT"/*.done "$OUT/setup"
echo "$HEAD_NOW" > "$OUT/head"
ver() { command -v "$1" > /dev/null && "$1" --version 2>&1 | head -n 1 || echo missing; }
{
  echo "date $(date -Is)"
  echo "host $(uname -n) $(uname -r)"
  echo "git $(git -C "$ROOT" describe --always --dirty) $(git -C "$ROOT" rev-parse --abbrev-ref HEAD)"
  echo "scheme $SCHEME"
  echo "boot_dir $BOOT_DIR"
  echo "nofib_dir $NOFIB_DIR"
  echo "trunk_obj $TRUNK_OBJ ($OBJ_KIND)"
  echo "pins BENCH_CPU=$BENCH_CPU S2_BUILD_CPUS=$S2_BUILD_CPUS BENCH_JOBS=$BENCH_JOBS"
  echo "ghc $(ver ghc)"
  echo "cc $(ver cc)"
  echo "steps $STEPS"
  echo "stub ${STUB:-0}"
} >> "$M"
git -C "$ROOT" diff --quiet HEAD || warn "the checkout has changes (git row says -dirty)"

# step NAME CMD...: unless NAME is done, removes its old outputs and
# runs CMD in ROOT, its output in the log.
step() {
  name=$1; shift
  if [ -e "$OUT/$name.done" ]; then echo "== $name: done before, skipped"; return 0; fi
  for o in $(old "$name"); do
    case $o in "$OUT"/?*) rm -rf "$o" || die "can't remove $o" ;;
      *) die "bug: $o is not under OUT" ;; esac
  done
  load=$(cut -d' ' -f1 /proc/loadavg)
  echo "step $name start $(date -Is) load $load" >> "$M"
  case $load in 0.*) ;; *) warn "load is $load before $name" ;; esac
  echo "== $name: $(date +%T), log in $OUT/logs/$name.log"
  if (cd "$ROOT" && "$@") > "$OUT/logs/$name.log" 2>&1; then
    echo "step $name end $(date -Is) ok load $(cut -d' ' -f1 /proc/loadavg)" >> "$M"
    touch "$OUT/$name.done"
  else
    st=$?
    echo "step $name end $(date -Is) exit $st load $(cut -d' ' -f1 /proc/loadavg)" >> "$M"
    echo "== $name: FAILED (exit $st); tail of the log:" >&2
    tail -n 20 "$OUT/logs/$name.log" >&2
    echo "$name exit $st (log $OUT/logs/$name.log)" > "$OUT/failed"
    finish
    echo "== $name FAILED (exit $st). $OUT is kept; a rerun skips the done steps." >&2
    exit "$st"
  fi
}

# wait_quiet: up to 20 min, until the 1-minute load is under 1. Logs
# it in machine.txt. The stub does not wait.
wait_quiet() {
  wq=0
  while [ -z "$STUB" ]; do
    load=$(cut -d' ' -f1 /proc/loadavg)
    case $load in 0.*) break ;; esac
    [ "$wq" -lt 1200 ] || break
    echo "== load $load: waiting for a quiet machine ($wq s so far)"
    sleep 30
    wq=$((wq + 30))
  done
  echo "wait-quiet $(date -Is) load $(cut -d' ' -f1 /proc/loadavg) waited $wq s${STUB:+ (stub)}" >> "$M"
}

# The stubs: a few rows in the real formats, no make, no spike.
stub_time() {
  printf '\tCommand being timed: "make %s"\n' "$1"
  printf '\tUser time (seconds): 1000.50\n\tSystem time (seconds): 20.25\n'
  printf '\tPercent of CPU this job got: 340%%\n'
  printf '\tElapsed (wall clock) time (h:mm:ss or m:ss): 1:05:02.10\n'
  printf '\tMaximum resident set size (kbytes): 2569012\n'
}
stub() {
  echo "stub $1"
  env | grep -E '^(CABAL_DIR|S4_|S2_|M4_|H10_|LC_ALL=|LANG=)' | sed 's/^/stub env: /'
  [ "$STUB" != "fail-$1" ] || { echo "stub $1: failing on purpose" >&2; return 1; }
  case $1 in
    setup) ;;
    s4)
      mkdir -p "$OUT/s4" && {
        printf 'H\tmode-timer\tshipped\n'
        printf 'H\tload-rounds\t0.04\twaited 0 s\n'
        printf 'E\ton\t0.512\t1.204\treliable\tnear\tdecides\t0.101\tn/a\tn/a\t2.310\n'
        printf 'E\tnok\t0.400\t1.100\treliable\tnear\tinfo\t0.100\tn/a\tn/a\t2.000\n'
        printf 'U\tall\tnok\t0.300\t0.100\t0.500\t19000\t15.8\n'
        printf 'U\tall\ton\t0.400\t0.200\t0.600\t19500\t20.5\n'
        printf 'W\tall\t0.100\t-0.100\t0.300\tn/a\tn/a\tn/a\n'
      } > "$OUT/s4/timer.tsv" ;;
    s2)
      mkdir -p "$OUT/s2" && {
        printf 'H\tscript\tspikes/s2-trunk/run.sh\n'
        for p in anna infer prolog rewrite veritas; do printf 'RATIO\t%s\t5.000\n' "$p"; done
        printf 'GEOMEAN\t5.000\n'
      } > "$OUT/s2/sandbox.tsv" ;;
    micro)
      mkdir -p "$OUT/micro" && {
        printf 'H\tscript\tspikes/m4-micro/run.sh\n'
        printf 'H\tload-bench\t0.03\twaited 0 s\n'
        for n in ctrl-force-A ctrl-force-B whnf-B on-claim-A on-claim-B hooks collect-safe \
                 vhc-old dyn mask-mask mask-bracket mask-same mask-handler \
                 ns-per-event-call ns-per-event-loop pct-at-rate-call pct-at-rate-loop \
                 us-per-expiry runtime-vs-bare-call runtime-vs-bare-loop; do
          printf 'Q\tinternal\t%s\t1.0000\t0.9000\t1.1000\t0.8000\t1.2000\t1.0000\tpaired\t-\n' "$n"
        done
        printf 'Q\tinternal\tq4-A\t0.1000\t0.0500\t0.1500\t0.0200\t0.1800\t1.0100\tpaired:ctrl=0.0500\twithin\n'
        printf 'Q\tinternal\tq4-B\t0.1000\t0.0500\t0.1500\t0.0200\t0.1800\t1.0100\tpaired:ctrl=0.0500\twithin\n'
        printf 'Q\tinternal\tq4\t0.1000\t0.0500\t0.1500\t0.0200\t0.1800\t1.0100\tpaired:A\twithin\n'
        printf 'Q\tinternal\tabs-A\t7.0000\t6.9000\t7.1000\t6.8000\t7.2000\t0.8974\tabs\twithin\n'
        printf 'Q\tinternal\tabs-B\t8.0000\t7.9000\t8.1000\t7.8000\t8.2000\t1.0256\tabs\tabove\n'
        printf 'Q\tinternal\tq2\t6.0000\t5.5000\t6.5000\t5.2000\t6.8000\t1.5000\tpaired\tunder\n'
        printf 'Q\tinternal\tcopy\t0.5000\t0.2000\t0.8000\t0.1000\t0.9000\t-\tpaired\tsame\n'
        printf 'Q\tinternal\tcallback\t1300.0000\t1290.0000\t1310.0000\t1285.0000\t1315.0000\t1.0156\tabs\t-\n'
        printf 'Q\tinternal\tleak\t1024\t-\t-\t-\t-\t-\tbytes\tok\n'
        printf 'Q\tinternal\tq5\t1.2000\t1.1000\t1.3000\t1.0500\t1.3500\t1.2000\tabs\tover\n'
        printf 'Q\tinternal\tevent-bound\t0.1300\t-\t-\t0.1100\t0.1300\t-\tmax-hi\tagrees\n'
        printf 'S\tinternal\texport\tcold\t-\t0.300\t0.250\t0.400\n'
      } > "$OUT/micro/m4.tsv" && cat "$OUT/micro/m4.tsv" &&
      echo "m4-micro: stop-and-ask (row 5): q2 6.0000 ns, ratio 1.5000 (under 10 ns and 2x)" >&2 &&
      echo "m4-micro: note (Q5): export cold 1.2000 ms > 1 ms" >&2 ;;
    h10)
      mkdir -p "$OUT/h10" && {
        printf 'H\tstore-kind\tvfasl\n'
        for n in hello.vhc conchello.vhc; do
          printf 'h10.%s.wall\t10.4.1\t0.3000\t0.2900\t0.3100\ts\t20\twall; budget 0.5 s (D100), near 0.25 s: near\n' "$n"
          printf 'h10.%s.init\t10.4.1\t0.280\t0.270\t0.290\ts\t20\tINIT; budget 0.5 s (D100), near 0.25 s: near\n' "$n"
        done
        printf 'h10.heavy.vhc.wall\t10.4.1\t0.3000\t0.2900\t0.3100\ts\t20\twall; budget 0.5 s (D100), near 0.25 s: near\n'
        printf 'h10.groupa.vhc.wall\t10.4.1\t6.7361\t6.6907\t6.7762\ts\t5\tgroup A program, norm mode; the whole run, not the start-up\n'
        printf 'h10.groupa.vhc.init\t10.4.1\t0.255\t0.254\t0.258\ts\t5\tINIT; budget 0.5 s (D100), near 0.25 s: near\n'
        printf 'h10.heavy.vhc.init\t10.4.1\t0.520\t0.510\t0.530\ts\t20\tINIT; budget 0.5 s (D100), near 0.25 s: over\n'
        printf 'h10.hello.vfasl.wall\t10.4.1\t0.2000\t0.1900\t0.2100\ts\t20\twall; budget 0.5 s (D100), near 0.25 s: under\n'
        printf 'h10.rtonly.wall\t10.4.1\t0.0400\t0.0390\t0.0410\ts\t20\truntime objects only\n'
        printf 'h10.rtonly.init\t10.4.1\t0.035\t0.034\t0.036\ts\t20\truntime objects only\n'
        printf 'h10.hello.closure-conc-bound\t10.4.1\t0\t0\t0\tcount\t1\tGHC.Internal.Conc.Bound\n'
        printf 'h10.conchello.closure-conc-bound\t10.4.1\t1\t1\t1\tcount\t1\tGHC.Internal.Conc.Bound\n'
      } > "$OUT/h10.tsv" ;;
    tc)
      mkdir -p "$OUT/tc" && stub_time trunk-check > "$OUT/tc/time.txt" &&
      awk 'BEGIN { for (i = 1; i <= 253; i++) printf "p%d\tO1\t1\t2\t3\t4\t5\tok\n", i }' \
        > "$OUT/tc/programs.tsv" &&
      echo "253 of 253 ok." && echo "trunk-check: status 0" ;;
  esac
}

# trunk_build: make trunk-build, timed. From empty (TRUNK_OBJ
# missing or empty) into setup/trunk-build.time, else into
# trunk-build-incr.time. Our TRUNK_OBJ with no from-empty time yet is
# emptied first. The time file is kept only when the build passes.
trunk_build() {
  if [ "$OBJ_KIND" = OUT/trunk-obj ] && [ ! -s "$OUT/setup/trunk-build.time" ]; then
    case $TRUNK_OBJ in "$OUT"/?*) rm -rf "$TRUNK_OBJ" || return 2 ;; *) return 2 ;; esac
  fi
  if [ -z "$(ls -A "$TRUNK_OBJ" 2>/dev/null)" ]; then
    tb=trunk-build kind=$OBJ_KIND
  else
    tb=trunk-build-incr kind=
  fi
  if [ -n "$STUB" ]; then
    stub_trunk_build "$OUT/setup/$tb.time.part" || return
  else
    /usr/bin/time -v -o "$OUT/setup/$tb.time.part" \
      make trunk-build BOOT_DIR="$BOOT_DIR" TRUNK_OBJ="$TRUNK_OBJ" || return
  fi
  mv "$OUT/setup/$tb.time.part" "$OUT/setup/$tb.time" || return 2
  [ -z "$kind" ] || echo "$kind" > "$OUT/setup/trunk-build-kind.txt"
}

# stub_trunk_build TIMEFILE: an object in our TRUNK_OBJ only.
stub_trunk_build() {
  stub_time trunk-build > "$1"
  if [ "$OBJ_KIND" = OUT/trunk-obj ]; then mkdir -p "$TRUNK_OBJ" && touch "$TRUNK_OBJ/stub"; fi
  echo "trunk-build: status 0"
}

run_setup() {
  mkdir -p "$OUT/setup" || return 2
  if [ -n "$STUB" ]; then
    stub setup && trunk_build
    return
  fi
  make bench-import GROUP=a NOFIB_DIR="$NOFIB_DIR" &&
  make build plugin &&
  trunk_build
}

run_spike() {
  [ -z "$STUB" ] || { stub "$1"; return; }
  sh "spikes/$2/run.sh" "$SCHEME" "$OUT/$1"
}

run_h10() {
  [ -z "$STUB" ] || { stub h10; return; }
  H10_GROUPA=$ROOT/bench/a/rewrite sh spikes/h10-startup/run.sh "$SCHEME" "$OUT/h10" \
    > "$OUT/h10.tsv"
}

run_tc() {
  [ -z "$STUB" ] || { stub tc; return; }
  mkdir -p "$OUT/tc" || return 2
  rm -f build/trunk-check/programs.tsv
  rc=0
  /usr/bin/time -v -o "$OUT/tc/time.txt" \
    make trunk-check BOOT_DIR="$BOOT_DIR" TRUNK_OBJ="$TRUNK_OBJ" || rc=$?
  if [ -f build/trunk-check/programs.tsv ]; then
    cp build/trunk-check/programs.tsv "$OUT/tc/" || rc=2
  fi
  return $rc
}

TODO=$(todo "")
rm -f "$OUT/setup.done"
for s in $TODO; do
  case $s in s4|s2|micro|h10) wait_quiet ;; esac
  case $s in
    setup) step setup run_setup ;;
    s4)    step s4 run_spike s4 s4-timer ;;
    s2)    step s2 run_spike s2 s2-trunk ;;
    micro) step micro run_spike micro m4-micro ;;
    h10)   step h10 run_h10 ;;
    tc)    step tc run_tc ;;
  esac
done

finish || exit 2
echo "== all done: $(date +%T)."
