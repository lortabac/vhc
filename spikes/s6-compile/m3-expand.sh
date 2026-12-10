#!/bin/sh
# Spike S6, M3 (S07.T07, item 38): the expand share of Chez's compile
# on the heaviest modules of the trunk store, and their %rtd uses. Not
# in the build, not in ci.
# Usage: BOOT_DIR=/abs/boot TRUNK_OBJ=/abs/trunk-obj m3-expand.sh [--quick] SCHEME SCRATCH
#   SCHEME   the Chez binary (absolute)
#   SCRATCH  absolute dir outside the repo; we write only there:
#            cap/SHORT/ (the capture of one module: objects, dump),
#            out/ (per-process rows), h.tsv, rows.tsv
#   --quick  2 modules (TH.Lift, base GHC.RTS.Flags), 1 run each.
#            About 15 s.
# Env: BOOT_DIR  the boot store (read only): BOOT_DIR/core/UNIT has the
#                .vcore files. Required.
#      TRUNK_OBJ the trunk objects (read only): the .vbi files of the
#                imports (vhc-backend --iface-dir). Required.
#      BENCH_CPU pins every timed process to that CPU (off by default).
#      T07_RUNS  passes.ss processes per module (default 3, --quick 1).
# A module: one vhc-backend capture (--dump-scheme --timings, at level
# 3), the sizes of the dump (prep.ss), then T07_RUNS rounds of one
# fresh passes.ss process per module (Chez's pass timing, cp0
# default). The rounds are merged (median, min, max).
# Pass timing slowed the M2 compiles 1.2x to 1.9x (README.md, Method),
# so the pass rows are shares, not times. Here the timed total is
# about the untimed backend chez row; the expand-share-untimed rows
# (expand / backend chez) show it.
# stdout: TSV, H rows then rows (README.md, "M3: expand on the trunk
# store"). Printed at the end, also on a failure.
# Needs make build (bin/vhc-backend and build/obj are used read only).
# Exit 0 ok, 1 wrong result (a passes.ss check), 2 bad setup, a failed
# capture, or timeout.
set -u

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$HERE/../m2-bench
. "$M2_BENCH/common.sh"

M2_QUICK=0
if [ "${1:-}" = --quick ]; then
  M2_QUICK=1
  shift
