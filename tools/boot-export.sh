#!/bin/sh
# Boot package export driver. One step per call.
# Usage: boot-export.sh STEP
#   genprim  build genprimopcode, make primops.txt, PrimopWrappers.hs
#            and Prim.hs under BOOT_DIR/gen (D110). Later tasks add
#            more steps here.
# Environment:
#   BOOT_DIR  absolute dir for the export (default: build/boot here).
#             No space, quote, colon or semicolon.
#   GHC, GHC_PKG  the 9.14.1 tools (default: ghc, ghc-pkg)
# The source comes from BOOT_DIR/src/.done (run boot-source.sh first):
# either a sha (tarball, BOOT_DIR/src/ghc-9.14.1) or "tree PATH".
# A source tree is only read. We copy what we compile into BOOT_DIR.
# A step writes BOOT_DIR/logs/STEP.log and STEP.time (wall time and max
# RSS if /usr/bin/time exists, else wall time), and the stamp
# BOOT_DIR/stamps/STEP. The stamp holds a sha256 of a key: source id,
# GHC version, ghc-internal unit id, this script, and extra args. Same
# key and outputs in place: "STEP: up to date".
# Make's boot-export runs boot-source first. This script needs
# BOOT_DIR/src/.done, so it never gets the source itself.
# Internal: "boot-export.sh --run STEP" runs the step body (so that
# /usr/bin/time can wrap it).
set -u

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(dirname "$here")
GHC=${GHC:-ghc}
GHC_PKG=${GHC_PKG:-ghc-pkg}
BOOT_DIR=${BOOT_DIR:-$root/build/boot}
# No user package env can leak into any GHC call.
GHC_ENVIRONMENT=-
# The child tools (Setup in later steps) read GHC and GHC_PKG too.
export GHC_ENVIRONMENT GHC GHC_PKG

die() {
  echo "boot-export: $*" >&2
  exit 1
}

# The steps. Each has a step_NAME and an outputs_NAME (files that must
# exist and be non-empty for the stamp to count).
steps="genprim"

usage() {
  echo "usage: boot-export.sh STEP   (steps: $steps)" >&2
  exit 2
}

# The step name comes first, before anything is created.
run_mode=0
if [ $# -eq 2 ] && [ "$1" = --run ]; then
  run_mode=1
  shift
fi
[ $# -eq 1 ] || usage
step=$1
case " $steps " in
  *" $step "*) ;;
  *) echo "boot-export: unknown step $step" >&2; usage ;;
esac

