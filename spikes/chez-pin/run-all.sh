#!/bin/sh
# Run every Chez measurement into one TSV (P/S07.T06). Not in the build,
# not in ci. One script at a time, no overlap.
# Usage: run-all.sh OLD NEW [SCRATCH [--dry-run]]
#   OLD: the old Chez binary (10.3.0, /usr/bin/scheme).
#   NEW: the pinned Chez (version in tools/chez-version). Refused if not.
#   SCRATCH: where we write (default build/spikes/chez-pin under the
#   repo root). The result is SCRATCH/all.tsv (removed first).
#   --dry-run: check the binaries, print the commands, run nothing.
# Order: micro, package, threads on OLD; the same and profile on NEW;
# bench-check on NEW; build-time last (it loads every core), only if
# CHEZ_TARBALL is set (absolute path of csv<version>.tar.gz).
# Environment, passed on to the scripts. Unset means not pinned (the
# scripts' own default); the reference run must pin (README, "The
# machine"). Find the cores with `lscpu -e` (Zen 5: higher MAXMHZ).
#   MICRO_CPU         one CPU, for micro and package. Recommended: one
#                     Zen 5 core.
#   THREADS_CPUS      CPU list for threads. Recommended: 4 distinct
#                     Zen 5 cores.
#   PROFILE_PIN_FAST  4 distinct Zen 5 cores (profile).
#   PROFILE_PIN_SLOW  4 Zen 5c cores (profile).
#   BENCH_CPUS        CPU list for bench-check (single-core scripts:
#                     one Zen 5 core).
#   BUILD_CPUS        CPU list for build-time. Recommended: unset (the
#                     spec's build time is on all cores).
#   PROFILE_LONG      default 1 here (gdb and perf rows).
#   CHEZ_TARBALL      see above.
# profile gets MICRO_CPU empty: it refuses a pin list that holds it, and
# MICRO_CPU is a Zen 5 core that is also in the fast list.
# all.tsv: H rows (date, uname -r, nproc, load, commit, binaries, the
# pins), then for each script an H script row and its stdout as is.
# The H rows of a script (chez, date, load-start, ...) repeat for each
# script: read them under the H script row before them.
# Progress and errors go to stderr. Ctrl-C stops the running script too.
# The pins and the tarball sha are checked before anything runs.
# Exit: 1 if a script failed (named in stderr and in an H failed row),
# 2 for a bad argument, a binary that is not usable, or a wrong NEW.
# About 40 min on an idle machine (Long run). Sandbox numbers are
# relative only (D117).

set -u
CDPATH=
here=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$(dirname "$here")")

die() { echo "run-all.sh: $*" >&2; exit 2; }
usage="usage: run-all.sh OLD NEW [SCRATCH [--dry-run]]"

dry=
case $# in
  2|3) ;;
  4) [ "$4" = --dry-run ] || die "$usage"; dry=1 ;;
  *) die "$usage" ;;
esac
OLD=$1
NEW=$2
SCRATCH=${3:-$root/build/spikes/chez-pin}
[ -x "$OLD" ] || die "not executable: $OLD"
[ -x "$NEW" ] || die "not executable: $NEW"
[ -x /usr/bin/time ] || die "no /usr/bin/time"
[ -f "$root/tools/chez-version" ] || die "no tools/chez-version"
pinned=$(tr -d ' \t\r\n' < "$root/tools/chez-version") ||
  die "cannot read tools/chez-version"
mkdir -p "$SCRATCH" || die "cannot make $SCRATCH"
SCRATCH=$(cd "$SCRATCH" && pwd) || die "bad SCRATCH"
case $SCRATCH in
  *[[:space:]]*) die "no spaces in SCRATCH: $SCRATCH" ;;
  "$HOME" | "$root") die "SCRATCH must be a scratch dir, not $SCRATCH" ;;
  /?*) ;;
  *) die "bad SCRATCH: $SCRATCH" ;;
