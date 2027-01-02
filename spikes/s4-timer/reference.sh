#!/bin/sh
# M4/S01 (99d9182); for M4/S07 use spikes/m4-reference.sh (T03).
# Spike S4: the human's reference run (D267), from spikes/s07-reference.sh.
# Run it on a quiet machine from a checkout of m4/s01-sched (a
# worktree is fine). Not in the build, not in ci.
#
# Usage: reference.sh [--fresh] OUT [STEP...]
#   OUT   absolute dir outside the repo. Each step writes in its own
#         subdir and leaves OUT/<step>.done when it passes; a rerun
#         skips the done steps (setup always runs: it is quick when
#         nothing changed, and it rebuilds stale trunk objects).
#         Before a step runs, its old outputs in OUT are removed (the
#         spike wants a fresh R), so a failed or old run is no problem.
#         OUT/head has the git HEAD (and -dirty) of the last run; if it
#         differs, all the .done files are removed first, so results
#         of different commits never mix.
#         Steps run in the fixed order, whatever order STEPS has.
#   --fresh  forget the done steps: run them all again from scratch
#   STEP  setup micro timer (default: all, in this order)
#     setup  bench-import GROUP=a, make build plugin, make trunk-build
#     micro  spikes/s4-timer/run.sh --micro   OUT/micro  (seconds)
#     timer  spikes/s4-timer/run.sh           OUT/timer  (~2.5 h: 5
#            programs, 5 configs, 1 warm-up and 10 rounds, slow mode;
#            plus up to 20 min of waiting for the load, here and in
#            run.sh before its rounds)
#   Before timer, it waits up to 20 min (polling every 30 s) for the
#   1-minute load to go under 1, then goes on anyway and logs it.
# Env (all optional; defaults work from a worktree of the main checkout):
#   SCHEME         default ~/.local/share/chez/10.4.1/bin/scheme
#   BOOT_DIR       default <main checkout>/build/boot
#   NOFIB_DIR      default <main checkout>/deps/nofib
#   TRUNK_OBJ      default <this checkout>/build/trunk-obj in a worktree
#                  (a worktree passes its own TRUNK_OBJ, as the Makefile
#                  says), $BOOT_DIR/obj in the main checkout (the
#                  Makefile's default). Setup and the steps use the same one.
#   BENCH_CPU      default 0
#   S2_BUILD_CPUS  default 0-3
#   BENCH_JOBS     default 4
# Logs in OUT/logs/<step>.log; OUT/machine.txt has the git HEAD and
# the load before each step. Keep the machine idle while it runs.
# When it's done, copy OUT/timer/timer.tsv and table.md into the
# worktree (untracked) for T01b.
set -u

die() { echo "s4-reference: $*" >&2; exit 2; }

