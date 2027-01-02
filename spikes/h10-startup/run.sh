#!/bin/sh
# H10: start-up of a hello-world executable (S07.T05, spec §14 item 1,
# D99, D100, D117). Not in the build, not in ci. See README.md.
# M4/S07 added ConcHello (one forkIO and an MVar; it also names
# forkOS, so the closure has Conc.Bound) and the closure-conc-bound
# rows.
#
# Usage: run.sh [--quick] SCHEME R
#   SCHEME  the Chez binary (absolute)
#   R       absolute dir outside the repo; we write only there:
#           src/ build/ (exes, trunk-hc and ghc outputs) rt/ vobj*/
#           (the vfasl mirror trees) out/ (stats, walks, plans)
#   --quick 5 runs, 1 build, vfasl on the closure only. The full run
#           is 20 runs, 5 builds, the whole tree. R must be fresh (no
#           vobj* in it).
# Env (absolute paths):
#   BOOT_DIR   the boot store (required)
#   TRUNK_OBJ  the objects of make trunk-build (required). Never
#              written: the vfasl trees are mirrors with symlinks.
#   GHC        the 9.14.1 compiler (default ghc)
#   BENCH_CPU  pins to that CPU: the runs, the D117 builds (through
#              wrappers for scheme and ghc), the walks, plan.ss, the
#              vfasl conversions, cat. Not pinned: the builds of step 2,
#              the store check at setup.
#   H10_GROUPA a dir with a group A program (bench/a/PROG, read only,
#              copied to R). Quick or full. Built with trunk-hc and
#              ghc -O1 as bench-suite does (hc-opts, Main.hs or
#              Main.lhs), run in norm mode (args, stdin, expected/).
#              GA_RUNS rounds: 2 quick, 5 full.
#   The store (TRUNK_OBJ) may be plain fasl or vfasl (S07.T05b: the
#   backend writes vfasl). store-kind.ss tells; H row store-kind. On a
#   vfasl store there is no conversion, and no *.vfasl* exe, row or
#   link-vfasl/ratio-vfasl* row: the *.vhc rows measure the vfasl
#   objects.
# stdout: TSV. H rows, then rows: TAG CHEZ MEDIAN MIN MAX UNIT N NOTE
# (the chez-pin format). Exit 0 ok, 1 wrong output, 2 anything else
# (setup, a failed build or step, a timeout, a missing value). Needs
# GNU tools (cp -s, find -xtype, date %N).
set -u
LC_ALL=C
export LC_ALL
unset CABAL_DIR

H10=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$(CDPATH= cd -- "$H10/../m2-bench" && pwd -P)
. "$M2_BENCH/common.sh"

M2_QUICK=0
if [ "${1:-}" = --quick ]; then
  M2_QUICK=1
  shift
