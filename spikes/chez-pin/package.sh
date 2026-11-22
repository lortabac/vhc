#!/bin/sh
# Packaging and start-up (P/S07.T02: spec §9.1, §14 item 1). Not in the
# build, not in ci.
# Usage: package.sh SCHEME [SCRATCH [LIBS FUNS]]
#   SCHEME: the Chez binary.
#   SCRATCH: where we write (default build/spikes/chez-pin under the
#   repo root). Everything goes to SCRATCH/package/VERSION, which is
#   removed first. TMPDIR points inside it (for gcc).
#   LIBS FUNS: the program size (default 200 x 300, the spec's).
#   LIBS=4 FUNS=10 is the small mode.
# Environment:
#   MICRO_CPU      if set, run every child on that CPU (taskset -c), as
#                  micro.sh. Off by default.
#   PKG_RUNS       counted rounds of the fast steps (default 5)
#   PKG_LONG_RUNS  counted rounds of compile and vfasl (default 3)
#   PKG_BATCH      runs per timed batch (default 10)
#   PKG_FAST_BATCH runs per batch of concat and embed (default 100):
#                  they take a few ms, and /usr/bin/time has a 10 ms step
# stdout: TSV. H rows first, then rows tag chez value min max unit runs
# note. A row that cannot run on this Chez says n/a (runs 0) and why.
# Exit: 1 if a check fails (a #! run, a standalone run, a wrong value)
# or a step fails, 2 for a bad setup.
# About 30 s in small mode, 3-4 min at full size (Long run). Two runs
# with the same SCRATCH and Chez version remove each other's files.
# Sandbox numbers are relative only (D117).
set -u

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(dirname "$(dirname "$here")")
PKG=$here/package.ss

die() { echo "package.sh: $*" >&2; exit 2; }
bad() { echo "package.sh: $*" >&2; exit 1; }

num() {
  case $2 in
    '' | *[!0-9]*) die "$1 must be a number: $2" ;;
  esac
}

case $# in
  1 | 2 | 4) ;;
  *) die "usage: package.sh SCHEME [SCRATCH [LIBS FUNS]]" ;;
esac
SCHEME=$1
SCRATCH=${2:-$root/build/spikes/chez-pin}
LIBS=${3:-200}
FUNS=${4:-300}
RUNS=${PKG_RUNS:-5}
LONG=${PKG_LONG_RUNS:-3}
B=${PKG_BATCH:-10}
FB=${PKG_FAST_BATCH:-100}
CPU=${MICRO_CPU:-}
num LIBS "$LIBS"
num FUNS "$FUNS"
num PKG_RUNS "$RUNS"
num PKG_LONG_RUNS "$LONG"
num PKG_BATCH "$B"
num PKG_FAST_BATCH "$FB"
[ "$LIBS" -ge 1 ] && [ "$LIBS" -le 1000 ] || die "LIBS must be 1..1000"
[ "$FUNS" -ge 2 ] && [ "$FUNS" -le 100000 ] || die "FUNS must be 2..100000"
[ "$RUNS" -ge 1 ] && [ "$LONG" -ge 1 ] && [ "$B" -ge 1 ] && [ "$FB" -ge 1 ] ||
  die "PKG_RUNS, PKG_LONG_RUNS and the batches must be >= 1"