esac
[ -w "$SCRATCH" ] || die "SCRATCH is not writable: $SCRATCH"

# Version and threaded? of a binary: "10.4.1 #t".
ver=$SCRATCH/run-all.ver.$$.ss
cat > "$ver" <<'EOS'
(let-values ([(a b c) (scheme-version-number)])
  (display a) (display ".") (display b) (display ".") (display c)
  (display " ")
  (display (if (threaded?) "#t" "#f"))
  (newline))
EOS
info() {
  timeout 20 "$1" -q --script "$ver" 2> /dev/null
}
oldinfo=$(info "$OLD") || oldinfo=
newinfo=$(info "$NEW") || newinfo=
[ -f "$ver" ] && rm -f "$ver"
case $oldinfo in
  [0-9]*.*.*" #t") ;;
  *) die "OLD does not answer scheme-version and threaded? (or is not threaded): $OLD" ;;
esac
case $newinfo in
  [0-9]*.*.*" #t") ;;
  *) die "NEW does not answer scheme-version and threaded? (or is not threaded): $NEW" ;;
esac
oldv=${oldinfo% *}
newv=${newinfo% *}
[ "$newv" = "$pinned" ] || die "NEW is Chez $newv, tools/chez-version says $pinned"
[ "$oldv" != "$newv" ] || die "OLD and NEW are both Chez $oldv (they would share files)"