fi
[ $# -eq 2 ] || m2_die "usage: run.sh [--quick] SCHEME R"
m2_init "$1" "$2"
m2_guard_start

# The guard runs on every exit path, with the exit status kept.
finish() {
  fin_rc=$?
  trap - EXIT
  ( m2_guard_check ) || fin_rc=2
  exit $fin_rc
}
trap finish EXIT

R=$SCRATCH
O=$R/out
B=$R/build
SRC=$R/src
# A reused R would hold old mirror trees.
for old in "$R"/vobj*; do
  [ ! -e "$old" ] || m2_die "R is not fresh: $old exists"
done
mkdir -p "$B" "$SRC" "$R/rt" "$O/bin" || m2_die "cannot make dirs under $R"
if [ $M2_QUICK -eq 1 ]; then
  RUNS=5 BUILDS=1
else
  RUNS=20 BUILDS=5
fi

# The store dirs: absolute, and there.
: "${BOOT_DIR:?}" "${TRUNK_OBJ:?}"
case $BOOT_DIR in /*) ;; *) m2_die "BOOT_DIR must be absolute" ;; esac
case $TRUNK_OBJ in /*) ;; *) m2_die "TRUNK_OBJ must be absolute" ;; esac
[ -d "$BOOT_DIR/core" ] || m2_die "no $BOOT_DIR/core"
[ -d "$TRUNK_OBJ" ] || m2_die "no TRUNK_OBJ dir $TRUNK_OBJ"
[ -f "$M2_ROOT/build/.toolchain" ] || m2_die "no build: run make build"
GHC=${GHC:-ghc}
ghc_version=$("$GHC" --numeric-version 2>/dev/null) || ghc_version=
[ "$ghc_version" = 9.14.1 ] || m2_die "GHC $GHC is ${ghc_version:-not there}, not 9.14.1"
export BOOT_DIR TRUNK_OBJ GHC
unset GHC_ENVIRONMENT GHCRTS GHC_PACKAGE_PATH

ychr=$(sed -n 's/^ychr dir: //p' "$M2_ROOT/build/.toolchain" | head -n 1)
[ -n "$ychr" ] || m2_die "no ychr dir line in build/.toolchain"
# The libdirs of bin/launch.ss, for a run from the repo root.
LIBDIRS=".::build/obj:build/gen:$ychr/scheme::build/ychr-rt"
TRUE=$(command -v true) || m2_die "no true"

ROWS=$O/rows.tsv
: > "$ROWS"
# stat_row runs in a pipeline: it can't exit the script. It leaves the
# tags it could not make here, and the end checks the file.
FAILED=$O/row-failures
: > "$FAILED"

# The kind of the store's objects: fasl (convert them to vfasl here) or
# vfasl (already; nothing to convert).
STORE_KIND=$("$SCHEME" --script "$H10/store-kind.ss" "$TRUNK_OBJ") ||
  m2_die "cannot tell the kind of the objects in $TRUNK_OBJ"
case $STORE_KIND in
  fasl) VF=1 ;;
  vfasl) VF=0 ;;
  *) m2_die "bad store kind: $STORE_KIND" ;;
esac
: > "$O/empty.list"

# The H rows of the start (date, load-start); load-end goes at the end.
{
  m2_h_rows spikes/h10-startup/run.sh
  printf 'H\ttrunk_obj\t%s\n' "$TRUNK_OBJ"
  printf 'H\tboot_dir\t%s\n' "$BOOT_DIR"
  printf 'H\tghc\t%s %s\n' "$GHC" "$ghc_version"
  printf 'H\truns\t%s\n' "$RUNS"
  printf 'H\tbuilds\t%s\n' "$BUILDS"
  printf 'H\tstore-kind\t%s\n' "$STORE_KIND"
} > "$O/h.tsv"

# Wrappers that pin scheme and ghc: the D117 builds run through them.
for w in scheme ghc; do
  case $w in
    scheme) real=$SCHEME ;;
    ghc) real=$GHC ;;
  esac
  printf '#!/bin/sh\nexec %s "%s" "$@"\n' "$pin" "$real" > "$O/bin/$w"
  chmod +x "$O/bin/$w" || m2_die "cannot make the wrapper $w"
done

# --- rows -----------------------------------------------------------

# one_row TAG VALUE UNIT NOTE
one_row() {
  [ -n "$2" ] || m2_die "no value for $1"
  printf '%s\t%s\t%s\t%s\t%s\t%s\t1\t%s\n' "$1" "$CHEZ" "$2" "$2" "$2" "$3" "$4" >> "$ROWS"
}

# stat_row TAG UNIT NOTE BUDGET: the numbers on stdin (one per line)
# become a row: median, min, max, n. BUDGET yes: the note gets over,
# near or under (0.5 s budget of D100, near is above 0.25 s). No
# numbers, or a bad one: the tag goes to $FAILED.
stat_row() {
  sort -n | awk -v tag="$1" -v unit="$2" -v note="$3" -v budget="$4" -v chez="$CHEZ" '
    $1 !~ /^[0-9][0-9.e+-]*$/ { bad = 1 }
    { v[NR] = $1 }
    END {
      n = NR
      if (n == 0 || bad) exit 1
      m = (n % 2) ? v[(n + 1) / 2] : (v[n / 2] + v[n / 2 + 1]) / 2
      if (budget == "yes") {
        s = (m > 0.5) ? "over" : ((m > 0.25) ? "near" : "under")
        note = (note == "" ? "" : note "; ") "budget 0.5 s (D100), near 0.25 s: " s
      }
      printf "%s\t%s\t%s\t%s\t%s\t%s\t%d\t%s\n", tag, chez, m, v[1], v[n], unit, n, note
    }' >> "$ROWS" || echo "$1" >> "$FAILED"
}

now_ns() {
  date +%s%N
}

# secs A B: seconds between two ns stamps.
secs() {
  awk -v a="$1" -v b="$2" 'BEGIN { printf "%.4f\n", (b - a) / 1e9 }'
}

# --- the sources and the expected output -----------------------------

cp "$H10/Hello.hs" "$H10/Heavy.hs" "$H10/ConcHello.hs" "$SRC/" || m2_die "cannot copy the sources"
printf 'Hello, world!\n' > "$O/exp.hello"
printf 'Hello from a thread!\n' > "$O/exp.conchello"
printf '42 2.500 [42,43,44]\n' > "$O/exp.heavy"
cp "$M2_ROOT/tests/run/core/main/normal/stdout" "$O/exp.rtonly" || m2_die "no rtonly expected"

# --- 2. the builds ----------------------------------------------------

# fail_build WHAT LOG: the log's tail on stderr, exit 2.
fail_build() {
  tail -n 20 "$2" >&2
  m2_die "build failed: $1 (log $2)"
}

# trunk_build NAME SOURCE: trunk-hc -O1 into $B/NAME, V in $B/NAME.o.
trunk_build() {
  timeout -k 10 600 "$M2_ROOT/tools/trunk-hc.sh" -O1 -rtsopts -outputdir "$B/$1.o" \
    -o "$B/$1" "$2" > "$O/build.$1.log" 2>&1 || fail_build "$1" "$O/build.$1.log"
}

ghc_build() {
  timeout -k 10 600 "$GHC" -package-env - -O1 -rtsopts -outputdir "$B/$1.o" -o "$B/$1" "$2" \
    > "$O/build.$1.log" 2>&1 || fail_build "$1" "$O/build.$1.log"
}

trunk_build hello.vhc "$SRC/Hello.hs"
trunk_build heavy.vhc "$SRC/Heavy.hs"
trunk_build conchello.vhc "$SRC/ConcHello.hs"
ghc_build hello.ghc "$SRC/Hello.hs"
ghc_build heavy.ghc "$SRC/Heavy.hs"
ghc_build conchello.ghc "$SRC/ConcHello.hs"

# The runtime-only exe: the small ghc-internal of tests/run/core and
# its main, no store.
gi=$M2_ROOT/tests/run/core/ghc-internal
while read -r line; do
  set --
  for w in $line; do
    set -- "$@" "$gi/$w"
  done
  timeout -k 10 300 "$SCHEME" --script "$M2_ROOT/bin/vhc-backend" compile --out "$R/rt/gi" "$@" \
    > "$O/build.rt.log" 2>&1 < /dev/null || fail_build rtonly "$O/build.rt.log"
done < "$gi/order"
timeout -k 10 300 "$SCHEME" --script "$M2_ROOT/bin/vhc-backend" compile --out "$R/rt/obj" \
  --iface-dir "$R/rt/gi" "$M2_ROOT/tests/run/core/main/normal/main.vcore" \
  >> "$O/build.rt.log" 2>&1 || fail_build rtonly "$O/build.rt.log"
timeout -k 10 300 "$SCHEME" --script "$M2_ROOT/bin/vhc-link" --obj "$R/rt/obj" --obj "$R/rt/gi" \
  --out "$B/rtonly" "$M2_ROOT/tests/run/core/main/normal/main.vcore" \
  >> "$O/build.rt.log" 2>&1 || fail_build rtonly "$O/build.rt.log"

# root_vcore V: the .vcore that defines :Main.main (as trunk_root).
root_vcore() {
  for rv_f in "$1"/core/*/*.vcore; do
    if [ -f "$rv_f" ] && grep -qF '(e "main" ":Main" "main")' "$rv_f"; then
      echo "$rv_f"
      return 0
    fi
  done
  m2_die "no root .vcore under $1"
}
V_hello=$B/hello.vhc.o/vhc-trunk
V_heavy=$B/heavy.vhc.o/vhc-trunk
V_conchello=$B/conchello.vhc.o/vhc-trunk
ROOT_hello=$(root_vcore "$V_hello") || exit 2
ROOT_heavy=$(root_vcore "$V_heavy") || exit 2
ROOT_conchello=$(root_vcore "$V_conchello") || exit 2

