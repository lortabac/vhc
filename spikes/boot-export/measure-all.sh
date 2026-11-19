#!/bin/sh
# Export time per step and boot-check time (S07.T03 numbers 1 and 4).
# Throwaway: not in the build, not in ci.
# Usage: measure-all.sh BOOT_DIR SCRATCH   (run it from anywhere)
#   BOOT_DIR  absolute, with src/.done (boot-source done).
#   SCRATCH   absolute dir for logs and rows (not under build/).
#   It rewrites BOOT_DIR's stamps, logs, core and dist (the export).
# Steps:
#   1. EXPORT_RUNS times: remove the stamps in FORCE, run
#      tools/boot-export.sh STEP (timed), keep logs/*.time, then run it
#      again (the no-op run, timed).
#   2. CHECK_RUNS times: tools/boot-check.ss on BOOT_DIR/core, output in
#      SCRATCH/check-N (not BOOT_DIR). No verify here.
#   3. medians.
# Environment:
#   EXPORT_RUNS  default 3 (0: skip the export)
#   CHECK_RUNS   default 3 (0: skip boot-check)
#   STEP         boot-export.sh step (default all)
#   FORCE        stamp names to remove (default "ghc-internal* ghc-prim base")
#   GHC, GHC_PKG, BOOT_JOBS, VHC_PLUGIN   as for make boot-export
#   SCHEME, YCHR_DIR   as in the Makefile (default scheme, ~/Development/ychr)
# stdout: TSV, the tag in the first column:
#   H  header      E  step time: run step wall_s rss_kb
#   X  whole export run: run wall user sys rss_kb   (N: the no-op run)
#   C  boot-check run: run status wall user sys rss_kb
#   T  boot-check totals: run bytes lines read_ms print_ms lint_ms
#   ME medians of E (step wall rss)   MX medians of X and N
#   MC medians of C   MT medians of T, with ms/MB and ms/1000 lines
#   P  per-module read, print, lint times (see module-stats.awk)
# Numbers are sandbox numbers, good for before/after only (D117).
# The export forces the three package steps (and ghc-internal-configure,
# it matches ghc-internal*): about 3.3 min each time with -j8. genprim
# is not forced: its .time is the one of the last run, so the E rows
# of runs 2 and 3 repeat run 1's value (one sample). X run 1 includes
# genprim only if its stamp was stale.
set -u

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(dirname "$(dirname "$here")")
die() { echo "measure-all.sh: $*" >&2; exit 1; }
[ $# -eq 2 ] || { echo "usage: measure-all.sh BOOT_DIR SCRATCH" >&2; exit 2; }
BOOT_DIR=$1
SCRATCH=$2
EXPORT_RUNS=${EXPORT_RUNS:-3}
CHECK_RUNS=${CHECK_RUNS:-3}
STEP=${STEP:-all}
FORCE=${FORCE:-"ghc-internal* ghc-prim base"}
SCHEME=${SCHEME:-scheme}
YCHR_DIR=${YCHR_DIR:-/home/lorenzo/Development/ychr}
case $BOOT_DIR in /*) ;; *) die "BOOT_DIR must be absolute" ;; esac
case $SCRATCH in /*) ;; *) die "SCRATCH must be absolute" ;; esac
case $SCRATCH in
  */build/*|*/build) die "SCRATCH must not be under build/" ;;
esac
[ -x /usr/bin/time ] || die "no /usr/bin/time"
mkdir -p "$SCRATCH" || die "cannot make $SCRATCH"
rows=$SCRATCH/measure-rows.tsv
: > "$rows" || die "cannot write $rows"
export BOOT_DIR
# Only export what is set (boot-export.sh has the defaults).
[ -z "${GHC+x}" ] || export GHC
[ -z "${GHC_PKG+x}" ] || export GHC_PKG
[ -z "${BOOT_JOBS+x}" ] || export BOOT_JOBS
[ -z "${VHC_PLUGIN+x}" ] || export VHC_PLUGIN

# row TAB-SEPARATED...: to the rows file and stdout.
row() { printf '%s\n' "$*" | tee -a "$rows"; }