if [ -n "${CHEZ_TARBALL:-}" ]; then
  case $CHEZ_TARBALL in
    /*) ;;
    *) die "CHEZ_TARBALL must be absolute: $CHEZ_TARBALL" ;;
  esac
  [ -f "$CHEZ_TARBALL" ] || die "no such file: $CHEZ_TARBALL"
  want=$(tr -d ' \t\r\n' < "$root/tools/chez-sha256") ||
    die "cannot read tools/chez-sha256"
  got=$(sha256sum "$CHEZ_TARBALL" | cut -d ' ' -f 1)
  [ "$got" = "$want" ] ||
    die "sha256 of $CHEZ_TARBALL is $got, tools/chez-sha256 says $want"
fi

# cpus LIST: count of CPUs in a list like 0-3,5 (0 if the list is bad).
cpus() {
  case $1 in
    ''|*[!0-9,-]*|[,-]*|*[,-]|*,,*|*--*|*-*-*) echo 0; return ;;
  esac
  n=0
  for part in $(echo "$1" | tr , ' '); do
    case $part in
      *-*) a=${part%-*}; b=${part#*-}
           case $a$b in *-*) echo 0; return ;; esac
           [ "$a" -le "$b" ] || { echo 0; return; }
           n=$((n + b - a + 1)) ;;
      *) n=$((n + 1)) ;;
    esac
  done
  echo $n
}
checkpin() { # checkpin VAR MINCPUS
  eval "val=\${$1:-}"
  [ -z "$val" ] && return 0
  [ "$(cpus "$val")" -ge "$2" ] || die "$1 must list at least $2 CPUs: $val"
}
checkpin MICRO_CPU 1
[ -z "${MICRO_CPU:-}" ] || [ "$(cpus "$MICRO_CPU")" -eq 1 ] ||
  die "MICRO_CPU must be one CPU: $MICRO_CPU"
checkpin THREADS_CPUS 4
checkpin PROFILE_PIN_FAST 4
checkpin PROFILE_PIN_SLOW 4
checkpin BENCH_CPUS 1
checkpin BUILD_CPUS 1

PROFILE_LONG=${PROFILE_LONG:-1}
export PROFILE_LONG

# Say what is not pinned.
for v in MICRO_CPU THREADS_CPUS PROFILE_PIN_FAST PROFILE_PIN_SLOW BENCH_CPUS; do
  eval "val=\${$v:-}"
  [ -n "$val" ] || echo "run-all.sh: warning: $v not set: not pinned" >&2
done

out=$SCRATCH/all.tsv
[ -n "$dry" ] || { rm -f "$out"; : > "$out"; }

# Append a row to all.tsv (or print it in a dry run).
put() {
  if [ -n "$dry" ]; then printf '%s\n' "$*"; else printf '%s\n' "$*" >> "$out"; fi
}
h() { # h KEY VALUE
  put "$(printf 'H\t%s\t%s' "$1" "$2")"
}

dirty=
[ -z "$(git -C "$root" status --porcelain 2> /dev/null)" ] || dirty=-dirty
h date "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
h kernel "$(uname -r)"
h nproc "$(nproc)"
h load-start "$(cut -d' ' -f1-3 /proc/loadavg 2> /dev/null)"
h commit "$(git -C "$root" rev-parse --short HEAD 2> /dev/null)$dirty"
h old "$oldv $OLD"
h new "$newv $NEW"
h MICRO_CPU "${MICRO_CPU:-unset}"
h THREADS_CPUS "${THREADS_CPUS:-unset}"
h PROFILE_PIN_FAST "${PROFILE_PIN_FAST:-unset}"
h PROFILE_PIN_SLOW "${PROFILE_PIN_SLOW:-unset}"
h BENCH_CPUS "${BENCH_CPUS:-unset}"
h BUILD_CPUS "${BUILD_CPUS:-unset}"
h PROFILE_LONG "$PROFILE_LONG"
h CHEZ_TARBALL "${CHEZ_TARBALL:-unset}"

failed=
pid=
trap 'echo "run-all.sh: interrupted" >&2; [ -z "$pid" ] || kill -TERM "$pid" 2> /dev/null; wait; exit 130' INT TERM HUP

# run NAME CHEZ LIMIT CMD...: one script, stdout to all.tsv.
run() {
  name=$1 chez=$2 limit=$3
  shift 3
  h script "$name $chez"
  echo "run-all.sh: $name ($chez)" >&2
  if [ -n "$dry" ]; then
    echo "timeout $limit $*" >&2
    return 0
  fi
  # Background and wait: the trap below can then stop it on Ctrl-C.
  timeout "$limit" "$@" >> "$out" &
  pid=$!
  wait "$pid"
  rc=$?
  pid=
  if [ $rc -ne 0 ]; then
    echo "run-all.sh: FAILED: $name ($chez), exit $rc" >&2
    h failed "$name $chez exit $rc"
    failed="$failed $name($chez)"
  fi
}

for pair in "$oldv $OLD" "$newv $NEW"; do
  v=${pair%% *}
  s=${pair#* }
  run micro "$v" 900 sh "$here/micro.sh" "$s" "$SCRATCH"
  run package "$v" 1800 sh "$here/package.sh" "$s" "$SCRATCH"
  run threads "$v" 2400 sh "$here/threads.sh" "$s" "$SCRATCH"
  if [ "$v" = "$newv" ]; then
    # MICRO_CPU= : profile refuses a pin list that holds it.
    run profile "$v" 4200 env MICRO_CPU= sh "$here/profile.sh" "$s" "$SCRATCH"
  fi
done
run bench-check "$newv" 2100 sh "$here/bench-check.sh" "$NEW" "$SCRATCH"
if [ -n "${CHEZ_TARBALL:-}" ]; then
  run build-time "$newv" 2400 sh "$here/build-time.sh" "$CHEZ_TARBALL" "$SCRATCH"
else
  echo "run-all.sh: no CHEZ_TARBALL: build-time skipped" >&2
  h script "build-time skipped (no CHEZ_TARBALL)"
fi

h load-end "$(cut -d' ' -f1-3 /proc/loadavg 2> /dev/null)"
if [ -n "$failed" ]; then
  echo "run-all.sh: failed:$failed" >&2
  exit 1
fi
[ -n "$dry" ] || echo "run-all.sh: done: $out" >&2
exit 0