# The C libraries of the store, one per line.
NATIVES=$(cd "$M2_ROOT" && "$SCHEME" --libdirs "$LIBDIRS" --libexts .sls \
  --program tools/trunk-native.ss "$BOOT_DIR/core" "$TRUNK_OBJ" "$O/native-work") ||
  m2_die "trunk-native failed: the store is not ready"
nat_args() {
  nat_ifs=$IFS
  IFS='
'
  set -f
  nat_out=
  for nat_l in $NATIVES; do
    nat_out="$nat_out --native $nat_l"
  done
  set +f
  IFS=$nat_ifs
  echo "$nat_out"
}
NAT=$(nat_args)

# --- 5a. the closure, the scan, the trial load ------------------------

# run_plan WRITE ROOT OUT DIR...: plan.ss, from the repo root.
run_plan() {
  rp_write=$1 rp_root=$2 rp_out=$3
  shift 3
  (cd "$M2_ROOT" && $pin timeout -k 10 300 "$SCHEME" --libdirs "$LIBDIRS" --libexts .sls \
     --program "$H10/plan.ss" "$rp_write" "$rp_root" "$@" > "$rp_out" 2> "$rp_out.err") ||
    { tail -n 20 "$rp_out.err" >&2; m2_die "plan.ss failed ($rp_out)"; }
}

run_plan "$O/closure.hello.bin" "$ROOT_hello" "$O/plan.hello.tsv" "$V_hello/obj" "$TRUNK_OBJ"
run_plan "$O/closure.heavy.bin" "$ROOT_heavy" "$O/plan.heavy.tsv" "$V_heavy/obj" "$TRUNK_OBJ"
run_plan "$O/closure.conchello.bin" "$ROOT_conchello" "$O/plan.conchello.tsv" \
  "$V_conchello/obj" "$TRUNK_OBJ"
rm -f "$O/closure.hello.bin" "$O/closure.heavy.bin" "$O/closure.conchello.bin"

# conc_bound NAME: 1 if the closure of NAME has GHC.Internal.Conc.Bound
# (the module of forkOS_entry, D309), else 0. A row. ConcHello must
# have it, else it does not test the forkOS_entry fill: exit 2.
conc_bound() {
  awk -F'\t' '$1 == "mod" && $2 ~ /:GHC\.Internal\.Conc\.Bound$/ { f = 1 }
    END { print f + 0 }' "$O/plan.$1.tsv"
}
cb_hello=$(conc_bound hello)
cb_conchello=$(conc_bound conchello)
[ "$cb_conchello" = 1 ] ||
  m2_die "ConcHello's closure has no GHC.Internal.Conc.Bound: it does not test the forkOS_entry fill"

# --- group A, the build and the closure -------------------------------
# As tools/bench-suite.sh does: the main file (Main.hs or Main.lhs) and
# hc-opts from the program's dir, the args of the norm line (first word
# off), stdin.norm, else stdin, else /dev/null, and expected/norm/.

GA=0
GA_NAMES=
if [ -n "${H10_GROUPA:-}" ]; then
  GA=1
  GA_NAMES="groupa.vhc groupa.ghc"
  [ $VF -eq 0 ] || GA_NAMES="$GA_NAMES groupa.vfasl"
  ga=$R/groupa
  [ -d "$H10_GROUPA" ] || m2_die "H10_GROUPA is not a dir: $H10_GROUPA"
  mkdir -p "$ga" && cp -r "$H10_GROUPA"/. "$ga/" || m2_die "cannot copy $H10_GROUPA"
  if [ -f "$ga/Main.hs" ] && [ ! -f "$ga/Main.lhs" ]; then
    ga_main=Main.hs
  elif [ -f "$ga/Main.lhs" ] && [ ! -f "$ga/Main.hs" ]; then
    ga_main=Main.lhs
  else
    m2_die "group A: want one of Main.hs and Main.lhs in $H10_GROUPA"
  fi
  ga_popts=
  [ ! -f "$ga/hc-opts" ] || ga_popts=$(cat "$ga/hc-opts")
  [ -f "$ga/args" ] || m2_die "group A: no args file"
  n=$(awk '$1 == "norm" { n++ } END { print n + 0 }' "$ga/args")
  [ "$n" -eq 1 ] || m2_die "group A: want one norm line in args, found $n"
  # Split on purpose, as bench-suite does.
  set -- $(awk '$1 == "norm" { $1 = ""; print }' "$ga/args")
  GA_ARGS="$*"
  if [ -f "$ga/stdin.norm" ]; then
    GA_IN=$ga/stdin.norm
  elif [ -f "$ga/stdin" ]; then
    GA_IN=$ga/stdin
  else
    GA_IN=/dev/null
  fi
  [ -f "$ga/expected/norm/stdout" ] && [ -f "$ga/expected/norm/exit" ] ||
    m2_die "group A: no expected/norm/stdout and exit"
  GA_WANT=$(sed -n 1p "$ga/expected/norm/exit")
  if [ $M2_QUICK -eq 1 ]; then
    GA_RUNS=2
  else
    GA_RUNS=5
  fi
  # $ga_popts: shell words, split on purpose.
  (cd "$ga" && timeout -k 10 900 "$M2_ROOT/tools/trunk-hc.sh" -O1 -rtsopts $ga_popts \
     --make "$ga_main" -outputdir "$B/groupa.vhc.o" -o "$B/groupa.vhc") \
    > "$O/build.groupa.vhc.log" 2>&1 || fail_build groupa.vhc "$O/build.groupa.vhc.log"
  (cd "$ga" && timeout -k 10 900 "$GHC" -package-env - -O1 -rtsopts $ga_popts \
     --make "$ga_main" -outputdir "$B/groupa.ghc.o" -o "$B/groupa.ghc") \
    > "$O/build.groupa.ghc.log" 2>&1 || fail_build groupa.ghc "$O/build.groupa.ghc.log"
  V_groupa=$B/groupa.vhc.o/vhc-trunk
  ROOT_groupa=$(root_vcore "$V_groupa") || exit 2
  run_plan "$O/closure.groupa.bin" "$ROOT_groupa" "$O/plan.groupa.tsv" "$V_groupa/obj" "$TRUNK_OBJ"
  rm -f "$O/closure.groupa.bin"