# Absolute, but symlinks kept: this path goes in the #! line.
case $SCHEME in
  /*) ;;
  *) SCHEME=$(pwd)/$SCHEME ;;
esac
[ -x "$SCHEME" ] || die "not executable: $SCHEME"
case $SCHEME in
  *[[:space:]]*) die "a #! line cannot hold a path with spaces: $SCHEME" ;;
esac
[ -x /usr/bin/time ] || die "no /usr/bin/time"
pin=
if [ -n "$CPU" ]; then
  case $CPU in *[!0-9]*) die "MICRO_CPU must be a CPU number" ;; esac
  command -v taskset > /dev/null || die "MICRO_CPU set but no taskset"
  pin="taskset -c $CPU"
fi

info=$(timeout 60 "$SCHEME" -q --script "$here/package.ss" info) ||
  die "package.ss info failed"
tab=$(printf '\t')
IFS=$tab read -r chez mt threaded <<EOF
$info
EOF
[ -n "$chez" ] && [ -n "$mt" ] || die "bad info: $info"

# The kernel dir: next to the binary (symlinks resolved) if it holds
# petite.boot, else <prefix>/lib/csv<v>/<mt> or lib64 (Fedora).
kdir=
real=$(readlink -f "$SCHEME" 2> /dev/null) || real=
if [ -n "$real" ] && [ -f "$(dirname "$real")/petite.boot" ]; then
  kdir=$(dirname "$real")
else
  prefix=$(dirname "$(dirname "$SCHEME")")
  for l in lib lib64; do
    if [ -f "$prefix/$l/csv$chez/$mt/petite.boot" ]; then
      kdir=$prefix/$l/csv$chez/$mt
      break
    fi
  done
fi
# Embedding needs ld and petite.boot; the standalone also needs the
# static kernel, scheme.h and gcc.
embed=no
embed_why="no petite.boot found"
if [ -n "$kdir" ]; then
  if command -v ld > /dev/null; then embed=yes; else embed_why="no ld"; fi
fi
kernel=no
kernel_why="no libkernel.a/scheme.h in KDIR"
if [ "$embed" = no ]; then
  kernel_why=$embed_why
elif ! command -v gcc > /dev/null; then
  kernel_why="no gcc"
elif [ -f "$kdir/libkernel.a" ] && [ -f "$kdir/liblz4.a" ] &&
  [ -f "$kdir/libz.a" ] && [ -f "$kdir/scheme.h" ]; then
  kernel=yes
fi

hdr="#!$SCHEME --script"
[ "${#hdr}" -le 255 ] || die "#! line over 255 characters: $hdr"

mkdir -p "$SCRATCH" || die "cannot make $SCRATCH"
SCRATCH=$(cd "$SCRATCH" && pwd) || die "bad SCRATCH"
W=$SCRATCH/package/$chez
case $W in
  *[[:space:]]*) die "no spaces in SCRATCH: $W" ;;
  /?*/package/?*) rm -rf -- "$W" ;;
  *) die "bad work dir: $W" ;;
esac
P=$W/prog
T=$W/trivial
I=$W/insp
D=$W/defaults
L=$W/log
mkdir -p "$P" "$T" "$I" "$D" "$L" "$W/tmp" || die "cannot make $W"
TMPDIR=$W/tmp
export TMPDIR

status=0
failed() {
  echo "package.sh: check failed: $*" >&2
  status=1
}

# tm FILE SECS CMD...: CMD under timeout and /usr/bin/time (pinned if
# MICRO_CPU). FILE gets "wall user sys rss_kb" on its last line.
tm() {
  tm_f=$1
  tm_s=$2
  shift 2
  # $pin is empty or "taskset -c N": no quotes, on purpose.
  timeout "$tm_s" /usr/bin/time -f '%e %U %S %M' -o "$tm_f" $pin "$@"
}

# Field N of the last line of a time file.
tfield() { tail -n 1 "$1" | awk -v n="$2" '{ print $n }'; }
# The last line of a time file, appended to the per-step logs.
tlog() {
  tail -n 1 "$1" | awk -v b="$3" -v p="$2" '
    { print $1 / b >> (p ".wall"); print ($2 + $3) / b >> (p ".cpu")
      print $4 >> (p ".rss") }'
}

row() {
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$chez" "$2" "$3" "$4" \
    "$5" "$6" "$7"
}
na() { row "$1" n/a - - "$2" 0 "$3"; }
one() { row "$1" "$2" "$2" "$2" "$3" 1 "$4"; }
passfail() {
  if [ "$2" = 0 ]; then v=pass; else v=fail; fi
  row "$1" "$v" - - - 1 "$3"
}

