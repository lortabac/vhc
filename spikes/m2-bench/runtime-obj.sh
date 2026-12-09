#!/bin/sh
# Builds (vhc runtime) at Chez optimize-level LEVEL into the object
# root OUT, outside the repo. Uses tools/build.ss, tools/rts-config.sh
# and tools/rts-platform.sh as make build does, but never writes in
# build/.
# Usage: SCHEME=... runtime-obj.sh LEVEL OUT
#   LEVEL  2 or 3
#   OUT    absolute dir outside the repo, one per level
# Writes: OUT/stamp, OUT/obj (the .so files of vhc/runtime*),
# OUT/build/gen (config.sls, platform.sls and their .so),
# OUT/build.log.
# stdout: one row, m2.rt.runtime.objects.lLEVEL (sum of the .so bytes).
# Exit 0 ok, 2 bad setup or build failure. See README.md, "Runtime
# roots".
set -u

M2_BENCH=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
. "$M2_BENCH/common.sh"

[ $# -eq 2 ] || m2_die "usage: SCHEME=... runtime-obj.sh LEVEL OUT"
LEVEL=$1
OUT=$2
case $LEVEL in
  2|3) ;;
  *) m2_die "LEVEL must be 2 or 3: $LEVEL" ;;
esac
[ -n "${SCHEME:-}" ] || m2_die "SCHEME not set"
case $SCHEME in
  /*) ;;
  *) m2_die "SCHEME must be an absolute path: $SCHEME" ;;
esac
[ -x "$SCHEME" ] || m2_die "not executable: $SCHEME"
command -v timeout > /dev/null || m2_die "no timeout"
case $M2_ROOT in
  *[\ :\;\'\"\\]*) m2_die "repo path has a bad char: $M2_ROOT" ;;
esac
m2_check_dir "$OUT" OUT
pin=
if [ -n "${BENCH_CPU:-}" ]; then
  case $BENCH_CPU in
    *[!0-9]*) m2_die "BENCH_CPU must be a CPU number: $BENCH_CPU" ;;
  esac
  command -v taskset > /dev/null || m2_die "BENCH_CPU set but no taskset"
  pin="taskset -c $BENCH_CPU"
fi
CHEZ=$(timeout 30 "$SCHEME" --version 2>&1) || m2_die "$SCHEME --version failed"

# The stamp says what the root holds. Chez only rebuilds a stale .so
# (source newer), so a change of level or Chez needs a wipe. We only
# wipe a dir with our stamp (it starts with "level "): never one we
# did not make.
commit=$(git -C "$M2_ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)
stamp="level $LEVEL chez $CHEZ variant internal commit $commit"
if [ -f "$OUT/stamp" ]; then
  case $(head -c 6 "$OUT/stamp") in
    "level ") ;;
    *) m2_die "OUT/stamp is not ours: $OUT" ;;
  esac
  if [ "$(cat "$OUT/stamp")" != "$stamp" ]; then
    rm -rf "$OUT/obj" "$OUT/build" || m2_die "cannot wipe $OUT"
  fi
elif [ -n "$(ls -A "$OUT")" ]; then
  m2_die "OUT is not empty and has no stamp, not ours: $OUT"
fi
echo "$stamp" > "$OUT/stamp" || m2_die "cannot write $OUT/stamp"
mkdir -p "$OUT/obj" || m2_die "cannot make $OUT/obj"

# rts-config.sh only takes FILE under build/ (relative): run it in OUT.
(cd "$OUT" &&
   sh "$M2_ROOT/tools/rts-config.sh" internal build/gen/vhc/runtime/config.sls) \
  || m2_die "rts-config.sh failed"
# The C constants (vhc runtime platform), with the fallback values.
(cd "$OUT" &&
   sh "$M2_ROOT/tools/rts-platform.sh" '' build/gen/vhc/runtime/platform.sls) \
  || m2_die "rts-platform.sh failed"

# From the repo root: build.ss checks the file names against the
# library names, and prunes orphans in VHC_OBJ_DIR by source paths
# relative to the cwd. VHC_OBJ_DIR must not be empty (it would prune
# build/obj). No build/ dir in the libdirs: with
# --compile-imported-libraries a stale .so there would be rewritten.
cd "$M2_ROOT" || m2_die "cannot enter $M2_ROOT"
# $pin is empty or "taskset -c N": no quotes, on purpose.
VHC_OBJ_DIR="$OUT/obj" timeout -k 10 300 $pin "$SCHEME" \
  --libdirs "$(m2_libdirs "$OUT")" --libexts .sls \
  --compile-imported-libraries --optimize-level "$LEVEL" \
  --program tools/build.ss vhc/runtime.sls vhc/runtime/*.sls \
  > "$OUT/build.log" 2>&1
rc=$?
if [ $rc -ne 0 ]; then
  tail -20 "$OUT/build.log" >&2
  m2_die "runtime build failed (exit $rc), log: $OUT/build.log"
fi

# Every runtime library has its .so.
[ -f "$OUT/obj/vhc/runtime.so" ] || m2_die "missing $OUT/obj/vhc/runtime.so"
[ -f "$OUT/build/gen/vhc/runtime/config.so" ] \
  || m2_die "missing $OUT/build/gen/vhc/runtime/config.so"
for f in vhc/runtime/*.sls; do
  so=$OUT/obj/${f%.sls}.so
  [ -f "$so" ] || m2_die "missing $so"
done

# The size row. Level 3 objects are smaller: a weak check that the
# level took effect.
size=$(find "$OUT/obj" "$OUT/build/gen" -name '*.so' -exec cat {} + | wc -c)
printf 'm2.rt.runtime.objects.l%s\t%s\t%s\t%s\t%s\tbytes\t1\t%s\n' \
  "$LEVEL" "$CHEZ" "$size" "$size" "$size" "runtime .so files, level $LEVEL"