fi

# plan_time FILE NAME: the ms of a time line.
plan_time() {
  awk -F'\t' -v n="$2" '$1 == "time" && $2 == n { printf "%.1f\n", $3 }' "$1"
}

# --- 6. vfasl --------------------------------------------------------
# Only on a plain store: a vfasl store has nothing to convert.

# vfasl_run SRC DST LIST OUT [nocompress]: vfasl.ss, pinned. Any failure
# (a conversion, the mirror) is exit 2.
vfasl_run() {
  $pin timeout -k 10 1800 "$SCHEME" --script "$H10/vfasl.ss" "$1" "$2" "$3" ${5:-} \
    > "$4" || m2_die "vfasl failed: $1 (see $4)"
}

# vfasl_link OBJMAIN OBJSTORE ROOT EXE: vhc-link against the mirror trees.
vfasl_link() {
  timeout -k 10 300 "$SCHEME" --script "$M2_ROOT/bin/vhc-link" --obj "$1" --obj "$2" $NAT \
    --out "$4" -- "$3" >> "$O/link.vfasl.log" 2>&1 || fail_build "$4" "$O/link.vfasl.log"
}

# main_list DIR: the LIST for the objects of a program: all of them, or
# none (just the mirror) when the backend wrote them as vfasl already.
main_list() {
  if [ "$("$SCHEME" --script "$H10/store-kind.ss" "$1")" = vfasl ]; then
    echo "$O/empty.list"
  else
    echo all
  fi
}

if [ $VF -eq 1 ]; then
  # The store's closure paths of all the programs, relative to TRUNK_OBJ.
  awk -F'\t' '$1 == "mod" { print $4 }' "$O"/plan.*.tsv |
    sed -n "s|^$TRUNK_OBJ/||p" | sort -u > "$O/closure.list"
  if [ $M2_QUICK -eq 1 ]; then
    vlist=$O/closure.list
  else
    vlist=all
  fi
  vfasl_run "$TRUNK_OBJ" "$R/vobj" "$vlist" "$O/vfasl.store.tsv"
  vfasl_run "$V_hello/obj" "$R/vobj-main.hello" "$(main_list "$V_hello/obj")" "$O/vfasl.main.hello.tsv"
  vfasl_run "$V_heavy/obj" "$R/vobj-main.heavy" "$(main_list "$V_heavy/obj")" "$O/vfasl.main.heavy.tsv"
  if [ $GA -eq 1 ]; then
    vfasl_run "$V_groupa/obj" "$R/vobj-main.groupa" "$(main_list "$V_groupa/obj")" "$O/vfasl.main.groupa.tsv"
  fi
  if [ $M2_QUICK -eq 0 ]; then
    vfasl_run "$TRUNK_OBJ" "$R/vobj-nc" all "$O/vfasl.nc.tsv" nocompress
    vfasl_run "$V_hello/obj" "$R/vobj-main-nc" "$(main_list "$V_hello/obj")" "$O/vfasl.main.nc.tsv" nocompress
  fi
  vfasl_link "$R/vobj-main.hello" "$R/vobj" "$ROOT_hello" "$B/hello.vfasl"
  vfasl_link "$R/vobj-main.heavy" "$R/vobj" "$ROOT_heavy" "$B/heavy.vfasl"
  if [ $GA -eq 1 ]; then
    vfasl_link "$R/vobj-main.groupa" "$R/vobj" "$ROOT_groupa" "$B/groupa.vfasl"
  fi
  if [ $M2_QUICK -eq 0 ]; then
    vfasl_link "$R/vobj-main-nc" "$R/vobj-nc" "$ROOT_hello" "$B/hello.vfasl-nc"
  fi

  # The vfasl exe: its own closure (the same modules, other .so files).
  run_plan "$O/closure.vfasl.bin" "$ROOT_hello" "$O/plan.hello.vfasl.tsv" "$R/vobj-main.hello" "$R/vobj"
  rm -f "$O/closure.vfasl.bin"
fi

# --- 3. D117: a hello world from clean -------------------------------