fi
[ $# -eq 2 ] || m2_die "usage: BOOT_DIR=... TRUNK_OBJ=... m3-expand.sh [--quick] SCHEME SCRATCH"
m2_init "$1" "$2"
. "$HERE/lib.sh"
s6_check_boot
[ -f "$M2_ROOT/build/.toolchain" ] || m2_die "no build: run make build"
[ -d "$S6_BUILD/obj" ] || m2_die "no $S6_BUILD/obj: run make build"
[ -n "${TRUNK_OBJ:-}" ] || m2_die "TRUNK_OBJ not set"
case $TRUNK_OBJ in
  /*) ;;
  *) m2_die "TRUNK_OBJ must be absolute: $TRUNK_OBJ" ;;
esac
case $TRUNK_OBJ in
  *[\ :\;\'\"\\]*) m2_die "TRUNK_OBJ has a bad char: $TRUNK_OBJ" ;;
esac
[ -d "$TRUNK_OBJ" ] || m2_die "no such dir: $TRUNK_OBJ"
m2_guard_start

S=$SCRATCH
O=$S/out
H=$S/h.tsv
ROWS=$S/rows.tsv
: > "$H"
: > "$ROWS"
trap 'cat "$H" "$ROWS"' EXIT

BASE_UNIT=base-4.22.0.0-2cc2
# UNIT:MODULE:SHORT. SHORT has no dot (it is in the tags).
if [ $M2_QUICK -eq 1 ]; then
  runs=1
  set_name=quick2
  mods="ghc-internal:GHC.Internal.TH.Lift:TH-Lift
$BASE_UNIT:GHC.RTS.Flags:base-RTS-Flags"
else
  runs=3
  set_name=heavy7
  mods="ghc-internal:GHC.Internal.Classes:Classes
ghc-internal:GHC.Internal.TH.Syntax:TH-Syntax
ghc-internal:GHC.Internal.Types:Types
ghc-internal:GHC.Internal.TH.Lift:TH-Lift
ghc-internal:GHC.Internal.Data.Data:Data-Data
$BASE_UNIT:GHC.RTS.Flags:base-RTS-Flags
$BASE_UNIT:Data.Complex:base-Complex"
fi
runs=${T07_RUNS:-$runs}
case $runs in
  ''|*[!0-9]*|0*) m2_die "T07_RUNS must be a count > 0, no leading zero: $runs" ;;
esac
shorts=
for spec in $mods; do
  u=${spec%%:*}
  r=${spec#*:}
  m=${r%:*}
  [ -f "$BOOT_DIR/core/$u/$m.vcore" ] || m2_die "no $BOOT_DIR/core/$u/$m.vcore"
  shorts="$shorts ${spec##*:}"
done

# Runs m2_scheme with the args; on a failure exits with its code.
must() {
  m2_scheme "$@"
  rc=$?
  if [ $rc -ne 0 ]; then
    [ $rc -eq 1 ] && echo "m3-expand.sh: wrong result: $6" >&2
    exit $rc
  fi
}

# Appends rows (stdin) to the run's rows.
emit() {
  cat >> "$ROWS"
}

# h KEY VALUE: an H row.
h() {
  printf 'H\t%s\t%s\n' "$1" "$2" >> "$H"
}

# spec_field N SHORT: field N (unit, module) of the spec of SHORT.
spec_field() {
  for sf in $mods; do
    if [ "${sf##*:}" = "$2" ]; then
      sf=${sf%:*}
      case $1 in
        unit) echo "${sf%%:*}" ;;
        *) echo "${sf#*:}" ;;
      esac
      return 0
    fi
  done
  return 1
}

# row TAG VALUE UNIT NOTE: one row, one run.
row() {
  printf '%s\t%s\t%s\t%s\t%s\t%s\t1\t%s\n' "$1" "$CHEZ" "$2" "$2" "$2" "$3" "$4"
}

# capture SHORT: one vhc-backend run of the module at level 3, with
# --dump-scheme and --timings, against TRUNK_OBJ. Writes in
# $S/cap/SHORT: dump.ss (the stdout without the timing lines),
# timings.txt (the timing-total lines), time, stderr.
capture() {
  cp_u=$(spec_field unit "$1")
  cp_m=$(spec_field module "$1")
  cp_d=$S/cap/$1
  rm -rf "${cp_d:?}" || exit 2
  mkdir -p "$cp_d/obj" || exit 2
  # $pin is empty or "taskset -c N": no quotes, on purpose.
  (cd "$M2_ROOT" &&
     timeout -k 10 900 /usr/bin/time -f '%e %U %S %M' -o "$cp_d/time" \
       $pin "$SCHEME" --script bin/vhc-backend compile --level 3 \
       --dump-scheme --timings --out "$cp_d/obj" --iface-dir "$TRUNK_OBJ" \
       "$BOOT_DIR/core/$cp_u/$cp_m.vcore" > "$cp_d/stdout" 2> "$cp_d/stderr")
  cp_rc=$?
  if [ $cp_rc -ne 0 ]; then
    echo "m3-expand.sh: vhc-backend exit $cp_rc, see $cp_d/stderr" >&2
    exit 2
  fi
  # The dump comes before the module's timing lines.
  awk -v d="$cp_d/dump.ss" -v t="$cp_d/timings.txt" '
    /^timing-total / { print > t; next }
    /^timing / { next }
    { print > d }
  ' "$cp_d/stdout" || exit 2
  [ -s "$cp_d/dump.ss" ] || { echo "m3-expand.sh: empty dump for $1" >&2; exit 2; }
  [ -s "$cp_d/timings.txt" ] || { echo "m3-expand.sh: no timings for $1" >&2; exit 2; }
  [ -f "$cp_d/obj/$cp_u/$cp_m.so" ] || {
    echo "m3-expand.sh: no $cp_d/obj/$cp_u/$cp_m.so" >&2
    exit 2
  }
}

m2_h_rows spikes/s6-compile/m3-expand.sh >> "$H"
h set "$set_name"
h runs "$runs"
h boot-dir "$BOOT_DIR"
h trunk-obj "$TRUNK_OBJ"
h config l3.cp0def
h rt-root "$S6_BUILD"
h t07-runs-env "${T07_RUNS:-unset}"

# --- Capture and sizes, per module.
for sh in $shorts; do
  capture "$sh"
  s6_timing_rows "s6.m3.backend.$sh" l3 "$S/cap/$sh/timings.txt" > "$O/backend.$sh.all.tsv" || exit 2
  grep "^s6\.m3\.backend\.$sh\.chez\.l3	" "$O/backend.$sh.all.tsv" |
    sed "s/^s6\.m3\.backend\.$sh\.chez\.l3/s6.m3.backend.$sh.chez/" > "$O/backend.$sh.tsv"
  [ -s "$O/backend.$sh.tsv" ] || m2_die "no backend chez row for $sh"
  emit < "$O/backend.$sh.tsv"
  must 2 "" 120 "$O/size.$sh.tsv" "$O/size.$sh.time" "$HERE/prep.ss" sizes \
    "s6.m3.size.$sh" "$S/cap/$sh/dump.ss"
  grep -v '\.pairs' "$O/size.$sh.tsv" | emit
done

# --- Chez's pass times: one fresh process per module, round by round.
# The runtime is the repo's build/obj, as vhc-backend's.
i=1
while [ $i -le "$runs" ]; do
  h "pass-round-load.$i" "$(cut -d' ' -f1 /proc/loadavg 2>/dev/null || echo unknown)"
  for sh in $shorts; do
    must 3 "$S6_BUILD" 600 "$O/pass.$sh.$i.tsv" "$O/pass.$sh.$i.time" \
      "$HERE/passes.ss" --level 3 --cp0 default --name "s6.m3.pass.$sh" --cfg l3 \
      --so "$S/cap/$sh/pass.so" "$S/cap/$sh/dump.ss"
  done
  i=$((i + 1))
done
for sh in $shorts; do
  files=
  i=1
  while [ $i -le "$runs" ]; do
    files="$files $O/pass.$sh.$i.tsv"
    i=$((i + 1))
  done
  # $files: paths with no space, split on purpose.
  s6_merge3 "$O/pass.$sh.merged.tsv" $files || exit 2
  grep -E "^s6\.m3\.pass\.$sh\.(expand|total)\.l3	" "$O/pass.$sh.merged.tsv" | emit
done

# --- Derived: the expand share (median expand / median total, %), the
# same over the untimed backend chez row, the set's share (sum of
# expand / sum of total), and the highest of both shares (the ceiling
# of what caching expand can save).
awk -v chez="$CHEZ" -v shorts="$shorts" '
  BEGIN { FS = OFS = "\t" }
  function row(t, v, note) {
    printf "%s\t%s\t%.2f\t%.2f\t%.2f\t%%\t1\t%s\n", t, chez, v, v, v, note
  }
  $1 ~ /^s6\.m3\.pass\..*\.expand\.l3$/ {
    s = $1; sub(/^s6\.m3\.pass\./, "", s); sub(/\.expand\.l3$/, "", s); ex[s] = $3
  }
  $1 ~ /^s6\.m3\.backend\..*\.chez$/ {
    s = $1; sub(/^s6\.m3\.backend\./, "", s); sub(/\.chez$/, "", s); be[s] = $3
  }
  $1 ~ /^s6\.m3\.pass\..*\.total\.l3$/ {
    s = $1; sub(/^s6\.m3\.pass\./, "", s); sub(/\.total\.l3$/, "", s); tot[s] = $3
  }
  END {
    n = split(shorts, a, " ")
    for (k = 1; k <= n; k++) {
      s = a[k]
      if (!(s in ex) || !(s in tot) || !(s in be) || tot[s] == 0 || be[s] == 0) exit 1
      p = 100 * ex[s] / tot[s]
      row("s6.m3.expand-share." s, p, "median expand / median total (pass timing on)")
      q = 100 * ex[s] / be[s]
      row("s6.m3.expand-share-untimed." s, q, "median expand / backend chez phase (no pass timing; it includes vfasl)")
      if (q > mx) { mx = q; ms = s " (untimed)" }
      se += ex[s]; st += tot[s]
      if (p > mx) { mx = p; ms = s }
    }
    row("s6.m3.expand-share.set", 100 * se / st, "sum of expand / sum of total")
    row("s6.m3.cache-ceiling.max", mx, "highest of both shares, " ms ": the most caching by uid can save")
  }
' "$ROWS" > "$O/derived.tsv" || m2_die "cannot derive the expand shares"
emit < "$O/derived.tsv"

h load-end "$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo unknown)"
m2_guard_check
exit 0