# srow TAG FILE DIV FMT UNIT NOTE: median, min, max of the numbers in
# FILE (one per line), each divided by DIV.
srow() {
  sort -g "$2" | awk -v tag="$1" -v chez="$chez" -v div="$3" -v fmt="$4" \
    -v unit="$5" -v note="$6" '
    { a[NR] = $1 / div }
    END {
      if (NR == 0) exit 1
      m = NR % 2 ? a[(NR + 1) / 2] : (a[NR / 2] + a[NR / 2 + 1]) / 2
      printf "%s\t%s\t" fmt "\t" fmt "\t" fmt "\t%s\t%d\t%s\n",
        tag, chez, m, a[1], a[NR], unit, NR, note
    }' || bad "no data for $1"
}

# median FILE DIV: the median of FILE's numbers, divided by DIV.
median() {
  sort -g "$1" | awk -v div="$2" '
    { a[NR] = $1 / div }
    END { print NR % 2 ? a[(NR + 1) / 2] : (a[NR / 2] + a[NR / 2 + 1]) / 2 }'
}

size() { wc -c < "$1" | tr -d ' '; }
sizes() { cat "$@" | wc -c | tr -d ' '; }

# ck EXPECT OUT CMD...: CMD a b "c d" exits 13 and prints EXPECT's
# first two lines.
ck() {
  ck_e=$1
  ck_o=$2
  shift 2
  timeout 120 "$@" a b 'c d' > "$ck_o" 2>&1
  [ $? -eq 13 ] && [ "$(head -n 2 "$ck_o")" = "$(head -n 2 "$ck_e")" ]
}

# Loops for the batches. Each runs its command N times and stops at
# the first failure.
LOOP='n=$1; shift; i=0
while [ "$i" -lt "$n" ]; do "$@" || exit 1; i=$((i + 1)); done'
# CONCAT N OUT HEADER FILE...: the #! file.
CONCAT='n=$1; out=$2; h=$3; shift 3; i=0
while [ "$i" -lt "$n" ]; do
  { printf "%s\n" "$h"; cat "$@"; } > "$out" || exit 1; i=$((i + 1))
done'
# START N OUT CMD...: CMD a b "c d" must exit 13; stdout appended to OUT.
START='n=$1; out=$2; shift 2; i=0
while [ "$i" -lt "$n" ]; do
  "$@" a b "c d" >> "$out" 2>&1; [ $? -eq 13 ] || exit 1; i=$((i + 1))
done'

printf 'H\tchez\t%s\n' "$chez"
printf 'H\tdate\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
printf 'H\tbinary\t%s\n' "$SCHEME"
printf 'H\tthreaded\t%s\n' "$threaded"
printf 'H\tcpu\t%s\n' "${CPU:-any}"
printf 'H\tlibs\t%s\n' "$LIBS"
printf 'H\tfuns\t%s\n' "$FUNS"
printf 'H\tkdir\t%s\n' "${kdir:-none}"
printf 'H\tkernel\t%s\n' "$kernel"
printf 'H\tbatch\t%s\n' "$B"
printf 'H\tfast-batch\t%s\n' "$FB"
printf 'H\truns\t%s\n' "$RUNS"
printf 'H\tlong-runs\t%s\n' "$LONG"

# 1. Generate.
tm "$L/gen.time" 600 "$SCHEME" -q --script "$here/gen-program.ss" \
  "$LIBS" "$FUNS" "$P" || bad "gen-program failed"
one pkg.gen "$(tfield "$L/gen.time" 1)" s "gen-program.ss, $LIBS x $FUNS"
timeout 60 "$SCHEME" -q --script "$here/gen-program.ss" 0 0 "$T" ||
  bad "gen-program (trivial) failed"
libs_so=$(i=0; while [ "$i" -lt "$LIBS" ]; do
  printf '%s/l%03d.so\n' "$P" "$i"; i=$((i + 1)); done)

# 2. Compile: one warm-up process, then LONG fresh ones.
i=0
while [ "$i" -le "$LONG" ]; do
  tm "$L/c.time" 1200 "$SCHEME" -q --script "$PKG" compile "$P" "$LIBS" \
    "$L/c.ns" > "$L/compile.log" 2>&1 || bad "compile failed (see $L/compile.log)"
  if [ "$i" -gt 0 ]; then
    cat "$L/c.ns" >> "$L/compile.ns"
    tlog "$L/c.time" "$L/compile" 1
  fi
  i=$((i + 1))