# d117_once I: one build of Hello from clean, each way. One line of
# seconds in $O/d117.tsv: ghc-whole ghc-nolink trunk-whole store plugin
# backend link link-vfasl. A subshell: scheme and ghc go through the
# pinning wrappers, and m2_die ends only it (the caller exits).
d117_once() (
  export SCHEME="$O/bin/scheme" GHC="$O/bin/ghc"
  di=$B/d117.$1
  rm -rf "$di"
  mkdir -p "$di" || m2_die "cannot make $di"
  t0=$(now_ns)
  timeout -k 10 600 "$GHC" -package-env - -O1 -rtsopts -outputdir "$di/g" -o "$di/g.exe" "$SRC/Hello.hs" \
    > /dev/null 2>&1 || m2_die "d117: ghc failed"
  t1=$(now_ns)
  timeout -k 10 600 "$GHC" -package-env - -O1 -rtsopts -no-link -outputdir "$di/n" "$SRC/Hello.hs" \
    > /dev/null 2>&1 || m2_die "d117: ghc -no-link failed"
  t2=$(now_ns)
  timeout -k 10 600 "$M2_ROOT/tools/trunk-hc.sh" -O1 -rtsopts -outputdir "$di/t" -o "$di/t.exe" \
    "$SRC/Hello.hs" > /dev/null 2>&1 || m2_die "d117: trunk-hc failed"
  t3=$(now_ns)
  # The parts of trunk-hc, with its own functions (tools/trunk-lib.sh).
  (
    prog=trunk-hc
    root=$M2_ROOT
    die() { echo "$prog: $1" >&2; exit 2; }
    . "$root/tools/trunk-lib.sh"
    VHC_TRUNK_HC=1
    export VHC_TRUNK_HC
    v=$di/p/vhc-trunk
    mkdir -p "$v/core" "$v/obj" "$v/work" || exit 2
    trunk_env
    trunk_store
    s0=$(now_ns)
    trunk_check "$v/work"
    s1=$(now_ns)
    trunk_ghc_run "$v/core" -O1 -rtsopts -outputdir "$di/p" -o "$di/p.exe" "$SRC/Hello.hs" > /dev/null
    s2=$(now_ns)
    trunk_root "$v/core"
    trunk_compile "$v/core" "$v/obj"
    s3=$(now_ns)
    trunk_link "$v/obj" "$di/p.exe" "$trunk_main"
    s4=$(now_ns)
    echo "$s0 $s1 $s2 $s3 $s4" > "$di/parts"
  ) > /dev/null 2>> "$O/d117.err" || m2_die "d117: the trunk-hc parts failed (see $O/d117.err)"
  read -r s0 s1 s2 s3 s4 < "$di/parts"
  # No vfasl link on a vfasl store: the column is 0.
  l0=$(now_ns)
  if [ $VF -eq 1 ]; then
    vfasl_link "$R/vobj-main.hello" "$R/vobj" "$ROOT_hello" "$di/v.exe"
  fi
  l1=$(now_ns)
  [ $VF -eq 1 ] || l0=$l1
  printf '%s %s %s %s %s %s %s %s\n' "$(secs "$t0" "$t1")" "$(secs "$t1" "$t2")" \
    "$(secs "$t2" "$t3")" "$(secs "$s0" "$s1")" "$(secs "$s1" "$s2")" "$(secs "$s2" "$s3")" \
    "$(secs "$s3" "$s4")" "$(secs "$l0" "$l1")" >> "$O/d117.tsv"
  rm -rf "$di"
)

: > "$O/d117.tsv"
: > "$O/d117.err"
i=1
while [ $i -le $BUILDS ]; do
  d117_once $i || exit 2
  i=$((i + 1))
done

# d117_col N: column N of d117.tsv.
d117_col() {
  awk -v c="$1" '{ print $c }' "$O/d117.tsv"
}
d117_col 1 | stat_row h10.d117.ghc-whole s "ghc -O1 Hello from clean" no
d117_col 2 | stat_row h10.d117.ghc-nolink s "ghc -O1 -no-link from clean" no
d117_col 3 | stat_row h10.d117.trunk-whole s "trunk-hc -O1 Hello from clean, all parts" no
d117_col 4 | stat_row h10.d117.store-check s "trunk-native.ss, a trunk tool: out of 'ours'" no
d117_col 5 | stat_row h10.d117.ghc-plugin s "GHC with the plugin, -no-link: GHC's frontend, out of 'ours'" no
d117_col 6 | stat_row h10.d117.backend s "vhc-backend compile; ours" no
d117_col 7 | stat_row h10.d117.link s "vhc-link against the store as it is; ours" no
[ $VF -eq 0 ] || d117_col 8 | stat_row h10.d117.link-vfasl s "vhc-link against the vfasl trees" no
awk '{ printf "%.4f\n", $6 + $7 }' "$O/d117.tsv" | stat_row h10.d117.ours s "backend + link" no
awk '{ printf "%.3f\n", $1 / ($6 + $7) }' "$O/d117.tsv" |
  stat_row h10.d117.ratio ratio "ghc-whole / ours; D117 wants >= 2" no
if [ $VF -eq 1 ]; then
  awk '{ printf "%.3f\n", $1 / ($6 + $8) }' "$O/d117.tsv" |
    stat_row h10.d117.ratio-vfasl ratio "ghc-whole / (backend + link-vfasl)" no
fi
load_hello=$(plan_time "$O/plan.hello.tsv" load)
awk -v l="$load_hello" '{ printf "%.3f\n", $1 / ($6 + $7 - l / 1000) }' "$O/d117.tsv" |
  stat_row h10.d117.ratio-no-trial-load ratio \
    "ghc-whole / (backend + link - trial load of plan.ss): an estimate" no
if [ $VF -eq 1 ]; then
  load_vfasl=$(plan_time "$O/plan.hello.vfasl.tsv" load)
  awk -v l="$load_vfasl" '{ printf "%.3f\n", $1 / ($6 + $8 - l / 1000) }' "$O/d117.tsv" |
    stat_row h10.d117.ratio-vfasl-no-trial-load ratio \
      "ghc-whole / (backend + link-vfasl - trial load of the vfasl closure): an estimate" no
