#!/bin/sh
# Builds a scratch "trunk root" F for spike S2 (S07.T04b): a fake
# checkout outside the repo with its own runtime and tool objects and
# its own trunk objects, so a variant runtime (profiled, level 3,
# another body) never touches build/, the trunk objects or the store.
# Used by profile.sh, and by T06-T08 for their variants. See
# README.md, "Trunk root".
#
# Usage: trunk-root.sh SCHEME F [--profile] [--level N]
#                      [--runtime-src DIR] [--build-wrapper FILE]
#   SCHEME   the Chez binary (absolute)
#   F        absolute dir outside the repo: empty, or a root made by
#            this script (it has F/s2-root). Wiped and built again,
#            unless it is current (below).
#   --profile        the runtime pass compiles with Chez's source
#                    profiler (compile-profile 'source), and F/scheme
#                    runs every --script under prof-launch.ss, so the
#                    trunk objects and programs count the runtime code
#                    inlined into them; F's vhc-backend writes plain
#                    fasl, not vfasl (vfasl drops the counters),
#                    and passes its forms through prof-launch.ss's
#                    s2-gen-forms (profile.sh --gen)
#   --level N        the runtime pass's optimize-level (2 or 3;
#                    default 2). The tools stay at 2.
#   --runtime-src DIR  copied over F/vhc after the repo's vhc/ (e.g.
#                    DIR/runtime/primops-int.sls)
#   --build-wrapper FILE  a program run instead of build-prof.ss for
#                    the runtime pass. It gets S2_BUILD_SS (the path of
#                    tools/build.ss) and S2_PROFILE in its env and must
#                    end with (load-program build.ss), as build-prof.ss.
# Env: BOOT_DIR (the boot store, absolute, required), GHC (default
#   ghc), S2_ROOT_FORCE=1 (build even if current).
#
# F gets: scheme (the SCHEME to use with this root: the real binary,
# or with --profile a wrapper, see prof-launch.ss), vhc/ (a copy),
# symlinks bin tools tests overlay to the repo, build/.toolchain (a
# copy), build/gen (a copy, objects dropped), build/plugin (a symlink
# to the repo's), build/obj, build/ychr-rt, trunk-obj/ (the store's
# packages, make trunk-build's job), trunk-work/, log/, s2-root
# (ours), s2-root.done (the key, at the end). So F/tools/trunk-hc.sh
# with SCHEME=F/scheme and TRUNK_OBJ=F/trunk-obj builds programs
# against F's runtime.
# Current: F/s2-root.done equals the key of this call. The key: the
# options, the repo path, Chez (version, path, sha256 of the binary
# and its boot files), BOOT_DIR and the store's stamps, the sha256 of
# vhc/, tools/, bin/, tests/*.sls, build/.toolchain, build/gen/ychr,
# YCHR's scheme/, the plugin, the spike's files, DIR and FILE. Then
# nothing is done.
# Time: about 1 min (41-52 s here), peak RSS about 2.3-2.5 GB
# (ghc-internal).
# The no-new-files guard of spikes/m2-bench/common.sh runs on every
# exit path after the wipe: nothing in the repo may change.
# Exit 0 ok, 2 anything else (bad setup, a build failure,
# trunk-build.ss status not 0).
set -u
LC_ALL=C
export LC_ALL

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$(CDPATH= cd -- "$HERE/../m2-bench" && pwd -P)
. "$M2_BENCH/common.sh"

die() {
  echo "trunk-root.sh: $*" >&2
  exit 2
}

usage="usage: trunk-root.sh SCHEME F [--profile] [--level N] [--runtime-src DIR]"
usage="$usage [--build-wrapper FILE]"
[ $# -ge 2 ] || die "$usage"
SCHEME=$1
F=$2
shift 2
profile=0
level=2
rtsrc=
wrapper=
while [ $# -gt 0 ]; do
  case $1 in
    --profile) profile=1; shift ;;
    --level)
      [ $# -ge 2 ] || die "--level wants a value"
      level=$2; shift 2 ;;
    --runtime-src)
      [ $# -ge 2 ] || die "--runtime-src wants a dir"
      rtsrc=$2; shift 2 ;;
    --build-wrapper)
      [ $# -ge 2 ] || die "--build-wrapper wants a file"
      wrapper=$2; shift 2 ;;
    *) die "unknown option: $1" ;;
  esac