done
srow pkg.compile "$L/compile.ns" 1e9 %.3f s \
  "in-process: compile-library x $LIBS, run, main, boot-main"
srow pkg.compile-process "$L/compile.wall" 1 %.2f s "whole process, wall"
srow pkg.compile-cpu "$L/compile.cpu" 1 %.2f s "whole process, user + sys"
srow pkg.compile-rss "$L/compile.rss" 1 %d KiB "max RSS"
timeout 600 "$SCHEME" -q --script "$PKG" compile "$T" 0 "$L/t.ns" \
  > "$L/compile-trivial.log" 2>&1 || bad "compile (trivial) failed"

# 3. Sizes. $libs_so: no spaces in our paths, no quotes on purpose.
obj=$(sizes $libs_so)
row size.objects "$obj" "$obj" "$obj" bytes 1 \
  "sum of the $LIBS library .so; spec 7.4 MB (10.3)"
all=$(sizes $libs_so "$P/run.so" "$P/main.so")
row size.objects-all "$all" "$all" "$all" bytes 1 "libraries + run + main"
if [ "$LIBS" = 200 ] && [ "$FUNS" = 300 ]; then
  if [ "$obj" -ge 7000000 ] && [ "$obj" -le 7800000 ]; then
    v=pass
  else
    v=fail
    echo "package.sh: warning: size.objects $obj not in 7.0-7.8e6" >&2
  fi
  row check.size "$v" - - - 1 "size.objects in 7.0-7.8e6 bytes (warning only)"
else
  na check.size - "only at 200 x 300"
fi

# 4. Concatenation into the #! file.
i=0
while [ "$i" -le "$RUNS" ]; do
  tm "$L/x.time" 600 sh -c "$CONCAT" sh "$FB" "$P/prog-dev" "$hdr" \
    $libs_so "$P/run.so" "$P/main.so" || bad "concatenation failed"
  [ "$i" -gt 0 ] && tlog "$L/x.time" "$L/concat" "$FB"
  i=$((i + 1))
done
srow pkg.concat "$L/concat.wall" 1 %.5f s \
  "printf + cat, per run; spec 0.007 s (10.3)"
srow pkg.concat-rss "$L/concat.rss" 1 %d KiB "max RSS"
chmod +x "$P/prog-dev"
v=$(size "$P/prog-dev")
row size.dev "$v" "$v" "$v" bytes 1 "the #! file"
{ printf '%s\n' "$hdr"; cat "$T/run.so" "$T/main.so"; } > "$T/prog-dev"
chmod +x "$T/prog-dev"

# 5. The #! checks (§9.1, D86).
ck "$P/expect" "$L/shebang.out" "$P/prog-dev"
r=$?
[ $r = 0 ] || failed "#! --script run (see $L/shebang.out)"
passfail pkg.shebang $r "args and exit code passed through; #! line ${#hdr} chars"
{ printf '#!%s --program\n' "$SCHEME"; tail -n +2 "$P/prog-dev"; } \
  > "$P/prog-program"
chmod +x "$P/prog-program"
ck "$P/expect" "$L/program.out" "$P/prog-program"
r=$?
[ $r = 0 ] || failed "#! --program run (see $L/program.out)"
passfail pkg.shebang-program $r "the same with --program"

# 6. make-boot-file: in-process (what vhc will do), then one whole
# process per round (one make-boot-file each), the old number's
# likely reading.
tm "$L/b.time" 600 "$SCHEME" -q --script "$PKG" boot "$P" "$LIBS" "$RUNS" \
  "$L/boot.ns" > "$L/boot.log" 2>&1 || bad "make-boot-file failed"
srow pkg.boot-file "$L/boot.ns" 1e6 %.3f ms \
  "in-process make-boot-file; spec 0.050 s (10.3)"