fi

# --- 4. the runs ------------------------------------------------------

# No conchello.vfasl: on a fasl store ConcHello runs only as vhc and ghc.
NAMES="hello.vhc hello.ghc heavy.vhc heavy.ghc conchello.vhc conchello.ghc rtonly floor.true floor.chez"
if [ $VF -eq 1 ]; then
  NAMES="$NAMES hello.vfasl heavy.vfasl"
  [ $M2_QUICK -eq 1 ] || NAMES="$NAMES hello.vfasl-nc"
fi

# RSS_FILE: if set, run_cmd runs the program under /usr/bin/time for it.
RSS_FILE=

# run_cmd NAME ARG...: the program NAME with args, pinned, under timeout.
# A group A program runs in its dir, with its stdin and args after ARG.
run_cmd() {
  rc_name=$1
  shift
  rc_time=
  [ -z "$RSS_FILE" ] || rc_time="/usr/bin/time -f %M -o $RSS_FILE"
  case $rc_name in
    floor.true) $rc_time $pin timeout -k 10 60 "$TRUE" "$@" ;;
    floor.chez) $rc_time $pin timeout -k 10 60 "$SCHEME" --script "$H10/empty.ss" "$@" ;;
    # $GA_ARGS: shell words, split on purpose.
    groupa.*) (cd "$ga" && $rc_time $pin timeout -k 10 600 "$B/$rc_name" "$@" $GA_ARGS < "$GA_IN") ;;
    *) $rc_time $pin timeout -k 10 120 "$B/$rc_name" "$@" ;;
  esac
}

# want_of NAME: the exit status a run must have.
want_of() {
  case $1 in
    groupa.*) echo "$GA_WANT" ;;
    *) echo 0 ;;
  esac
}

# expect_of NAME: the file the stdout must equal, or "-".
expect_of() {
  case $1 in
    hello.*) echo "$O/exp.hello" ;;
    heavy.*) echo "$O/exp.heavy" ;;
    conchello.*) echo "$O/exp.conchello" ;;
    rtonly) echo "$O/exp.rtonly" ;;
    groupa.*) echo "$ga/expected/norm/stdout" ;;
    *) echo - ;;
  esac
}

# check_status NAME RC: a timeout is exit 2, another wrong status exit 1.
check_status() {
  case $2 in
    124|137) m2_die "timeout: $1" ;;
  esac
  if [ "$2" != "$(want_of "$1")" ]; then
    echo "run.sh: $1 exited $2, wanted $(want_of "$1")" >&2
    exit 1
  fi
}

# check_out NAME: stdout and stderr of the last wall run are as they
# should be: stdout the expected file, stderr empty (or the program's
# expected/norm/stderr).
check_out() {
  co_exp=$(expect_of "$1")
  if [ "$co_exp" != - ]; then
    cmp -s "$co_exp" "$O/out.$1" || {
      echo "run.sh: wrong output of $1:" >&2
      head -c 300 "$O/out.$1" >&2
      exit 1
    }
  fi
  case $1 in
    groupa.*)
      if [ -f "$ga/expected/norm/stderr" ]; then
        cmp -s "$ga/expected/norm/stderr" "$O/err.$1" || { echo "run.sh: wrong stderr of $1" >&2; exit 1; }
        return 0
      fi ;;
  esac
  if [ -s "$O/err.$1" ]; then
    echo "run.sh: stderr of $1 is not empty:" >&2
    head -c 300 "$O/err.$1" >&2
    exit 1
  fi
}

# stat_field FILE KEY: the elapsed seconds of the stats line KEY.
stat_field() {
  awk -v k="$2" '$1 == k && $2 == "time" {
      s = $0; sub(/.*\( */, "", s); sub(/s elapsed\).*/, "", s); print s }' "$1"
}

# one_pass NAME: a wall run, then an INIT run. Appends to the sample files.
one_pass() {
  op_name=$1
  t0=$(now_ns)
  run_cmd "$op_name" > "$O/out.$op_name" 2> "$O/err.$op_name"
  op_rc=$?
  t1=$(now_ns)
  check_status "$op_name" $op_rc
  check_out "$op_name"
  secs "$t0" "$t1" >> "$O/wall.$op_name"
  case $op_name in
    floor.*) ;;
    *)
      rm -f "$O/st.$op_name"
      t2=$(now_ns)
      run_cmd "$op_name" "+RTS" "-s$O/st.$op_name" "-RTS" > /dev/null 2>&1
      op_rc=$?
      t3=$(now_ns)
      check_status "$op_name" $op_rc
      op_init=$(stat_field "$O/st.$op_name" INIT)
      op_total=$(stat_field "$O/st.$op_name" Total)
      [ -n "$op_init" ] && [ -n "$op_total" ] || m2_die "no INIT or Total line for $op_name"
      echo "$op_init" >> "$O/init.$op_name"
      awk -v w="$(secs "$t2" "$t3")" -v t="$op_total" 'BEGIN { printf "%.4f\n", w - t }' \
        >> "$O/outside.$op_name"
      ;;
  esac
}

# rounds N NAME...: one warm-up of each, then N rounds, round robin.
rounds() {
  rd_n=$1
  shift
  for rd_name do
    rm -f "$O/wall.$rd_name" "$O/init.$rd_name" "$O/outside.$rd_name"
    one_pass "$rd_name"
    rm -f "$O/wall.$rd_name" "$O/init.$rd_name" "$O/outside.$rd_name"
  done
  rd_i=1
  while [ $rd_i -le "$rd_n" ]; do
    for rd_name do
      one_pass "$rd_name"
    done
    rd_i=$((rd_i + 1))
  done
}

