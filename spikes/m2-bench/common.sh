# Shared shell part of the M2 spikes (S06). Sourced, not run.
# POSIX sh: no local, no arrays, no [[, no pipefail.
#
# The caller sets M2_BENCH to this dir, then sources this file:
#   M2_BENCH=$(CDPATH= cd -- "$(dirname "$0")/../m2-bench" && pwd -P)
#   . "$M2_BENCH/common.sh"
#   m2_init "$1" "$2"
# See README.md for the functions.
#
# Exit codes, for every script that uses this: 0 ok, 1 wrong result,
# 2 bad setup (bad argument, missing tool, timeout, build failure).

[ -n "${M2_BENCH:-}" ] || { echo "common.sh: M2_BENCH not set" >&2; exit 2; }
M2_ROOT=$(CDPATH= cd -- "$M2_BENCH/../.." && pwd -P) || exit 2
# The same, with symlinks as given: for paths that don't exist yet.
m2_root_l=$(CDPATH= cd -- "$M2_BENCH/../.." && pwd) || exit 2
# In a worktree, the main checkout (the parent of the shared .git) is
# off limits too. Outside git it is the repo itself.
m2_main=$(git -C "$M2_ROOT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
m2_main=${m2_main%/.git}
[ -n "$m2_main" ] || m2_main=$M2_ROOT
export M2_BENCH M2_ROOT

# Prints "m2-bench: MSG" on stderr and exits 2.
m2_die() {
  echo "m2-bench: $*" >&2
  exit 2
}

# Fails unless $1 is an absolute path outside the repo (and outside
# the main checkout), with no space, colon, quote, semicolon or
# backslash (libdirs and sh can't take them), and no . or .. part. $2
# names it in the message. Then makes the dir. The check runs before
# the mkdir, on the deepest existing parent resolved with cd -P, so
# a symlink into the repo is caught too.
m2_check_dir() {
  case $1 in
    /*) ;;
    *) m2_die "$2 must be absolute: $1" ;;
  esac
  case $1 in
    *[\ :\;\'\"\\]*) m2_die "$2 has a bad char (space : ; quote backslash): $1" ;;
  esac
  case $1/ in
    */./*|*/../*) m2_die "$2 has a . or .. part: $1" ;;
  esac
  m2_p=$1
  while [ ! -d "$m2_p" ]; do
    m2_p=$(dirname "$m2_p")
  done
  m2_real=$(CDPATH= cd -P -- "$m2_p" && pwd -P) || m2_die "cannot enter $m2_p"
  # The part below m2_p does not exist yet: no symlink in it.
  m2_full=$m2_real${1#"$m2_p"}
  for m2_d in "$1" "$m2_full"; do
    case $m2_d/ in
      "$M2_ROOT"/*|"$m2_root_l"/*|"$m2_main"/*) m2_die "$2 is inside the repo: $1" ;;
    esac
  done
  mkdir -p "$1" || m2_die "cannot make $2: $1"
  m2_real=$(CDPATH= cd -- "$1" && pwd -P) || m2_die "cannot enter $2: $1"
  case $m2_real/ in
    "$M2_ROOT"/*|"$m2_main"/*) m2_die "$2 is inside the repo: $1" ;;
  esac
}

# m2_init SCHEME SCRATCH: checks the setup, sets SCHEME, SCRATCH, pin
# and CHEZ (the version), makes $SCRATCH/out.
# BENCH_CPU: if set, every timed process runs on that CPU (taskset).
m2_init() {
  [ $# -eq 2 ] || m2_die "usage: SCHEME SCRATCH"
  SCHEME=$1
  SCRATCH=$2
  case $SCHEME in
    /*) ;;
    *) m2_die "SCHEME must be an absolute path: $SCHEME" ;;
  esac
  [ -x "$SCHEME" ] || m2_die "not executable: $SCHEME"
  [ -x /usr/bin/time ] || m2_die "no /usr/bin/time"
  command -v timeout > /dev/null || m2_die "no timeout"
  command -v awk > /dev/null || m2_die "no awk"
  case $M2_ROOT in
    *[\ :\;\'\"\\]*) m2_die "repo path has a bad char: $M2_ROOT" ;;
  esac
  m2_check_dir "$SCRATCH" SCRATCH
  pin=
  if [ -n "${BENCH_CPU:-}" ]; then
    case $BENCH_CPU in
      *[!0-9]*) m2_die "BENCH_CPU must be a CPU number: $BENCH_CPU" ;;
    esac
    command -v taskset > /dev/null || m2_die "BENCH_CPU set but no taskset"
    pin="taskset -c $BENCH_CPU"
  fi
  CHEZ=$(timeout 30 "$SCHEME" --version 2>&1) || m2_die "$SCHEME --version failed"
  mkdir -p "$SCRATCH/out" || m2_die "cannot make $SCRATCH/out"
  export SCHEME SCRATCH
}

# m2_libdirs RT: the libdirs of the runtime object root RT (made by
# runtime-obj.sh). Sources from the repo, objects from RT. Never
# build/: see README.md, "Runtime roots".
m2_libdirs() {
  echo "$M2_ROOT::$1/obj:$1/build/gen"
}

# m2_scheme LEVEL RT SECS OUT TIMEFILE SCRIPT ARG...
# Runs SCRIPT with --script at optimize-level LEVEL, against the
# runtime root RT ("" for none), under timeout SECS and /usr/bin/time.
# stdout goes to OUT, the time line to TIMEFILE, stderr passes.
# Returns 0, 1 (wrong result), or 2 (anything else, timeout too).
m2_scheme() {
  m2_level=$1 m2_rt=$2 m2_secs=$3 m2_out=$4 m2_time=$5
  shift 5
  if [ -n "$m2_rt" ]; then
    # $pin is empty or "taskset -c N": no quotes, on purpose.
    timeout -k 10 "$m2_secs" /usr/bin/time -f '%e %U %S %M' -o "$m2_time" \
      $pin "$SCHEME" -q --optimize-level "$m2_level" \
      --libdirs "$(m2_libdirs "$m2_rt")" --libexts .sls \
      --script "$@" > "$m2_out"
  else
    timeout -k 10 "$m2_secs" /usr/bin/time -f '%e %U %S %M' -o "$m2_time" \
      $pin "$SCHEME" -q --optimize-level "$m2_level" \
      --script "$@" > "$m2_out"
  fi
  m2_rc=$?
  case $m2_rc in
    0|1) return $m2_rc ;;
    124|137) echo "m2-bench: timeout after $m2_secs s: $1" >&2; return 2 ;;
    *) echo "m2-bench: exit $m2_rc: $1" >&2; return 2 ;;
  esac
}

# m2_proc_rows TAG TIMEFILE: the process rows of one /usr/bin/time
# line: TAG-proc-wall (s), TAG-proc-cpu (user + sys, s), TAG-rss (max
# RSS, KiB).
m2_proc_rows() {
  awk -v tag="$1" -v chez="$CHEZ" '
    function row(t, v, unit, note) {
      printf "%s\t%s\t%s\t%s\t%s\t%s\t1\t%s\n", t, chez, v, v, v, unit, note
    }
    NF == 4 && $1 ~ /^[0-9.]+$/ {
      w = $1; c = sprintf("%.2f", $2 + $3); r = $4; found = 1
    }
    END {
      if (!found) exit 1
      row(tag "-proc-wall", w, "s", "whole process")
      row(tag "-proc-cpu", c, "s", "user + sys")
      row(tag "-rss", r, "KiB", "max RSS of the process")
    }
  ' "$2" || m2_die "bad time file: $2"
}

# m2_h_rows SCRIPT: the H rows (H key value) of a run.
m2_h_rows() {
  m2_commit=$(git -C "$M2_ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)
  if [ -n "$(git -C "$M2_ROOT" status --porcelain 2>/dev/null)" ]; then
    m2_commit=$m2_commit-dirty
  fi
  printf 'H\tscript\t%s\n' "$1"
  printf 'H\tchez\t%s\n' "$CHEZ"
  printf 'H\tdate\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  printf 'H\tcommit\t%s\n' "$m2_commit"
  printf 'H\tkernel\t%s\n' "$(uname -r)"
  printf 'H\tnproc\t%s\n' "$(nproc 2>/dev/null || echo unknown)"
  m2_load=$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo unknown)
  printf 'H\tload-start\t%s\n' "$m2_load"
  printf 'H\tcpu\t%s\n' "${BENCH_CPU:-any}"
  printf 'H\tbinary\t%s\n' "$SCHEME"
  printf 'H\trts-variant\tinternal\n'
  printf 'H\tquick\t%s\n' "${M2_QUICK:-0}"
}

# m2_guard_start / m2_guard_check: after a run, no file under the repo
# is newer than the start (.git and .worktrees aside). In a worktree,
# also none under the main checkout's build/ and vhc/. Check exits 2
# and lists them. Another process writing there (a make) trips it
# too.
m2_guard_start() {
  touch "$SCRATCH/.m2-start" || m2_die "cannot touch $SCRATCH/.m2-start"
}

m2_guard_check() {
  m2_new=$(find "$M2_ROOT" \
             \( -path "$M2_ROOT/.git" -o -path "$M2_ROOT/.worktrees" \) -prune \
             -o -newer "$SCRATCH/.m2-start" -print)
  if [ "$m2_main" != "$M2_ROOT" ]; then
    for m2_d in "$m2_main/build" "$m2_main/vhc"; do
      if [ -d "$m2_d" ]; then
        m2_new=$m2_new$(find "$m2_d" -newer "$SCRATCH/.m2-start" -print)
      fi
    done
  fi
  if [ -n "$m2_new" ]; then
    echo "m2-bench: new files under the repo:" >&2
    echo "$m2_new" >&2
    exit 2
  fi
}
