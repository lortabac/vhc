#!/bin/sh
# Spike S6, M2 numbers (S06.T04): what the product does on the 11
# primitive modules today. Not in the build, not in ci.
# Usage: BOOT_DIR=/abs/boot numbers.sh [--quick] SCHEME SCRATCH
#   SCHEME   the Chez binary (absolute)
#   SCRATCH  absolute dir outside the repo; we write only there, e.g.
#            one/I/ (round I: the 11 in one vhc-backend run), own/I/M/
#            (each module in its own run), own/I/ifc/ (their outputs,
#            for the next one's --iface-dir), fasl/, out/ (rows per
#            process), h.tsv, rows.tsv
#   --quick  the 10 (no Classes), 1 round, Tuple for the read and fasl
#            rows. About 7 s.
# Env: BOOT_DIR  the boot store (read only). Required.
#      BENCH_CPU pins every timed process to that CPU (off by default).
#      S6_RUNS   rounds (default 3, --quick 1).
# A round: the 11 in one process, then each module in its own process
# (compile order), then the load, then the read and fasl probe, then
# the fasl read in fresh processes. Then the rounds are merged
# (median, min, max), and the cache rows are derived from the medians.
# stdout: TSV, H rows then rows (README.md, "M2 numbers"). Printed at
# the end, also on a failure (what ran so far).
# Needs make build (bin/vhc-backend and build/ are used read only).
# Exit 0 ok, 1 wrong result (a module's own-run .so is not the
# one-run's, or the fasl round trip differs), 2 bad setup or timeout.
set -u

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$HERE/../m2-bench
. "$M2_BENCH/common.sh"

M2_QUICK=0
if [ "${1:-}" = --quick ]; then
  M2_QUICK=1
  shift