row "H	sandbox, relative only (D117)"
row "H	date	$(date -u +%Y-%m-%dT%H:%M:%SZ)"
row "H	host	$(uname -m)-$(uname -s), $(nproc) cpus"
row "H	boot_dir	$BOOT_DIR"
row "H	git	$(git -C "$root" rev-parse --short HEAD)"
row "H	free_mb	$(free -m | awk '/^Mem:/ { print "total " $2 " available " $7 }')"
row "H	export_runs	$EXPORT_RUNS	check_runs	$CHECK_RUNS	step	$STEP"

# timed TAG RUN LOG CMD...: runs CMD, its stdout and stderr to LOG,
# prints "TAG RUN status wall user sys rss".
timed() {
  tg=$1 rn=$2 lg=$3
  shift 3
  /usr/bin/time -f '%e %U %S %M' -o "$lg.time" "$@" > "$lg" 2>&1
  st=$?
  tail -n 1 "$lg.time" | awk -v t="$tg" -v r="$rn" -v s="$st" \
    '{ printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\n", t, r, s, $1, $2, $3, $4 }'
}

# 1. Export.
i=1
while [ "$i" -le "$EXPORT_RUNS" ]; do
  for g in $FORCE; do rm -f "$BOOT_DIR/stamps/"$g; done
  x=$(timed X "$i" "$SCRATCH/export-$i.log" sh "$root/tools/boot-export.sh" "$STEP")
  # X: run wall user sys rss (the status goes to the log check below).
  st=$(printf '%s\n' "$x" | cut -f 3)
  [ "$st" = 0 ] || { tail -n 20 "$SCRATCH/export-$i.log" >&2; die "export run $i failed, status $st"; }
  row "$(printf '%s\n' "$x" | cut -f 1,2,4-7)"
  for t in "$BOOT_DIR"/logs/*.time; do
    s=$(basename "$t" .time)
    # "wall 117.51 s, max rss 3262188 KB"
    row "E	$i	$s	$(awk '{ print $2 "\t" $6 }' "$t")"
  done
  # The no-op run: all stamps current.
  x=$(timed N "$i" "$SCRATCH/noop-$i.log" sh "$root/tools/boot-export.sh" "$STEP")
  st=$(printf '%s\n' "$x" | cut -f 3)
  [ "$st" = 0 ] || die "no-op run $i failed, status $st"
  row "$(printf '%s\n' "$x" | cut -f 1,2,4-7)"
  grep -c ': up to date' "$SCRATCH/noop-$i.log" | awk -v r="$i" '{ print "H\tnoop " r " up-to-date lines\t" $1 }' | tee -a "$rows"
  i=$((i + 1))
done

# 2. boot-check.
libdirs=".::build/obj:build/gen:$YCHR_DIR/scheme::build/ychr-rt"
i=1
while [ "$i" -le "$CHECK_RUNS" ]; do
  out=$SCRATCH/check-$i
  rm -rf "$out"
  mkdir -p "$out" || die "mkdir $out"
  # boot-check.ss must run from the repo root (relative libdirs).
  c=$(cd "$root" && timed C "$i" "$out/table.txt" \
    "$SCHEME" --libdirs "$libdirs" --libexts .sls --program tools/boot-check.ss \
    "$BOOT_DIR/core" "$out")
  # status 1 (a diag) still has a table; 2 or more: no measure.
  st=$(printf '%s\n' "$c" | cut -f 3)
  case $st in 0|1) ;; *) tail -n 20 "$out/table.txt" >&2; die "boot-check run $i: status $st" ;; esac
  row "$c"
  # Totals from modules.tsv: 3 bytes, 4 lines, 5 read, 6 print, 7 lint
  # (status ok or diag only; times in ms).
  awk -F '\t' -v r="$i" '$9 == "ok" || $9 == "diag" { b += $3; l += $4; rd += $5; pr += $6; li += $7 }
    END { printf "T\t%s\t%d\t%d\t%.1f\t%.1f\t%.1f\n", r, b, l, rd, pr, li }' "$out/modules.tsv" | tee -a "$rows"
  i=$((i + 1))
done

# 3. Medians.
awk -F '\t' -f "$here/median.awk" -f "$here/measure-summary.awk" "$rows" \
  || die "summary failed"
if [ "$CHECK_RUNS" -gt 0 ]; then
  awk -F '\t' -f "$here/median.awk" -f "$here/module-stats.awk" \
    "$SCRATCH"/check-*/modules.tsv || die "module stats failed"
fi
exit 0