# init: checks BOOT_DIR and GHC, finds the source dir. Sets B, S,
# done_line and ghc_ver. Every step starts with it.
init() {
  case $BOOT_DIR in
    /*) ;;
    *) die "BOOT_DIR must be absolute: $BOOT_DIR" ;;
  esac
  case $BOOT_DIR in
    *[\ \'\":\;]*) die "BOOT_DIR has a space, quote, colon or semicolon: $BOOT_DIR" ;;
  esac
  B=$BOOT_DIR
  # The compiler must be 9.14.1.
  ghc_ver=$("$GHC" --numeric-version 2>/dev/null) || die "cannot run $GHC"
  [ "$ghc_ver" = 9.14.1 ] || die "need GHC 9.14.1, $GHC is $ghc_ver"
  # The source dir, from the boot-source stamp.
  [ -f "$B/src/.done" ] || die "no $B/src/.done: run boot-source first"
  done_line=$(cat "$B/src/.done")
  case $done_line in
    "tree "*) S=${done_line#tree } ;;
    *) S=$B/src/ghc-9.14.1 ;;
  esac
  [ -d "$S" ] || die "source dir missing: $S"
}

# stamp_key EXTRA...: what a stamp must match, as a sha256. The parts:
# source id, GHC version, ghc-internal unit id, this script, and the
# extra args (later steps pass earlier stamps and the plugin .so sha).
stamp_key() {
  unit=$("$GHC_PKG" field ghc-internal id --simple-output 2>/dev/null) || unit=none
  {
    echo "$done_line"
    echo "$ghc_ver"
    echo "$unit"
    sha256sum < "$here/boot-export.sh"
    for e in "$@"; do
      echo "$e"
    done
  } | sha256sum | cut -d ' ' -f 1
}

# must CMD...: runs it, and ends the step (the subshell) on failure.
must() {
  "$@" || { echo "failed: $*"; exit 1; }
}

# genprim: after THC's generatePrimitiveWrappers (THC/Driver/Wired.hs,
# lines 719-732), plus Hadrian's Prim.hs
# (Settings/Builders/GenPrimopCode.hs:7-8).
outputs_genprim() {
  echo "$B/gen/genprimopcode/genprimopcode"
  echo "$B/gen/primops.txt"
  echo "$B/gen/PrimopWrappers.hs"
  echo "$B/gen/Prim.hs"
}
step_genprim() {
  g=$B/gen
  rm -rf "$g"
  must mkdir -p "$g/genprimopcode/src" "$g/genprimopcode/obj"
  # The release has Lexer.hs and Parser.hs: no alex or happy.
  must cp "$S"/utils/genprimopcode/*.hs "$g/genprimopcode/src/"
  must "$GHC" -package-env - --make -O0 -i"$g/genprimopcode/src" \
    -outputdir "$g/genprimopcode/obj" "$g/genprimopcode/src/Main.hs" \
    -o "$g/genprimopcode/genprimopcode"
  # Preprocess primops.txt.pp. The output dir is ours, not the tree's.
  must cp "$S/compiler/GHC/Builtin/primops.txt.pp" "$g/primops.txt.pp"
  must "$GHC" -package-env - -E -cpp -optP-P -x hs \
    "$g/primops.txt.pp" -o "$g/primops.txt.raw"
  # Drop the LINE pragmas.
  grep -v '^{-# LINE ' "$g/primops.txt.raw" > "$g/primops.txt" || true
  must test -s "$g/primops.txt"
  must "$g/genprimopcode/genprimopcode" --make-haskell-wrappers \
    < "$g/primops.txt" > "$g/PrimopWrappers.hs"
  must "$g/genprimopcode/genprimopcode" --make-haskell-source \
    < "$g/primops.txt" > "$g/Prim.hs"
}

# run_step NAME EXTRA...: runs the step unless its stamp is current and
# the outputs exist. Logs to logs/NAME.log, time to logs/NAME.time. The
# stamp is written only on success. A failed run removes the stamp and
# the old .time.
run_step() {
  name=$1
  shift
  key=$(stamp_key "$@")
  ok=1
  for o in $("outputs_$name"); do
    [ -s "$o" ] || ok=0
  done
  if [ $ok = 1 ] && [ -f "$B/stamps/$name" ] \
     && [ "$(cat "$B/stamps/$name")" = "$key" ]; then
    echo "$name: up to date"
    return 0
  fi
  rm -f "$B/stamps/$name" "$B/logs/$name.time"
  echo "$name: running (log $B/logs/$name.log, host $(uname -m)-$(uname -s))"
  t0=$(date +%s)
  # The step body runs in a re-exec of this script, so /usr/bin/time can
  # wrap it, and its "exit 1" ends only the body.
  if [ -x /usr/bin/time ]; then
    /usr/bin/time -f "wall %e s, max rss %M KB" -o "$B/logs/$name.time" \
      sh "$0" --run "$name" > "$B/logs/$name.log" 2>&1
  else
    sh "$0" --run "$name" > "$B/logs/$name.log" 2>&1
  fi
  st=$?
  if [ $st -eq 0 ]; then
    [ -s "$B/logs/$name.time" ] || echo "wall $(($(date +%s) - t0)) s" > "$B/logs/$name.time"
    echo "$key" > "$B/stamps/$name"
    echo "$name: done"
  else
    rm -f "$B/logs/$name.time"
    echo "$name: FAILED, see $B/logs/$name.log" >&2
    tail -n 20 "$B/logs/$name.log" >&2
    return 1
  fi
}

init
if [ $run_mode = 1 ]; then
  "step_$step"
  exit $?
fi
mkdir -p "$B/logs" "$B/stamps" || die "cannot create dirs in $B"
case $step in
  genprim) run_step genprim ;;
esac