done
case $level in
  2|3) ;;
  *) die "--level must be 2 or 3: $level" ;;
esac
case $SCHEME in
  /*) ;;
  *) die "SCHEME must be an absolute path: $SCHEME" ;;
esac
[ -x "$SCHEME" ] || die "not executable: $SCHEME"
# F/scheme quotes it.
case $SCHEME in
  *[\ :\;\'\"\\]*) die "SCHEME has a bad char: $SCHEME" ;;
esac
for v in "BOOT_DIR=${BOOT_DIR:-}" "--runtime-src=$rtsrc" "--build-wrapper=$wrapper"; do
  case ${v#*=} in
    ''|/*) ;;
    *) die "${v%%=*} must be absolute: ${v#*=}" ;;
  esac
done
[ -n "${BOOT_DIR:-}" ] || die "BOOT_DIR is not set (the boot store, absolute)"
case $BOOT_DIR in
  *[\ :\;\'\"\\]*) die "BOOT_DIR has a bad char: $BOOT_DIR" ;;
esac
[ -d "$BOOT_DIR/core" ] || die "no $BOOT_DIR/core"
[ -z "$rtsrc" ] || [ -d "$rtsrc" ] || die "no such dir: $rtsrc"
[ -z "$wrapper" ] || [ -f "$wrapper" ] || die "no such file: $wrapper"
TC=$M2_ROOT/build/.toolchain
[ -f "$TC" ] || die "no build: run make build"
[ -s "$M2_ROOT/build/plugin/libvhc-export.so" ] || die "no plugin: run make plugin"
[ -d "$M2_ROOT/build/gen" ] || die "no build/gen: run make build"
YCHR_DIR=$(sed -n 's/^ychr dir: //p' "$TC" | head -n 1)
[ -n "$YCHR_DIR" ] || die "$TC: no ychr dir line"
command -v sha256sum > /dev/null || die "no sha256sum"
command -v timeout > /dev/null || die "no timeout"
m2_check_dir "$F" F
CHEZ=$(timeout 30 "$SCHEME" --version 2>&1) || die "$SCHEME --version failed"
# The real binary and its boot files (next to it), for the key.
chez_bin=$(readlink -f "$SCHEME") || die "cannot resolve $SCHEME"

# The key: what the root is built from.
sha_tree() {
  (cd "$1" && find . -type f -print | sort | xargs sha256sum) | sha256sum | cut -c 1-64
}
key=$({
  echo "s2-trunk-root profile $profile level $level chez $CHEZ"
  echo "scheme $SCHEME"
  echo "repo $M2_ROOT"
  sha256sum "$chez_bin" "$(dirname "$chez_bin")"/*.boot
  echo "ychr $(sha_tree "$YCHR_DIR/scheme")"
  echo "gen-ychr $(sha_tree "$M2_ROOT/build/gen/ychr")"
  echo "boot $BOOT_DIR"
  echo "runtime-src ${rtsrc:-none} build-wrapper ${wrapper:-none}"
  cat "$BOOT_DIR"/stamps/* 2> /dev/null
  echo "vhc $(sha_tree "$M2_ROOT/vhc")"
  echo "tools $(sha_tree "$M2_ROOT/tools")"
  echo "bin $(sha_tree "$M2_ROOT/bin")"
  (cd "$M2_ROOT" && sha256sum tests/*.sls build/.toolchain build/plugin/libvhc-export.so \
     "$HERE/build-prof.ss" "$HERE/prof-launch.ss" "$HERE/trunk-root.sh")
  [ -z "$rtsrc" ] || echo "rtsrc $(sha_tree "$rtsrc")"
  [ -z "$wrapper" ] || sha256sum "$wrapper"
}) || die "cannot compute the key"

if [ -f "$F/s2-root" ]; then
  if [ "${S2_ROOT_FORCE:-}" != 1 ] && [ -f "$F/s2-root.done" ] &&
       [ "$(cat "$F/s2-root.done")" = "$key" ]; then
    echo "trunk-root.sh: $F is current" >&2
    exit 0
  fi
  find "$F" -mindepth 1 -maxdepth 1 -exec rm -rf {} + || die "cannot wipe $F"
elif [ -n "$(ls -A "$F")" ]; then
  die "F is not empty and has no s2-root, not ours: $F"
fi
echo "s2-trunk-root" > "$F/s2-root" || die "cannot write $F/s2-root"
# The guard's start file lives in F.
SCRATCH=$F
m2_guard_start
finish() {
  fin_rc=$?
  trap - EXIT
  ( m2_guard_check ) || fin_rc=2
  exit $fin_rc
}
trap finish EXIT
LOG=$F/log
mkdir -p "$LOG" "$F/build/obj" "$F/build/ychr-rt" || die "cannot make dirs in $F"

# The fake checkout. vhc/ is a copy: Chez prunes and compiles by
# source path, and the runtime's source paths are what the profile
# names.
cp -R "$M2_ROOT/vhc" "$F/vhc" || die "cannot copy vhc/"
if [ -n "$rtsrc" ]; then
  cp -R "$rtsrc/." "$F/vhc/" || die "cannot copy $rtsrc"
fi
# With --profile, F's vhc-backend writes plain fasl objects, not
# vfasl: Chez registers a code object's profile counters only when it
# reads plain fasl (c/fasl.c), so counts inlined into vfasl code are
# lost. The edit is in F's copy of write-object! only.
if [ $profile -eq 1 ]; then
  mf=$F/vhc/backend/main.sls
  # The third edit (T08): the forms go through s2-gen-forms when
  # prof-launch.ss defined it (S2_GEN_PROFILE=1: annotated forms, so
  # the generated code gets counters too).
  ctp='(call-with-binary-output-file tmp (lambda (port) (compile-to-port forms port))))'
  gen="(let ([g (and (top-level-bound? 's2-gen-forms) (top-level-value 's2-gen-forms))])"
  gen="$gen (if g (g forms path) forms))"
  [ "$(grep -c '^      (vfasl-convert-file tmp path none))$' "$mf")" = 1 ] &&
    [ "$(grep -c '^    (delete-file tmp))$' "$mf")" = 1 ] &&
    [ "$(grep -cF "      $ctp" "$mf")" = 1 ] ||
    die "write-object! in vhc/backend/main.sls changed: fix the plain fasl edit"
  sed -e 's/^      (vfasl-convert-file tmp path none))$/      (void))/' \
      -e 's/^    (delete-file tmp))$/    (rename-file tmp path))/' \
      -e "s/(compile-to-port forms port)/(compile-to-port $gen port)/" "$mf" > "$mf.new" &&
    mv "$mf.new" "$mf" || die "cannot edit $mf"
  [ "$(grep -c "(compile-to-port (let (\[g " "$mf")" = 1 ] ||
    die "the s2-gen-forms edit of $mf did not take"
fi
for d in bin tools tests overlay; do
  ln -s "$M2_ROOT/$d" "$F/$d" || die "cannot link $d"
done
cp "$TC" "$F/build/.toolchain" || die "cannot copy .toolchain"
cp -R "$M2_ROOT/build/gen" "$F/build/gen" || die "cannot copy build/gen"
# Objects are made again here, against F's runtime and YCHR objects.
find "$F/build/gen" -name '*.so' -exec rm -f {} + || die "cannot clean build/gen"
ln -s "$M2_ROOT/build/plugin" "$F/build/plugin" || die "cannot link build/plugin"
(cd "$F" && sh tools/rts-config.sh internal build/gen/vhc/runtime/config.sls &&
   sh tools/rts-platform.sh "$BOOT_DIR" build/gen/vhc/runtime/platform.sls) \
  > "$LOG/gen.log" 2>&1 || die "rts-config or rts-platform failed, see $LOG/gen.log"

# F/scheme: with --profile, "--script FILE ARG..." goes through
# prof-launch.ss; anything else goes to Chez as is.
if [ $profile -eq 1 ]; then
  {
    echo '#!/bin/sh'
    echo '# Chez with the source profiler on for --script runs (trunk-root.sh).'
    echo 'if [ "${1:-}" = --script ]; then'
    echo '  shift'
    echo "  exec '$SCHEME' --script '$HERE/prof-launch.ss' \"\$@\""
    echo 'fi'
    echo "exec '$SCHEME' \"\$@\""
  } > "$F/scheme" && chmod 755 "$F/scheme" || die "cannot write $F/scheme"
else
  ln -s "$SCHEME" "$F/scheme" || die "cannot link $F/scheme"
fi

L="$F::$F/build/obj:$F/build/gen:$YCHR_DIR/scheme::$F/build/ychr-rt"
cd "$F" || die "cannot enter $F"

# Pass 1: the runtime, profiled or not, at level N.
prog=${wrapper:-$HERE/build-prof.ss}
S2_BUILD_SS=$F/tools/build.ss S2_PROFILE=$profile VHC_OBJ_DIR=$F/build/obj \
  timeout -k 10 900 "$SCHEME" --libdirs "$L" --libexts .sls \
  --compile-imported-libraries --optimize-level "$level" \
  --program "$prog" vhc/runtime.sls vhc/runtime/*.sls \
  > "$LOG/runtime.log" 2>&1 || die "runtime pass failed, see $LOG/runtime.log"
# Pass 2: the tools trunk-hc and trunk-build need, plain, at level 2.
# Chez compiles only what is missing or old: the runtime objects stay.
# Checked: their mtimes must not change.
rt_times() {
  find "$F/build/obj/vhc/runtime.so" "$F/build/obj/vhc/runtime" \
    "$F/build/gen/vhc/runtime" -name '*.so' -exec stat -c '%n %y' {} + | sort
}
rt_times > "$LOG/runtime.times" || die "cannot list the runtime objects"
VHC_OBJ_DIR=$F/build/obj \
  timeout -k 10 1800 "$SCHEME" --libdirs "$L" --libexts .sls \
  --compile-imported-libraries --optimize-level 2 \
  --program tools/build.ss vhc/backend/main.sls vhc/backend/link.sls \
  vhc/backend/run.sls vhc/cli.sls tests/trunk.sls tests/unit-util.sls tests/run-hs.sls \
  > "$LOG/tools.log" 2>&1 || die "tools pass failed, see $LOG/tools.log"
[ -f "$F/build/obj/vhc/runtime.so" ] || die "no $F/build/obj/vhc/runtime.so"
rt_times | cmp -s - "$LOG/runtime.times" ||
  die "the tools pass rebuilt runtime objects (see $LOG/runtime.times)"
[ -f "$F/build/obj/vhc/backend/main.so" ] || die "no $F/build/obj/vhc/backend/main.so"

# The trunk objects, as make trunk-build, from F: trunk-build.ss runs
# bin/vhc-backend from its cwd, so F's objects compile them.
SCHEME=$F/scheme TIMEOUT="timeout -k 10" GHC=${GHC:-ghc} \
  VHC_PLUGIN=$F/build/plugin/libvhc-export.so \
  timeout -k 10 3600 "$SCHEME" --libdirs "$L" --libexts .sls \
  --program tools/trunk-build.ss "$BOOT_DIR/core" "$F/trunk-obj" "$F/trunk-work" \
  > "$LOG/trunk-build.log" 2>&1
st=$?
[ $st -eq 0 ] || die "trunk-build.ss status $st, see $LOG/trunk-build.log"

echo "$key" > "$F/s2-root.done" || die "cannot write $F/s2-root.done"
exit 0