one pkg.boot-file-rss "$(tfield "$L/b.time" 4)" KiB "max RSS of the process"
i=0
while [ "$i" -le "$RUNS" ]; do
  tm "$L/bp.time" 600 "$SCHEME" -q --script "$PKG" boot "$P" "$LIBS" 0 \
    "$L/bp.ns" > "$L/boot.log" 2>&1 || bad "make-boot-file failed"
  [ "$i" -gt 0 ] && tlog "$L/bp.time" "$L/boot-process" 1
  i=$((i + 1))
done
srow pkg.boot-file-process "$L/boot-process.wall" 1 %.3f s \
  "a scheme process doing one make-boot-file, wall"
v=$(size "$P/prog.boot")
row size.boot "$v" "$v" "$v" bytes 1 "prog.boot"
timeout 600 "$SCHEME" -q --script "$PKG" boot "$T" 0 0 "$L/t.ns" \
  > "$L/boot-trivial.log" 2>&1 || bad "make-boot-file (trivial) failed"

# 7. Embedding: ld -r -b binary, in the boot files' directory (the
# symbol names come from the paths).
if [ "$embed" = yes ]; then
  for d in "$P" "$T"; do
    cp "$kdir/petite.boot" "$d/" || bad "cp petite.boot"
  done
  i=0
  while [ "$i" -le "$RUNS" ]; do
    (cd "$P" && tm "$L/e.time" 600 sh -c "$LOOP" sh "$FB" \
      ld -r -b binary -o boots.o petite.boot prog.boot) || bad "ld failed"
    [ "$i" -gt 0 ] && tlog "$L/e.time" "$L/embed" "$FB"
    i=$((i + 1))
  done
  srow pkg.embed "$L/embed.wall" 1 %.5f s \
    "ld -r -b binary, per run; spec 0.010 s (10.3)"
  srow pkg.embed-rss "$L/embed.rss" 1 %d KiB "max RSS"
  (cd "$T" && timeout 60 ld -r -b binary -o boots.o petite.boot prog.boot) ||
    bad "ld (trivial) failed"
else
  na pkg.embed s "$embed_why"
  na pkg.embed-rss KiB "$embed_why"
fi

# 8-10. The prebuilt C main, the link, the standalone check.
# link_exe OUT BOOTS.O: -rdynamic so foreign-entry finds symbols in the
# executable (§9.1).
link_exe() {
  timeout 600 gcc -o "$1" "$W/main.o" "$2" "$kdir/libkernel.a" "$kdir/liblz4.a" \
    "$kdir/libz.a" -lncurses -ltinfo -lm -ldl -lpthread -rdynamic
}
if [ "$kernel" = yes ]; then
  tm "$L/m.time" 120 gcc -O2 -c -I"$kdir" -o "$W/main.o" \
    "$here/standalone-main.c" || bad "gcc standalone-main.c failed"
  one pkg.cmain "$(tfield "$L/m.time" 1)" s \
    "gcc -O2 -c standalone-main.c, once (prebuilt, not in pkg.standalone)"
  i=0
  while [ "$i" -le "$RUNS" ]; do
    # The same command as link_exe (a function cannot run under sh -c).
    (cd "$P" && tm "$L/l.time" 600 sh -c "$LOOP" sh "$B" \
      gcc -o standalone "$W/main.o" boots.o "$kdir/libkernel.a" \
      "$kdir/liblz4.a" "$kdir/libz.a" -lncurses -ltinfo -lm -ldl -lpthread \
      -rdynamic) || bad "link failed"
    [ "$i" -gt 0 ] && tlog "$L/l.time" "$L/link" "$B"
    i=$((i + 1))
  done
  srow pkg.link "$L/link.wall" 1 %.4f s \
    "gcc link, per run; spec 0.044 s (10.3)"
  srow pkg.link-rss "$L/link.rss" 1 %d KiB "max RSS"
  v=$(size "$P/standalone")
  row size.standalone "$v" "$v" "$v" bytes 1 "normal kernel, not curses-free"
  # The sum of the three medians.
  me=$(median "$L/embed.wall" 1)
  ml=$(median "$L/link.wall" 1)
  v=$(awk -v a="$(median "$L/boot.ns" 1e9)" -v b="$me" -v c="$ml" \
    'BEGIN { printf "%.4f", a + b + c }')
  row pkg.standalone "$v" - - s 1 \
    "boot-file + embed + link medians; spec 0.104 s (10.3)"
  v=$(awk -v a="$(median "$L/boot-process.wall" 1)" -v b="$me" -v c="$ml" \
    'BEGIN { printf "%.4f", a + b + c }')
  row pkg.standalone-process "$v" - - s 1 \
    "the same with pkg.boot-file-process"
  ck "$P/expect" "$L/standalone.out" "$P/standalone"
  r=$?
  [ $r = 0 ] || failed "standalone run (see $L/standalone.out)"
  passfail pkg.standalone-check $r "args and exit code passed through"
  link_exe "$T/standalone" "$T/boots.o" || bad "link (trivial) failed"