rounds "$RUNS" $NAMES
if [ $GA -eq 1 ]; then
  rounds "$GA_RUNS" $GA_NAMES
fi

for n in $NAMES $GA_NAMES; do
  case $n in
    floor.true) note="the cost of exec and fork" budget=no wbudget=no ;;
    floor.chez) note="scheme --script on an empty file" budget=no wbudget=no ;;
    groupa.*) note="group A program, norm mode" budget=yes wbudget=no ;;
    *.ghc) note="ghc -O1 reference" budget=no wbudget=no ;;
    rtonly) note="runtime objects only, no program" budget=no wbudget=no ;;
    *) note="" budget=yes wbudget=yes ;;
  esac
  case $n in
    groupa.*) wnote="${note}; the whole run, not the start-up; " ;;
    *) wnote=${note:+$note; } ;;
  esac
  stat_row "h10.$n.wall" s "${wnote}wall of the process, date %N around it" $wbudget < "$O/wall.$n"
  case $n in
    floor.*) ;;
    *)
      stat_row "h10.$n.init" s "${note:+$note; }INIT elapsed of +RTS -s (T01)" $budget < "$O/init.$n"
      stat_row "h10.$n.outside-init" s "wall of the -s run minus Total elapsed: exec and exit outside the RTS clock" no < "$O/outside.$n"
      one_row "h10.$n.exe-bytes" "$(stat -c %s "$B/$n")" bytes "stat"
      RSS_FILE=$O/rss.$n
      rm -f "$RSS_FILE"
      run_cmd "$n" > /dev/null 2>&1
      rss_rc=$?
      RSS_FILE=
      check_status "$n" $rss_rc
      one_row "h10.$n.rss" "$(tail -n 1 "$O/rss.$n")" KiB "max RSS, one run"
      ;;
  esac
done

# The exe read from the page cache.
: > "$O/cat.s"
i=0
while [ $i -lt 5 ]; do
  t0=$(now_ns)
  $pin cat "$B/hello.vhc" > /dev/null
  t1=$(now_ns)
  secs "$t0" "$t1" >> "$O/cat.s"
  i=$((i + 1))
done
stat_row h10.hello.vhc.cat s "cat of the exe to /dev/null, page cache" no < "$O/cat.s"

# --- 5b. the walk ------------------------------------------------------

# walk_vals LABEL EXPR FILE...: EXPR (awk, on the fields) of the seg
# line LABEL of each file.
walk_vals() {
  wv_label=$1
  wv_expr=$2
  shift 2
  awk -F'\t' -v l="$wv_label" "\$1 == \"seg\" && \$2 == l { print $wv_expr }" "$@"
}

walk_info() {
  wi_key=$1
  shift
  awk -F'\t' -v k="$wi_key" '$1 == "info" && $2 == k { print $3 }' "$@"
}

# walk_rows NAME EXE PLAN CHECKFLAG: 3 walks, rows h10.walk.NAME.*.
# The first walk compares each segment with its .so.
walk_rows() {
  wr_name=$1 wr_exe=$2 wr_plan=$3 wr_flag=$4
  awk -F'\t' '$1 == "mod" { print $2, $3, $4 }' "$wr_plan" > "$O/modlist.$wr_name"
  wr_files=
  wr_i=1
  while [ $wr_i -le 3 ]; do
    $pin timeout -k 10 300 "$SCHEME" --script "$H10/walk.ss" "$wr_exe" "$O/modlist.$wr_name" $wr_flag \
      > "$O/walk.$wr_name.$wr_i.tsv"
    wr_rc=$?
    case $wr_rc in
      0) ;;
      1) echo "run.sh: walk of $wr_name: a boundary or a segment is wrong" >&2; exit 1 ;;
      *) m2_die "walk of $wr_name failed ($wr_rc)" ;;
    esac
    wr_flag=
    wr_files="$wr_files $O/walk.$wr_name.$wr_i.tsv"
    wr_i=$((wr_i + 1))
  done
  # $wr_files: paths with no space (m2_check_dir), split on purpose.
  # The notes below say "fasl-read" and "run" as for plain fasl. On a
  # vfasl exe an entry is a whole module: read is S_vfasl (unpack,
  # intern symbols, fix code relocations), run is its top-level init.
  # Compare read + run, not the two apart (see walk.ss).
  t="h10.walk.$wr_name"
  walk_vals runtime '($5 + $6) / 1e6' $wr_files | stat_row "$t.runtime" ms "runtime objects: fasl-read + run" no
  walk_vals mods '$5 / 1e6' $wr_files | stat_row "$t.read" ms "fasl-read of the module objects; clock overhead inside" no
  walk_vals mods '$6 / 1e6' $wr_files | stat_row "$t.run" ms "running the module entries (top-level init)" no
  walk_vals mods '$3' $wr_files | stat_row "$t.entries" count "fasl entries of the module objects" no
  walk_vals mods '$4' $wr_files | stat_row "$t.bytes" bytes "bytes of the module objects" no
  walk_info gc-count $wr_files | stat_row "$t.gc-count" count "collections during the walk" no
  walk_info total-ns $wr_files | awk '{ print $1 / 1e9 }' | stat_row "$t.total" s "the whole walk, clock calls included" no
}

walk_rows hello.vhc "$B/hello.vhc" "$O/plan.hello.tsv" --check

# The 10 biggest modules of Hello, from the first walk.
awk -F'\t' '$1 == "seg" && $2 ~ /:/ { print $4 "\t" $2 }' "$O/walk.hello.vhc.1.tsv" |
  sort -rn | head -n 10 | cut -f 2 > "$O/top10.txt"
