#!/bin/sh
# Chez build time (P/S07.T05: spec §8.8). Not in the build, not in ci.
# Usage: build-time.sh TARBALL SCRATCH [--dry-run]
#   TARBALL: csv<version>.tar.gz, absolute (no network: it goes to the
#   installer as CHEZ_URL=file://TARBALL; the installer checks its sha
#   against tools/chez-sha256).
#   SCRATCH: where we write. The prefix is SCRATCH/build-time.prefix and
#   TMPDIR is SCRATCH/build-time.tmp; both are removed first and the prefix again at the
#   end. We never touch ~/.local/share/chez.
#   --dry-run: print the command, do nothing.
# Environment:
#   BUILD_CPUS  if set, a taskset -c list for the whole build.
# stdout: TSV (H rows, then rows tag chez value min max unit runs note).
# No tarball: a skip row (n/a, runs 0), exit 0.
# Exit: 1 if the install fails, 2 for a bad setup.
# Takes 3-4 min and loads every core (-j$(nproc)): a Long run.
# Sandbox numbers are relative only (D117).
set -u

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(dirname "$(dirname "$here")")

die() { echo "build-time.sh: $*" >&2; exit 2; }

dry=0
case $# in
  2) ;;
  3)
    [ "$3" = --dry-run ] || die "usage: build-time.sh TARBALL SCRATCH [--dry-run]"
    dry=1
    ;;
  *) die "usage: build-time.sh TARBALL SCRATCH [--dry-run]" ;;
esac
TARBALL=$1
SCRATCH=$2
chez=$(tr -d ' \t\r\n' < "$root/tools/chez-version") ||
  die "cannot read tools/chez-version"
pin=$(tr -d ' \t\r\n' < "$root/tools/chez-sha256") ||
  die "cannot read tools/chez-sha256"
case $TARBALL in
  /*) ;;
  *) die "TARBALL must be absolute: $TARBALL" ;;
esac
case $TARBALL in
  *[[:space:]]*) die "no spaces in TARBALL: $TARBALL" ;;
esac
CPU=${BUILD_CPUS:-}
pin_cpu=
if [ -n "$CPU" ]; then
  case $CPU in *[!0-9,-]*) die "BUILD_CPUS must be a taskset list" ;; esac
  command -v taskset > /dev/null || die "BUILD_CPUS set but no taskset"
  pin_cpu="taskset -c $CPU"
fi
[ -x /usr/bin/time ] || die "no /usr/bin/time"

row() {
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$chez" "$2" "$3" "$4" \
    "$5" "$6" "$7"
}

# SCRATCH is made and made absolute before anything else.
mkdir -p "$SCRATCH" || die "cannot make $SCRATCH"
SCRATCH=$(cd "$SCRATCH" && pwd) || die "bad SCRATCH"
case $SCRATCH in
  *[[:space:]]*) die "no spaces in SCRATCH: $SCRATCH" ;;
  "$HOME" | "$root") die "SCRATCH must be a scratch dir, not $SCRATCH" ;;
  /?*) ;;
  *) die "bad SCRATCH: $SCRATCH" ;;
esac
prefix=$SCRATCH/build-time.prefix
tmp=$SCRATCH/build-time.tmp
# The installer counts the CPUs under the pin too.
jobs=$($pin_cpu nproc 2> /dev/null || echo 2)
cmd="CHEZ_URL=file://$TARBALL TMPDIR=$tmp sh tools/install-chez.sh $chez $prefix"

printf 'H\tchez\t%s\n' "$chez"
printf 'H\tdate\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
printf 'H\ttarball\t%s\n' "$TARBALL"
printf 'H\tjobs\t%s\n' "$jobs"
printf 'H\tcpu\t%s\n' "${CPU:-any}"
printf 'H\tload-start\t%s\n' "$(cut -d ' ' -f 1 /proc/loadavg 2> /dev/null)"

if [ "$dry" = 1 ]; then
  echo "build-time.sh: dry run, nothing is done" >&2
  echo "cd $root && $cmd  # under /usr/bin/time, timeout, $pin_cpu" >&2
  [ -f "$TARBALL" ] || echo "build-time.sh: no tarball $TARBALL" >&2
  exit 0
fi
if [ ! -f "$TARBALL" ]; then
  row build.chez-install n/a - - s 0 "skipped: no tarball $TARBALL"
  exit 0
fi
sum=$(sha256sum "$TARBALL" | cut -d ' ' -f 1)
[ "$sum" = "$pin" ] || {
  echo "build-time.sh: sha256 of $TARBALL is $sum, want $pin" >&2
  exit 1
}

# Guarded: only the two names this script makes inside SCRATCH.
clean() {
  rm -rf -- "$prefix" "$tmp"
}
case $prefix in /?*/build-time.prefix) ;; *) die "bad prefix: $prefix" ;; esac
case $tmp in /?*/build-time.tmp) ;; *) die "bad tmp dir: $tmp" ;; esac
clean
mkdir -p "$tmp" || die "cannot make $tmp"
trap 'clean; exit 1' HUP INT TERM

cd "$root" || die "cannot cd to $root"
# $pin_cpu is empty or "taskset -c L": no quotes, on purpose.
CHEZ_URL=file://$TARBALL TMPDIR=$tmp timeout 1800 \
  /usr/bin/time -f '%e %U %S %M' -o "$SCRATCH/build.time" $pin_cpu \
  sh tools/install-chez.sh "$chez" "$prefix" > "$SCRATCH/build.log" 2>&1
r=$?
if [ $r -ne 0 ]; then
  clean
  echo "build-time.sh: install failed with $r (see $SCRATCH/build.log)" >&2
  exit 1
fi
ok=no
[ -x "$prefix/bin/scheme" ] && ok=yes
clean
[ "$ok" = yes ] || {
  echo "build-time.sh: no bin/scheme in the prefix" >&2
  exit 1
}

read -r wall user sys rss < "$SCRATCH/build.time"
# The installer's own count: sha check to make install, in whole s.
inner=$(sed -n 's/^install-chez: build time \([0-9]*\) s$/\1/p' \
  "$SCRATCH/build.log")
row build.chez-install "$wall" "$wall" "$wall" s 1 \
  "wall of the whole installer, -j$jobs, user $user s, sys $sys s, max RSS $rss KiB; the human's make by hand: 197.65 s wall, 196.03 s user (likely serial, make only, not comparable)"
row build.chez-install-cpu "$(awk -v u="$user" -v s="$sys" \
  'BEGIN { printf "%.2f", u + s }')" - - s 1 "user + sys"
if [ -n "$inner" ]; then
  row build.chez-install-inner "$inner" "$inner" "$inner" s 1 \
    "the installer's own count: from before the (file://) copy to the end of make install, whole s"
else
  row build.chez-install-inner n/a - - s 0 "no build time line in build.log"
fi