FRESH=
[ "${1:-}" = --fresh ] && { FRESH=1; shift; }
[ $# -ge 1 ] || die "usage: reference.sh [--fresh] OUT [STEP...]"
OUT=$1; shift
case $OUT in /*) ;; *) die "OUT must be absolute: $OUT" ;; esac
OUT=$(realpath -m "$OUT") || die "realpath failed for $OUT"
STEPS=${*:-setup micro timer}
for s in $STEPS; do
  case $s in setup|micro|timer) ;; *) die "unknown step $s (setup micro timer)" ;; esac
done

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(git -C "$HERE" rev-parse --show-toplevel) || die "not in a git checkout"
MAIN=$(dirname "$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir)")
case $OUT/ in "$ROOT"/*|"$MAIN"/*) die "OUT must be outside the repo: $OUT" ;; esac

export SCHEME=${SCHEME:-$HOME/.local/share/chez/10.4.1/bin/scheme}
export BOOT_DIR=${BOOT_DIR:-$MAIN/build/boot}
export NOFIB_DIR=${NOFIB_DIR:-$MAIN/deps/nofib}
if [ "$ROOT" = "$MAIN" ]; then
  export TRUNK_OBJ=${TRUNK_OBJ:-$BOOT_DIR/obj}
else
  export TRUNK_OBJ=${TRUNK_OBJ:-$ROOT/build/trunk-obj}
fi
export BENCH_CPU=${BENCH_CPU:-0}
export S2_BUILD_CPUS=${S2_BUILD_CPUS:-0-3}
export BENCH_JOBS=${BENCH_JOBS:-4}
unset CABAL_DIR S4_PROGS S4_TICKS S4_CHECK_DIV S4_LOAD_WAIT S4_TEST_NOHOOK S4_TEST_NOARM
unset S4_TIMER S4_COUNT_OUT S4_NOARM

[ -x "$SCHEME" ] || die "no Chez at $SCHEME"
[ -d "$BOOT_DIR/core" ] || die "no boot store at $BOOT_DIR (no core/)"
[ -d "$NOFIB_DIR" ] || die "no nofib checkout at $NOFIB_DIR"

mkdir -p "$OUT/logs" || die "can't make $OUT"
[ -n "$FRESH" ] && rm -f "$OUT"/*.done
HEAD_NOW=$(git -C "$ROOT" rev-parse HEAD)
git -C "$ROOT" diff --quiet HEAD || HEAD_NOW=$HEAD_NOW-dirty
if [ -e "$OUT/head" ] && [ "$(cat "$OUT/head")" != "$HEAD_NOW" ]; then
  echo "s4-reference: HEAD changed ($(cat "$OUT/head") -> $HEAD_NOW): forgetting the done steps" >&2
  rm -f "$OUT"/*.done
fi
echo "$HEAD_NOW" > "$OUT/head"
M=$OUT/machine.txt
{
  echo "date $(date -Is)"
  echo "host $(uname -n) $(uname -r)"
  echo "git $(git -C "$ROOT" describe --always --dirty) $(git -C "$ROOT" rev-parse --abbrev-ref HEAD)"
  echo "scheme $SCHEME"
  echo "boot_dir $BOOT_DIR"
  echo "nofib_dir $NOFIB_DIR"
  echo "trunk_obj $TRUNK_OBJ"
  echo "pins BENCH_CPU=$BENCH_CPU S2_BUILD_CPUS=$S2_BUILD_CPUS BENCH_JOBS=$BENCH_JOBS"
  echo "steps $STEPS"
} >> "$M"
git -C "$ROOT" diff --quiet HEAD || echo "s4-reference: warning: the checkout has changes (git row says -dirty)" >&2

# step NAME 'OLD...' CMD...: unless NAME is done, removes the old
# outputs OLD (paths under OUT) and runs CMD, its output in the log.
step() {
  name=$1 old=$2; shift 2
  if [ -e "$OUT/$name.done" ]; then echo "== $name: done before, skipped"; return 0; fi
  for o in $old; do
    case $o in "$OUT"/?*) rm -rf "$o" || die "can't remove $o" ;;
      *) die "bug: $o is not under OUT" ;; esac
  done
  load=$(cut -d' ' -f1 /proc/loadavg)
  echo "step $name start $(date -Is) load $load" >> "$M"
  case $load in 0.*) ;; *) echo "s4-reference: warning: load is $load before $name" >&2 ;; esac
  echo "== $name: $(date +%T), log in $OUT/logs/$name.log"
  if (cd "$ROOT" && "$@") > "$OUT/logs/$name.log" 2>&1; then
    echo "step $name end $(date -Is) ok" >> "$M"
    touch "$OUT/$name.done"
  else
    st=$?
    echo "step $name end $(date -Is) exit $st" >> "$M"
    echo "== $name: FAILED (exit $st); tail of the log:" >&2
    tail -n 20 "$OUT/logs/$name.log" >&2
    exit "$st"
  fi
}

run_setup() {
  make bench-import GROUP=a NOFIB_DIR="$NOFIB_DIR" &&
  make build plugin &&
  make trunk-build BOOT_DIR="$BOOT_DIR" TRUNK_OBJ="$TRUNK_OBJ"
}

# wait_quiet: up to 20 min, until the 1-minute load is under 1. Logs
# it in machine.txt.
wait_quiet() {
  wq=0
  while :; do
    load=$(cut -d' ' -f1 /proc/loadavg)
    case $load in 0.*) break ;; esac
    [ "$wq" -lt 1200 ] || break
    echo "== load $load: waiting for a quiet machine ($wq s so far)"
    sleep 30
    wq=$((wq + 30))
  done
  echo "wait-quiet $(date -Is) load $load waited $wq s" >> "$M"
}

rm -f "$OUT/setup.done"
for s in setup micro timer; do
  case " $STEPS " in *" $s "*) ;; *) continue ;; esac
  case $s in
    setup) step setup "" run_setup ;;
    micro) step micro "$OUT/micro" sh spikes/s4-timer/run.sh --micro "$SCHEME" "$OUT/micro" ;;
    timer)
      [ -e "$OUT/timer.done" ] || wait_quiet
      step timer "$OUT/timer" sh spikes/s4-timer/run.sh "$SCHEME" "$OUT/timer" ;;
  esac
done
echo "== all done: $(date +%T)."
case " $STEPS " in
  *" timer "*) echo "== Copy $OUT/timer/timer.tsv and table.md into the worktree for T01b." ;;
esac