else
  for t in pkg.cmain pkg.link; do na $t s "$kernel_why"; done
  na pkg.link-rss KiB "$kernel_why"
  na size.standalone bytes "$kernel_why"
  na pkg.standalone s "$kernel_why"
  na pkg.standalone-process s "$kernel_why"
  na pkg.standalone-check - "$kernel_why"
fi

# 11. vfasl, in-process; then a standalone with the vfasl boot file.
tm "$L/v.time" 1200 "$SCHEME" -q --script "$PKG" vfasl "$P" "$LONG" \
  "$L/vfasl.ns" > "$L/vfasl.log" 2>&1 || bad "vfasl-convert-file failed"
srow pkg.vfasl "$L/vfasl.ns" 1e9 %.3f s \
  "in-process vfasl-convert-file; spec 12.7 s (10.3)"
one pkg.vfasl-rss "$(tfield "$L/v.time" 4)" KiB "max RSS of the process"
v=$(size "$P/prog-vf.boot")
row size.vfasl-boot "$v" "$v" "$v" bytes 1 "prog-vf.boot; spec 63 MB (10.3)"
if [ "$kernel" = yes ]; then
  mkdir -p "$P/vf" || bad "mkdir"
  cp "$kdir/petite.boot" "$P/vf/" && cp "$P/prog-vf.boot" "$P/vf/prog.boot" ||
    bad "cp"
  (cd "$P/vf" && timeout 60 ld -r -b binary -o boots.o petite.boot prog.boot) ||
    bad "ld (vfasl) failed"
  link_exe "$P/vf/standalone" "$P/vf/boots.o" || bad "link (vfasl) failed"
fi

