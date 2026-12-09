#!/bin/sh
# Builds a variant runtime root for spike S3 (S06.T02): a copy of
# vhc/runtime.sls and vhc/runtime/*.sls, at level 2, with Chez's
# cp0-score-limit set to SCORE, and optionally another
# primops-int.sls. Mirrors m2-bench's runtime-obj.sh; that script is
# not touched.
# Usage: SCHEME=... rt-variant.sh NAME SCORE OUT [PRIMOPS-INT]
#   NAME         the root's name, for the stamp (guarded, score)
#   SCORE        cp0-score-limit for the build (Chez's default: 20)
#   OUT          absolute dir outside the repo
#   PRIMOPS-INT  replaces vhc/runtime/primops-int.sls in the copy
# Writes: OUT/stamp, OUT/src (the copied sources), OUT/srcdir (its
# path, for run.sh's m2_libdirs), OUT/obj, OUT/build/gen, OUT/build.log.
# Always builds from scratch. Only wipes an OUT that has our stamp.
# Exit 0 ok, 2 bad setup or build failure.
set -u

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$HERE/../m2-bench
. "$M2_BENCH/common.sh"

[ $# -eq 3 ] || [ $# -eq 4 ] \
  || m2_die "usage: SCHEME=... rt-variant.sh NAME SCORE OUT [PRIMOPS-INT]"
NAME=$1
SCORE=$2
OUT=$3
PI=${4:-}
case $SCORE in
  ''|*[!0-9]*) m2_die "SCORE must be a number: $SCORE" ;;
esac
[ -n "${SCHEME:-}" ] || m2_die "SCHEME not set"
case $SCHEME in
  /*) ;;
  *) m2_die "SCHEME must be an absolute path: $SCHEME" ;;
esac
[ -x "$SCHEME" ] || m2_die "not executable: $SCHEME"
[ -z "$PI" ] || [ -f "$PI" ] || m2_die "no such file: $PI"
m2_check_dir "$OUT" OUT

if [ -f "$OUT/stamp" ]; then
  case $(head -c 11 "$OUT/stamp") in
    "s3-variant ") ;;
    *) m2_die "OUT/stamp is not ours: $OUT" ;;
  esac
  rm -rf "$OUT/src" "$OUT/obj" "$OUT/build" "$OUT/srcdir" || m2_die "cannot wipe $OUT"
elif [ -n "$(ls -A "$OUT")" ]; then
  m2_die "OUT is not empty and has no stamp, not ours: $OUT"
fi
CHEZ=$(timeout 30 "$SCHEME" --version 2>&1) || m2_die "$SCHEME --version failed"
echo "s3-variant $NAME score $SCORE chez $CHEZ primops-int ${PI:-repo}" > "$OUT/stamp" \
  || m2_die "cannot write $OUT/stamp"

mkdir -p "$OUT/src/vhc/runtime" "$OUT/obj" || m2_die "cannot make $OUT/src"
cp "$M2_ROOT/vhc/runtime.sls" "$OUT/src/vhc/" || m2_die "copy failed"
cp "$M2_ROOT"/vhc/runtime/*.sls "$OUT/src/vhc/runtime/" || m2_die "copy failed"
if [ -n "$PI" ]; then
  cp "$PI" "$OUT/src/vhc/runtime/primops-int.sls" || m2_die "copy failed"
fi
echo "$OUT/src" > "$OUT/srcdir" || m2_die "cannot write $OUT/srcdir"

(cd "$OUT" &&
   sh "$M2_ROOT/tools/rts-config.sh" internal build/gen/vhc/runtime/config.sls) \
  || m2_die "rts-config.sh failed"
# The C constants (vhc runtime platform), with the fallback values.
(cd "$OUT" &&
   sh "$M2_ROOT/tools/rts-platform.sh" '' build/gen/vhc/runtime/platform.sls) \
  || m2_die "rts-platform.sh failed"

# From the copy: build.ss prunes VHC_OBJ_DIR by source paths relative
# to the cwd, and checks file names against library names.
cd "$OUT/src" || m2_die "cannot enter $OUT/src"
S3_SCORE=$SCORE S3_BUILD_SS=$M2_ROOT/tools/build.ss VHC_OBJ_DIR="$OUT/obj" \
  timeout -k 10 300 "$SCHEME" \
  --libdirs "$OUT/src::$OUT/obj:$OUT/build/gen" --libexts .sls \
  --compile-imported-libraries --optimize-level 2 \
  --program "$HERE/build-rt.ss" vhc/runtime.sls vhc/runtime/*.sls \
  > "$OUT/build.log" 2>&1
rc=$?
if [ $rc -ne 0 ]; then
  tail -20 "$OUT/build.log" >&2
  m2_die "runtime build failed (exit $rc), log: $OUT/build.log"
fi
[ -f "$OUT/obj/vhc/runtime.so" ] || m2_die "missing $OUT/obj/vhc/runtime.so"
for f in vhc/runtime/*.sls; do
  [ -f "$OUT/obj/${f%.sls}.so" ] || m2_die "missing $OUT/obj/${f%.sls}.so"
done
exit 0