fi
[ $# -eq 2 ] || m2_die "usage: BOOT_DIR=... numbers.sh [--quick] SCHEME SCRATCH"
m2_init "$1" "$2"
. "$HERE/lib.sh"
s6_check_modules
s6_check_boot
[ -f "$M2_ROOT/build/.toolchain" ] || m2_die "no build: run make build"
ychr_dir=$(sed -n 's/^ychr dir: //p' "$M2_ROOT/build/.toolchain")
[ -n "$ychr_dir" ] || m2_die "no ychr dir in build/.toolchain"
case $ychr_dir in
  /*) ;;
  *) m2_die "ychr dir not absolute: $ychr_dir" ;;
esac
case $ychr_dir in
  *[\ :\;\'\"\\]*) m2_die "ychr dir has a bad char: $ychr_dir" ;;
esac
m2_guard_start

S=$SCRATCH
O=$S/out
H=$S/h.tsv
ROWS=$S/rows.tsv
: > "$H"
: > "$ROWS"
trap 'cat "$H" "$ROWS"' EXIT

if [ $M2_QUICK -eq 1 ]; then
  runs=1
  mods=$(echo $S6_MODULES | tr ' ' '\n' | grep -v '^GHC.Internal.Classes$' | tr '\n' ' ')
  set_name=the10
  probe=GHC.Internal.Tuple
else
  runs=3
  mods=$S6_MODULES
  set_name=the11
  probe=GHC.Internal.Classes
fi
runs=${S6_RUNS:-$runs}
case $runs in
  ''|*[!0-9]*|0) m2_die "S6_RUNS must be a count > 0: $runs" ;;
esac
probe_short=$(s6_short "$probe")
# The negative test of the equality walk: a small module.
neg=$BOOT_DIR/core/ghc-internal/GHC.Internal.CString.vcore

# The libdirs of bin/launch.ss, for core-read.ss (it imports the
# backend's reader). The load uses lib.sh's m2_libdirs "$S6_BUILD"
# (the runtime only), as T03's identity group.
full_libdirs="$M2_ROOT::$S6_BUILD/obj:$S6_BUILD/gen:$ychr_dir/scheme::$S6_BUILD/ychr-rt"

emit() {
  cat >> "$ROWS"
}

h() {
  printf 'H\t%s\t%s\n' "$1" "$2" >> "$H"
}

# row TAG VALUE UNIT NOTE: one row, runs 1.
row() {
  printf '%s\t%s\t%s\t%s\t%s\t%s\t1\t%s\n' "$1" "$CHEZ" "$2" "$2" "$2" "$3" "$4"
}

m2_h_rows spikes/s6-compile/numbers.sh >> "$H"
h runs "$runs"
h set "$set_name"
h boot-dir "$BOOT_DIR"
h probe "$probe_short"
# vhc-backend's defaults: level 3, cp0 and trip as Chez's (D223).
h config l3.cp0def.tripdef
# What fasl-compressed #t means (the cmpon rows).
echo '(display (list (compress-format) (compress-level)))' > "$S/cmp.ss"
h fasl-compress "$(timeout 30 "$SCHEME" -q --script "$S/cmp.ss")"

# --- one I: the set in one vhc-backend compile --timings run, as
# run-check does. Rows in $O/one.I.tsv: m2.PHASE.SHORT per module
# (CPU ms), m2.PHASE.SET (timing-total, with the header-reading span),
# m2.total.SHORT, m2.total.SET and its process rows.
one_run() {
  d=$S/one/$1
  # $mods: module names, no space.
  s6_capture "$SCHEME" "$d" 900 $mods || exit 2
  f=$O/one.$1.tsv
  awk -v chez="$CHEZ" -v set="$set_name" '
    function row(t, v, note) {
      printf "%s\t%s\t%.3f\t%.3f\t%.3f\tms\t1\t%s\n", t, chez, v, v, v, note
    }
    FNR == 1 { file++ }
    file == 1 && $1 == "timing" {
      short = $3
      sub(/^GHC\.Internal\./, "", short)
      gsub(/\./, "-", short)
      if (!(short in seen)) { seen[short] = 1; order[++n] = short }
      row("m2." $4 "." short, $5,
          "vhc-backend phase CPU, one run of the set (memory: m2.rss." short \
          ", m2.total." set "-rss)")
      tot[short] += $5
    }
    file == 2 && $1 == "timing-total" {
      row("m2." $2 "." set, $3,
          "timing-total, the whole run (memory: m2.total." set "-rss)")
      all += $3
    }
    END {
      for (i = 1; i <= n; i++)
        row("m2.total." order[i], tot[order[i]], "sum of the phases (memory: m2.rss." \
            order[i] ")")
      row("m2.total." set, all, "sum of the timing-total phases")
    }' "$d/timings.mod" "$d/timings.txt" > "$f" || m2_die "bad timings in $d"
  m2_proc_rows "m2.total.$set_name" "$d/time" >> "$f"
}

# --- own I: each module in its own run, in compile order, with
# --iface-dir = the earlier modules' outputs (copied to ifc/). Rows
# m2.rss.SHORT (KiB), m2.own.total.SHORT (sum of the phases, CPU ms)
# and its -proc-wall, -proc-cpu.
own_run() {
  d=$S/own/$1
  rm -rf "$d" || m2_die "cannot wipe $d"
  mkdir -p "$d/ifc/ghc-internal" || m2_die "cannot make $d/ifc"
  f=$O/own.$1.tsv
  : > "$f"
  while read -r m sh; do
    s6_capture "$SCHEME" "$d/$sh" 900 --arg --iface-dir --arg "$d/ifc" "$m" \
      < /dev/null || exit 2
    cp "$d/$sh/obj/ghc-internal/$m.so" "$d/$sh/obj/ghc-internal/$m.vbi" \
       "$d/ifc/ghc-internal/" || m2_die "cannot copy $sh's outputs"
    awk -v chez="$CHEZ" -v sh="$sh" '
      $1 == "timing" { s += $5 }
      END {
        printf "m2.own.total.%s\t%s\t%.3f\t%.3f\t%.3f\tms\t1\t%s\n", sh, chez, s, s, s,
          "sum of the phases, own run (memory: m2.rss." sh ")"
      }' "$d/$sh/timings.mod" >> "$f"
    awk -v chez="$CHEZ" -v sh="$sh" '
      NF == 4 && $1 ~ /^[0-9.]+$/ {
        printf "m2.own.total.%s-proc-wall\t%s\t%s\t%s\t%s\ts\t1\twhole process\n",
          sh, chez, $1, $1, $1
        c = sprintf("%.2f", $2 + $3)
        printf "m2.own.total.%s-proc-cpu\t%s\t%s\t%s\t%s\ts\t1\tuser + sys\n",
          sh, chez, c, c, c
        printf "m2.rss.%s\t%s\t%s\t%s\t%s\tKiB\t1\t%s\n", sh, chez, $4, $4, $4,
          "max RSS of vhc-backend compiling this module alone"
        found = 1
      }
      END { if (!found) exit 1 }' "$d/$sh/time" >> "$f" ||
      m2_die "bad time file $d/$sh/time"
    # Check: the own run gives the one run's bytes.
    if cmp -s "$d/$sh/obj/ghc-internal/$m.so" "$S/one/$1/obj/ghc-internal/$m.so"; then
      same=1
    else
      same=0
    fi
    row "m2.check.$sh.own-identical" $same bool "own run's .so = one run's" >> "$f"
    if [ $same -ne 1 ]; then
      echo "numbers.sh: $sh: own run's .so differs from the one run's" >&2
      exit 1
    fi
  done < "$S/one/$1/order"
}

# --- load I: the one run's objects, in compile order, against the
# build they were compiled with. Rows m2.load.SHORT, m2.load.SET (+
# -cpu -alloc -retained) and the process rows.
load_run() {
  f=$O/load.$1.tsv
  args=
  while read -r m sh; do
    args="$args $sh $S/one/$1/obj/ghc-internal/$m.so"
  done < "$S/one/$1/order"
  # $args: names and paths with no space.
  m2_scheme 3 "$S6_BUILD" 300 "$f" "$f.time" "$HERE/load-each.ss" m2.load "$set_name" \
    $args || exit 2
  m2_proc_rows "m2.load.$set_name" "$f.time" >> "$f"
}

# core_script OUT ARG...: core-read.ss with ARGs against the product
# build, under timeout, /usr/bin/time (OUT.time) and the pin; stdout to
# OUT. Exits 1 on a wrong result, 2 on anything else.
core_script() {
  cs_out=$1
  shift
  timeout -k 10 300 /usr/bin/time -f '%e %U %S %M' -o "$cs_out.time" \
    $pin "$SCHEME" -q --optimize-level 3 --libdirs "$full_libdirs" --libexts .sls \
    --script "$HERE/core-read.ss" "$@" > "$cs_out"
  cs_rc=$?
  case $cs_rc in
    0) ;;
    1) echo "numbers.sh: core-read.ss $1: wrong result" >&2; exit 1 ;;
    *) echo "numbers.sh: core-read.ss $1: exit $cs_rc" >&2; exit 2 ;;
  esac
}

# --- core I: the probe module's read, split, and its fasl round trip
# (core-read.ss). Rows m2.read.PROBE.*, m2.fasl.PROBE.*, checks, and
# the process rows m2.read.PROBE.process-*.
core_run() {
  f=$O/core.$1.tsv
  mkdir -p "$S/fasl" || m2_die "cannot make $S/fasl"
  core_script "$f" "$probe_short" "$BOOT_DIR/core/ghc-internal/$probe.vcore" "$S/fasl" \
    "$neg"
  m2_proc_rows "m2.read.$probe_short.process" "$f.time" >> "$f"
}

# --- fresh I: core_run's fasl files, each read by a fresh process
# before anything else, then compared with read-core's value. Rows
# m2.fasl.PROBE.fresh-read.CMP*, the checks, and the process rows
# m2.fasl.PROBE.fresh.CMP.process-*.
fresh_run() {
  f=$O/fresh.$1.tsv
  : > "$f"
  for cmp in cmpon cmpoff; do
    core_script "$f.$cmp" fresh "$probe_short" $cmp \
      "$BOOT_DIR/core/ghc-internal/$probe.vcore" "$S/fasl"
    cat "$f.$cmp" >> "$f"
    m2_proc_rows "m2.fasl.$probe_short.fresh.$cmp.process" "$f.$cmp.time" >> "$f"
  done
}

# --- The rounds.
t0=$(date +%s)
i=1
while [ $i -le $runs ]; do
  h "round-load.$i" "$(cut -d' ' -f1 /proc/loadavg 2>/dev/null || echo unknown)"
  one_run $i
  own_run $i
  load_run $i
  core_run $i
  fresh_run $i
  i=$((i + 1))
done
h wall "$(( $(date +%s) - t0 )) s"
order=$(cut -d' ' -f2 "$S/one/1/order" | tr '\n' ' ' | sed 's/ $//')
h order "$order"

# --- Merge each group over the runs.
for g in one own load core fresh; do
  files=
  i=1
  while [ $i -le $runs ]; do
    files="$files $O/$g.$i.tsv"
    i=$((i + 1))
  done
  # $files: paths with no space.
  s6_merge3 "$O/$g.merged.tsv" $files || exit 2
  emit < "$O/$g.merged.tsv"
done

# --- A fasl cache of the probe's Core (§14 item 10, option A), from
# the merged rows. Value: sum (or ratio) of medians; min and max: of
# the mins and maxes. Memory: the rows summed.
#   hit-hash.CMP   keyed by the .vcore's hash: bytes + hash + fresh read
#   hit-key.CMP    with a key that costs nothing (not measured): fresh read
#   miss.CMP       read-core + fasl-write
#   speedup-hash.CMP, speedup-key.CMP   read-core / hit (x)
cat "$O/core.merged.tsv" "$O/fresh.merged.tsv" |
  awk -F'\t' -v p="m2.read.$probe_short." -v q="m2.fasl.$probe_short." -v chez="$CHEZ" '
    { v[$1] = $3; lo[$1] = $4; hi[$1] = $5 }
    function row(t, a, b, c, unit, note) {
      printf "%s\t%s\t%.3f\t%.3f\t%.3f\t%s\t1\t%s\n", t, chez, a, b, c, unit, note
    }
    function need(t) {
      if (!(t in v)) { print "numbers.sh: no row " t > "/dev/stderr"; bad = 1; exit 2 }
    }
    END {
      if (bad) exit 2
      split("cmpon cmpoff", cmps, " ")
      for (i = 1; i <= 2; i++) {
        c = cmps[i]
        fr = q "fresh-read." c
        need(p "bytes"); need(p "hash"); need(p "all"); need(fr); need(q "write." c)
        all = p "all"
        hv = v[p "bytes"] + v[p "hash"] + v[fr]
        hlo = lo[p "bytes"] + lo[p "hash"] + lo[fr]
        hhi = hi[p "bytes"] + hi[p "hash"] + hi[fr]
        row(q "hit-hash." c, hv, hlo, hhi, "ms",
            "hit keyed by hash: bytes + hash + fresh read, CPU (memory: their rows)")
        row(q "hit-key." c, v[fr], lo[fr], hi[fr], "ms",
            "hit, free key (not measured): fresh read, CPU (memory: its rows)")
        row(q "miss." c, v[all] + v[q "write." c], lo[all] + lo[q "write." c],
            hi[all] + hi[q "write." c], "ms",
            "miss: read-core + fasl-write, CPU (memory: their rows)")
        row(q "speedup-hash." c, v[all] / hv, lo[all] / hhi, hi[all] / hlo, "x",
            "read-core / hit-hash; min, max: worst, best")
        row(q "speedup-key." c, v[all] / v[fr], lo[all] / hi[fr], hi[all] / lo[fr], "x",
            "read-core / hit-key; min, max: worst, best")
      }
    }' > "$O/cache.tsv" || m2_die "cannot derive the cache rows"
emit < "$O/cache.tsv"

# --- Sizes, from round 1's one-process run and the boot store. Sums for the set.
{
  while read -r m sh; do
    for what in so:$S/one/1/obj/ghc-internal/$m.so vbi:$S/one/1/obj/ghc-internal/$m.vbi \
                vcore:$BOOT_DIR/core/ghc-internal/$m.vcore; do
      b=$(wc -c < "${what#*:}") || m2_die "no ${what#*:}"
      row "m2.size.${what%%:*}.$sh" "$b" bytes "file size"
    done
  done < "$S/one/1/order"
} > "$O/sizes.tsv"
awk -F'\t' -v set="$set_name" -v chez="$CHEZ" '
  { split($1, p, "."); s[p[3]] += $3 }
  END {
    n = split("so vbi vcore", k, " ")
    for (i = 1; i <= n; i++)
      printf "m2.size.%s.%s\t%s\t%d\t%d\t%d\tbytes\t1\tsum of the set\n", k[i], set, chez,
        s[k[i]], s[k[i]], s[k[i]]
  }' "$O/sizes.tsv" >> "$O/sizes.tsv"
emit < "$O/sizes.tsv"

m2_guard_check
exit 0
