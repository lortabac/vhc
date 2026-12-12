#!/bin/sh
# S07.T09: the reference runs of the S07 spikes in one go. Run it on
# the reference machine from a checkout of m3/s07-spikes (a worktree
# is fine). Not in the build, not in ci.
#
# Usage: s07-reference.sh [--fresh] OUT [STEP...]
#   OUT   absolute dir outside the repo. Each step writes in its own
#         subdir and leaves OUT/<step>.done when it passes; a rerun
#         skips the done steps (setup always runs: it is quick when
#         nothing changed, and it rebuilds stale trunk objects).
#         Before a step runs, its old outputs in OUT are removed (the
#         spikes want a fresh R), so a failed or old run is no problem.
#         Rerunning s2 marks prof as not done; it reruns when prof is
#         in STEPS (it is by default).
#         OUT/head has the git HEAD (and -dirty) of the last run; if it
#         differs, all the .done files are removed first, so results
#         of different commits never mix.
#         Steps run in the fixed order, whatever order STEPS has.
#   --fresh  forget the done steps: run them all again from scratch
#   STEP  setup s2 prof h10 var (default: all, in this order)
#     setup  bench-import GROUP=a, make build plugin, make trunk-build
#     s2     spikes/s2-trunk/run.sh          OUT/s2   (~20 min)
#     prof   spikes/s2-trunk/profile.sh      OUT/s2   (~5 min, needs s2)
#     h10    spikes/h10-startup/run.sh       OUT/h10  (~3 min)
#     var    spikes/s2-trunk/variants.sh l3  OUT/var  (~35 min)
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
# When it's done, copy OUT into the worktree (untracked) for T09.
set -u

die() { echo "s07-reference: $*" >&2; exit 2; }

FRESH=
[ "${1:-}" = --fresh ] && { FRESH=1; shift; }
[ $# -ge 1 ] || die "usage: s07-reference.sh [--fresh] OUT [STEP...]"
OUT=$1; shift
case $OUT in /*) ;; *) die "OUT must be absolute: $OUT" ;; esac
OUT=$(realpath -m "$OUT") || die "realpath failed for $OUT"
STEPS=${*:-setup s2 prof h10 var}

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
unset CABAL_DIR S2_ROOT S2_PROGS S2_GEN_PROFILE H10_GROUPA S2_TEST_L3_ROOT S2_ROOT_FORCE

[ -x "$SCHEME" ] || die "no Chez at $SCHEME"
[ -d "$BOOT_DIR/core" ] || die "no boot store at $BOOT_DIR (no core/)"
[ -d "$NOFIB_DIR" ] || die "no nofib checkout at $NOFIB_DIR"

mkdir -p "$OUT/logs" || die "can't make $OUT"
[ -n "$FRESH" ] && rm -f "$OUT"/*.done
HEAD_NOW=$(git -C "$ROOT" rev-parse HEAD)
git -C "$ROOT" diff --quiet HEAD || HEAD_NOW=$HEAD_NOW-dirty
if [ -e "$OUT/head" ] && [ "$(cat "$OUT/head")" != "$HEAD_NOW" ]; then
  echo "s07-reference: HEAD changed ($(cat "$OUT/head") -> $HEAD_NOW): forgetting the done steps" >&2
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
  echo "trunk_obj $TRUNK_OBJ"
  echo "pins BENCH_CPU=$BENCH_CPU S2_BUILD_CPUS=$S2_BUILD_CPUS BENCH_JOBS=$BENCH_JOBS"
} >> "$M"
git -C "$ROOT" diff --quiet HEAD || echo "s07-reference: warning: the checkout has changes (git row says -dirty)" >&2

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
  case $load in 0.*) ;; *) echo "s07-reference: warning: load is $load before $name" >&2 ;; esac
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

run_h10() {
  H10_GROUPA=$ROOT/bench/a/rewrite sh spikes/h10-startup/run.sh "$SCHEME" "$OUT/h10" \
    > "$OUT/h10.tsv"
}

rm -f "$OUT/setup.done"
for s in $STEPS; do
  case $s in setup|s2|prof|h10|var) ;; *) die "unknown step $s (setup s2 prof h10 var)" ;; esac
done
for s in setup s2 prof h10 var; do
  case " $STEPS " in *" $s "*) ;; *) continue ;; esac
  case $s in
    setup) step setup "" run_setup ;;
    s2)    step s2 "$OUT/s2 $OUT/prof.done" sh spikes/s2-trunk/run.sh "$SCHEME" "$OUT/s2" ;;
    prof)
      [ -e "$OUT/s2.done" ] || die "prof needs the s2 step first (same R)"
      P=$OUT/s2
      step prof "$P/prof-out $P/prof-build $P/prof $P/root $P/profile.tsv" \
        sh spikes/s2-trunk/profile.sh "$SCHEME" "$P" ;;
    h10)   step h10 "$OUT/h10 $OUT/h10.tsv" run_h10 ;;
    var)   step var "$OUT/var" sh spikes/s2-trunk/variants.sh "$SCHEME" "$OUT/var" l3 ;;
    *)     die "unknown step $s (setup s2 prof h10 var)" ;;
  esac
done
echo "== all done: $(date +%T). Copy $OUT into the worktree for T09."