while read -r label; do
  mod=${label#*:}
  files="$O/walk.hello.vhc.1.tsv $O/walk.hello.vhc.2.tsv $O/walk.hello.vhc.3.tsv"
  t="h10.walk.hello.top.$mod"
  walk_vals "$label" '($5 + $6) / 1e6' $files | stat_row "$t-ms" ms "fasl-read + run" no
  walk_vals "$label" '$4' $files | stat_row "$t-bytes" bytes ".so size" no
  walk_vals "$label" '$3' $files | stat_row "$t-entries" count "fasl entries" no
done < "$O/top10.txt"

if [ $VF -eq 1 ]; then
  walk_rows hello.vfasl "$B/hello.vfasl" "$O/plan.hello.vfasl.tsv" --check
fi

# --- rows of the plans, the vfasl and the sizes ---------------------

# plan_rows NAME FILE: closure and scan rows.
plan_rows() {
  pr_n=$1
  pr_f=$2
  one_row "h10.$pr_n.closure-modules" "$(awk -F'\t' '$1 == "units" && $2 == "total" { print $3 }' "$pr_f")" \
    count "modules in the closure (D99), main included"
  one_row "h10.$pr_n.closure-bytes" "$(awk -F'\t' '$1 == "mod" { s += $3 } END { print s }' "$pr_f")" \
    bytes "sum of the .so of the closure"
  awk -F'\t' -v t="h10.$pr_n.closure" -v chez="$CHEZ" '$1 == "units" && $2 != "total" {
      printf "%s.%s\t%s\t%s\t%s\t%s\tcount\t1\tmodules in the closure; the dirs hold %s .vbi files of this unit\n", \
        t, $2, chez, $3, $3, $3, $4 }' "$pr_f" >> "$ROWS"
}
plan_rows hello "$O/plan.hello.tsv"
plan_rows heavy "$O/plan.heavy.tsv"
plan_rows conchello "$O/plan.conchello.tsv"

one_row h10.hello.closure-conc-bound "$cb_hello" count \
  "1 if GHC.Internal.Conc.Bound is in the closure"
one_row h10.conchello.closure-conc-bound "$cb_conchello" count \
  "1 if GHC.Internal.Conc.Bound is in the closure; must be 1"
if [ $GA -eq 1 ]; then
  plan_rows groupa "$O/plan.groupa.tsv"
fi
one_row h10.store.vbi "$(awk -F'\t' '$1 == "units" && $2 == "total" { print $4 }' "$O/plan.hello.tsv")" \
  count ".vbi files in the program's obj dir and TRUNK_OBJ (the stage said about 550)"
one_row h10.scan.static-all "$(plan_time "$O/plan.hello.tsv" static-all)" ms \
  "static-modules over the program's obj dir and TRUNK_OBJ, median of 5 (vhc-run --main, vhc-link; not at exe start)"
one_row h10.scan.static-store "$(plan_time "$O/plan.hello.tsv" static-store)" ms \
  "static-modules over TRUNK_OBJ alone, median of 5"
one_row h10.scan.plan "$(plan_time "$O/plan.hello.tsv" plan)" ms "plan-program, the scan included"
one_row h10.scan.trial-load "$(plan_time "$O/plan.hello.tsv" load)" ms "load-program!: vhc-link's trial load"
if [ $VF -eq 1 ]; then
  one_row h10.scan.trial-load-vfasl "$(plan_time "$O/plan.hello.vfasl.tsv" load)" ms "the same on the vfasl closure"
fi
one_row h10.scan.write "$(plan_time "$O/plan.hello.tsv" write)" ms "copy of the closure's bytes to a file"
grep '^chain' "$O/plan.hello.tsv" > "$O/chains.tsv"

# vfasl_rows TAG FILE NOTE: from the info line of a vfasl.ss output.
vfasl_rows() {
  awk -F'\t' -v t="$1" -v chez="$CHEZ" -v note="$3" '$1 == "info" && $2 == "total" {
      printf "%s.convert-s\t%s\t%.2f\t%.2f\t%.2f\ts\t1\t%s\n", t, chez, $7, $7, $7, note
      printf "%s.bytes-before\t%s\t%s\t%s\t%s\tbytes\t1\t%s\n", t, chez, $5, $5, $5, note
      printf "%s.bytes-after\t%s\t%s\t%s\t%s\tbytes\t1\t%s\n", t, chez, $6, $6, $6, note
      printf "%s.modules\t%s\t%s\t%s\t%s\tcount\t1\t%s\n", t, chez, $3, $3, $3, note
      printf "%s.failures\t%s\t%s\t%s\t%s\tcount\t1\t%s\n", t, chez, $4, $4, $4, note }' "$2" >> "$ROWS"
}
if [ $VF -eq 1 ]; then
  if [ $M2_QUICK -eq 1 ]; then
    vfasl_rows h10.vfasl.store "$O/vfasl.store.tsv" "vfasl-convert-file of the closure of Hello and Heavy (quick)"
  else
    vfasl_rows h10.vfasl.store "$O/vfasl.store.tsv" "vfasl-convert-file of every module of TRUNK_OBJ"
    vfasl_rows h10.vfasl.store-nc "$O/vfasl.nc.tsv" "the same under (fasl-compressed #f)"
  fi
  vfasl_rows h10.vfasl.main-hello "$O/vfasl.main.hello.tsv" "the Main of Hello"
  grep '^fail' "$O/vfasl.store.tsv" > "$O/vfasl.failures.tsv"
fi

# --- 7. the end --------------------------------------------------------

if [ -s "$FAILED" ]; then
  echo "run.sh: no row for: $(tr '\n' ' ' < "$FAILED")" >&2
  exit 2
fi
{
  cat "$O/h.tsv"
  printf 'H\tload-end\t%s\n' "$(cut -d' ' -f1-3 /proc/loadavg 2> /dev/null || echo unknown)"
  cat "$ROWS"
} > "$O/result.tsv"
m2_guard_check
cat "$O/result.tsv"
