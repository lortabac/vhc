#!/bin/sh
# S07.T09: the reference runs of the S07 spikes in one go. Run it on
# the reference machine from a checkout of m3/s07-spikes (a worktree
# is fine). Not in the build, not in ci.
#
# Usage: s07-reference.sh OUT [STEP...]
#   OUT   absolute dir outside the repo. Each step writes in its own
#         subdir and leaves OUT/<step>.done when it passes; a rerun
#         skips the done steps. A step that failed must have its dir
#         removed first (the spikes want a fresh R).
#   STEP  setup s2 prof h10 var (default: all, in this order)
#     setup  bench-import GROUP=a, make build plugin, make trunk-build
#     s2     spikes/s2-trunk/run.sh          OUT/s2   (~20 min)
#     prof   spikes/s2-trunk/profile.sh      OUT/s2   (~10 min, needs s2)
#     h10    spikes/h10-startup/run.sh       OUT/h10  (~10 min)
#     var    spikes/s2-trunk/variants.sh l3  OUT/var  (~35 min)
# Env (all optional; defaults work from a worktree of the main checkout):
#   SCHEME         default ~/.local/share/chez/10.4.1/bin/scheme
#   BOOT_DIR       default <main checkout>/build/boot
#   NOFIB_DIR      default <main checkout>/deps/nofib
#   TRUNK_OBJ      default <this checkout>/build/trunk-obj
#   BENCH_CPU      default 0
#   S2_BUILD_CPUS  default 0-3
#   BENCH_JOBS     default 4
# Logs in OUT/logs/<step>.log; OUT/machine.txt has the git HEAD and
# the load before each step. Keep the machine idle while it runs.
# When it's done, copy OUT into the worktree (untracked) for T09.
set -u

die() { echo "s07-reference: $*" >&2; exit 2; }

[ $# -ge 1 ] || die "usage: s07-reference.sh OUT [STEP...]"
OUT=$1; shift
case $OUT in /*) ;; *) die "OUT must be absolute: $OUT" ;; esac
STEPS=${*:-setup s2 prof h10 var}

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(git -C "$HERE" rev-parse --show-toplevel) || die "not in a git checkout"
MAIN=$(dirname "$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir)")
case $OUT/ in "$ROOT"/*|"$MAIN"/*) die "OUT must be outside the repo: $OUT" ;; esac

export SCHEME=${SCHEME:-$HOME/.local/share/chez/10.4.1/bin/scheme}
export BOOT_DIR=${BOOT_DIR:-$MAIN/build/boot}
export NOFIB_DIR=${NOFIB_DIR:-$MAIN/deps/nofib}
export TRUNK_OBJ=${TRUNK_OBJ:-$ROOT/build/trunk-obj}
export BENCH_CPU=${BENCH_CPU:-0}
export S2_BUILD_CPUS=${S2_BUILD_CPUS:-0-3}
export BENCH_JOBS=${BENCH_JOBS:-4}
unset CABAL_DIR

[ -x "$SCHEME" ] || die "no Chez at $SCHEME"
[ -d "$BOOT_DIR/core" ] || die "no boot store at $BOOT_DIR (no core/)"
[ -d "$NOFIB_DIR" ] || die "no nofib checkout at $NOFIB_DIR"

mkdir -p "$OUT/logs" || die "can't make $OUT"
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

# step NAME DIR CMD...: runs CMD with its output in the log, unless
# NAME is done. DIR (or -) must not exist yet.
step() {
  name=$1 dir=$2; shift 2
  if [ -e "$OUT/$name.done" ]; then echo "== $name: done before, skipped"; return 0; fi
  if [ "$dir" != - ] && [ -e "$dir" ]; then
    die "$name: $dir is left from a failed run; remove it and rerun"
  fi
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

for s in $STEPS; do
  case $s in
    setup) step setup - run_setup ;;
    s2)    step s2 "$OUT/s2" sh spikes/s2-trunk/run.sh "$SCHEME" "$OUT/s2" ;;
    prof)
      [ -e "$OUT/s2.done" ] || die "prof needs the s2 step first (same R)"
      [ -e "$OUT/s2/prof" ] && [ ! -e "$OUT/prof.done" ] &&
        die "prof: $OUT/s2/prof*, root are left from a failed run; remove them and rerun"
      step prof - sh spikes/s2-trunk/profile.sh "$SCHEME" "$OUT/s2" ;;
    h10)   step h10 "$OUT/h10" run_h10 ;;
    var)   step var "$OUT/var" sh spikes/s2-trunk/variants.sh "$SCHEME" "$OUT/var" l3 ;;
    *)     die "unknown step $s (setup s2 prof h10 var)" ;;
  esac
done
echo "== all done: $(date +%T). Copy $OUT into the worktree for T09."