# variant NAME MODE DIR NOTE: the program compiled in DIR by package.ss
# MODE, its boot file and its vfasl. Do other settings explain the old
# 12.7 s / 63 MB?
variant() {
  vn=$1
  vd=$3
  cp "$P"/*.ss "$vd/" || bad "cp"
  timeout 1200 "$SCHEME" -q --script "$PKG" "$2" "$vd" "$LIBS" "$L/$vn.ns" \
    > "$L/compile-$vn.log" 2>&1 || bad "compile ($vn) failed"
  timeout 600 "$SCHEME" -q --script "$PKG" boot "$vd" "$LIBS" 0 "$L/$vn.ns" \
    > "$L/boot-$vn.log" 2>&1 || bad "make-boot-file ($vn) failed"
  tm "$L/v-$vn.time" 1200 "$SCHEME" -q --script "$PKG" vfasl "$vd" "$LONG" \
    "$L/vfasl-$vn.ns" > "$L/vfasl-$vn.log" 2>&1 ||
    bad "vfasl-convert-file ($vn) failed"
  srow "pkg.vfasl-$vn" "$L/vfasl-$vn.ns" 1e9 %.3f s "as pkg.vfasl, $4"
  one "pkg.vfasl-$vn-rss" "$(tfield "$L/v-$vn.time" 4)" KiB \
    "max RSS of the process"
  v=$(cd "$vd" && sizes l[0-9][0-9][0-9].so)
  row "size.objects-$vn" "$v" "$v" "$v" bytes 1 "as size.objects, $4"
  v=$(size "$vd/prog.boot")
  row "size.boot-$vn" "$v" "$v" "$v" bytes 1 "as size.boot"
  v=$(size "$vd/prog-vf.boot")
  row "size.vfasl-$vn-boot" "$v" "$v" "$v" bytes 1 "as size.vfasl-boot"
  ck "$P/expect" "$L/$vn.out" "$SCHEME" -b "$vd/prog-vf.boot"
  r=$?
  [ $r = 0 ] || failed "vfasl boot ($vn) (see $L/$vn.out)"
  passfail "pkg.vfasl-$vn-check" $r "scheme -b on it runs"
}
variant inspector compile-inspector "$I" "inspector information on"
variant defaults compile-defaults "$D" \
  "Chez's default settings (optimize-level 0, inspector information)"

# 12. Start-ups. Rows: name, then the command. The standalone ones
# need the kernel.
starts="trivial-dev trivial-boot trivial-standalone dev boot standalone"
starts="$starts boot-vfasl standalone-vfasl"
start_cmd() {
  case $1 in
    trivial-dev) set -- "$T/prog-dev" ;;
    trivial-boot) set -- "$SCHEME" -b "$T/prog.boot" ;;
    trivial-standalone) set -- "$T/standalone" ;;
    dev) set -- "$P/prog-dev" ;;
    boot) set -- "$SCHEME" -b "$P/prog.boot" ;;
    standalone) set -- "$P/standalone" ;;
    boot-vfasl) set -- "$SCHEME" -b "$P/prog-vf.boot" ;;
    standalone-vfasl) set -- "$P/vf/standalone" ;;
  esac
  tm "$L/s.time" 600 sh -c "$START" sh "$B" "$out" "$@"
}
can_run() {
  case $1 in
    *standalone*) [ "$kernel" = yes ] ;;
    *) true ;;
  esac
}
bad_start=
i=0
while [ "$i" -le "$RUNS" ]; do
  for s in $starts; do
    can_run "$s" || continue
    if [ "$i" = 0 ]; then out=$L/start-$s.warm; else out=$L/start-$s.out; fi
    if start_cmd "$s"; then
      [ "$i" -gt 0 ] && tlog "$L/s.time" "$L/start-$s" "$B"
    else
      bad_start="$bad_start $s"
    fi
  done
  i=$((i + 1))
done
for s in $starts; do
  if ! can_run "$s"; then
    na "start.$s" s "$kernel_why"
    na "start.$s-entry" ms "$kernel_why"
    na "start.$s-rss" KiB "$kernel_why"
    continue
  fi
  case " $bad_start " in
    *" $s "*)
      failed "start.$s: a run did not exit 13 (see $L/start-$s.out)"
      for x in "" -entry -rss; do
        row "start.$s$x" fail - - - 0 "a run did not exit 13"
      done
      continue
      ;;
  esac
  case $s in
    trivial-*) e=$T/expect ;;
    *) e=$P/expect ;;
  esac
  want=$(sed -n 2p "$e")
  got=$(grep '^value ' "$L/start-$s.out" | sort -u)
  [ "$got" = "$want" ] || failed "start.$s: printed '$got', want '$want'"
  case $s in
    trivial-*) note="spec 0.02-0.04 s (10.3)" ;;
    dev | standalone) note="spec 0.4 s (10.3); H10 budget 0.5 s" ;;
    boot) note="petite + program heap; spec 0.4 s (10.3)" ;;
    *) note="spec 0.23 s (10.3)" ;;
  esac
  srow "start.$s" "$L/start-$s.wall" 1 %.4f s "whole process, per run; $note"
  sed -n 's/^entry-ms \([0-9]*\).*/\1/p' "$L/start-$s.out" > "$L/start-$s.entry"
  srow "start.$s-entry" "$L/start-$s.entry" 1 %d ms "(real-time) at main's entry (D100)"
  srow "start.$s-rss" "$L/start-$s.rss" 1 %d KiB "max RSS of a run"
done

exit $status
