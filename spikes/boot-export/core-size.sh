#!/bin/sh
# Core size (S07.T03 number 3). Throwaway: not in the build, not in ci.
# Usage: core-size.sh BOOT_DIR SCRATCH   (SCRATCH: absolute)
#   Reads BOOT_DIR/core/*/*.vcore (read only). Temp files go to SCRATCH.
#   Bytes are real bytes (LC_ALL=C). An entry is a line.
# stdout: TSV, the tag in the first column:
#   U  unit: name files errors bytes lines
#   K  entry kind: unit kind lines bytes pct_of_unit_bytes
#      (unit "all" is the sum; kind is the head symbol)
#   N  name prefix: unit names bytes pct_of_unit_bytes
#      (names: how many '(e "UNIT" "MODULE" "' prefixes; bytes: their
#      size, without newlines)
#   F  the 10 biggest modules: unit module bytes lines pct_of_all
#   B  the biggest entry: unit module kind bytes (and its first 120
#      chars)
#   D  disk: part kb   (du -sk, so KiB: 1024 bytes; each top-level part
#      of BOOT_DIR, and each unit dir in core/)
# Numbers are sandbox numbers, good for before/after only (D117).
set -u

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
die() { echo "core-size.sh: $*" >&2; exit 1; }
[ $# -eq 2 ] || { echo "usage: core-size.sh BOOT_DIR SCRATCH" >&2; exit 2; }
B=$1
SCRATCH=$2
case $SCRATCH in /*) ;; *) die "SCRATCH must be absolute" ;; esac
case $SCRATCH in
  */build/*|*/build) die "SCRATCH must not be under build/" ;;
esac
[ -d "$B/core" ] || die "no $B/core"
mkdir -p "$SCRATCH" || die "cannot make $SCRATCH"
LC_ALL=C
export LC_ALL

# Errors per unit: .error files.
for d in "$B"/core/*/; do
  u=$(basename "$d")
  e=0
  for f in "$d"*.error; do [ ! -e "$f" ] || e=$((e + 1)); done
  echo "$u	$e"
done > "$SCRATCH/errors.tsv"

# One pass over all files. A file's unit is its dir name, its module
# the file name without .vcore.
awk -v scratch="$SCRATCH" -f "$here/core-size.awk" "$B"/core/*/*.vcore \
  || die "awk failed"

# Disk.
for p in "$B"/*; do
  [ -e "$p" ] || continue
  printf 'D\t%s\t%s\n' "$(basename "$p")" "$(du -sk "$p" | cut -f 1)"
done
for p in "$B"/core/*; do
  printf 'D\tcore/%s\t%s\n' "$(basename "$p")" "$(du -sk "$p" | cut -f 1)"
done
printf 'D\ttotal\t%s\n' "$(du -sk "$B" | cut -f 1)"
exit 0
