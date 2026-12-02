#!/bin/sh
# Spike S6 (S06.T03): Chez compile time on generated code. Not in the
# build, not in ci.
# Usage: BOOT_DIR=/abs/boot run.sh [--quick] SCHEME SCRATCH
#   SCHEME   the Chez binary (absolute)
#   SCRATCH  absolute dir outside the repo; we write only there:
#            rt-l2/ (runtime root), cap/ (the capture: objects, dumps),
#            id/, so/CFG/, gen/N/, rtd/, scale/, be/, rc/, kern/,
#            bin/ (the settings wrapper), out/ (per-process rows)
#   --quick  the 10 modules (no Classes), fewer configs, 1 run each.
#            About a minute once rt-l2 is built.
# Env: BOOT_DIR  the boot store (read only): BOOT_DIR/core/ghc-internal
#                has the 11 .vcore files. Required.
#      BENCH_CPU pins every timed process to that CPU (off by default).
#      S6_GROUPS the groups, from "chez gen load pass rtd scale backend
#                runhs kern" (default: all; --quick: all but runhs). The
#                capture, sizes and identity check run every time.
#                load needs chez.
#      S6_RUNS   processes per compile config (default 3, --quick 1).
#                For a short check of the full configs.
#      GHC       for runhs (default ghc).
# stdout: TSV, H rows then rows (README.md, "Rows"). Printed at the
# end, also on a failure (what ran so far).
# Needs make build (bin/vhc-backend and build/obj are used read only).
# Exit 0 ok, 1 wrong result (a check, a tests/run/hs program with cp0
# off, or a negative test that did not fail), 2 bad setup or timeout.
set -u

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$HERE/../m2-bench
. "$M2_BENCH/common.sh"

M2_QUICK=0
if [ "${1:-}" = --quick ]; then
  M2_QUICK=1
  shift
fi
[ $# -eq 2 ] || m2_die "usage: BOOT_DIR=... run.sh [--quick] SCHEME SCRATCH"
m2_init "$1" "$2"
. "$HERE/lib.sh"
s6_check_modules
s6_check_boot
[ -f "$M2_ROOT/build/.toolchain" ] || m2_die "no build: run make build"
m2_guard_start

S=$SCRATCH
O=$S/out
H=$S/h.tsv
ROWS=$S/rows.tsv
: > "$H"
: > "$ROWS"
# Print what we have on any exit: H rows first.
trap 'cat "$H" "$ROWS"' EXIT

if [ $M2_QUICK -eq 1 ]; then
  S6_GROUPS=${S6_GROUPS:-chez gen load pass rtd scale backend kern}
  runs=1
  # The 10: Classes is a leaf (nothing among the 11 imports it).
  mods=$(echo $S6_MODULES | tr ' ' '\n' | grep -v '^GHC.Internal.Classes$' | tr '\n' ' ')
  set_name=the10
else
  S6_GROUPS=${S6_GROUPS:-chez gen load pass rtd scale backend runhs kern}
  runs=3
  mods=$S6_MODULES
  set_name=the11
fi
runs=${S6_RUNS:-$runs}
case $runs in
  ''|*[!0-9]*|0) m2_die "S6_RUNS must be a count > 0: $runs" ;;
esac
for g in $S6_GROUPS; do
  case $g in
    chez|gen|load|pass|rtd|scale|backend|runhs|kern) ;;
    *) m2_die "S6_GROUPS: unknown group: $g" ;;
  esac
done

# Is group $1 in S6_GROUPS?
want() {
  case " $S6_GROUPS " in
    *" $1 "*) return 0 ;;
    *) return 1 ;;
  esac
}

if want load && ! want chez; then
  m2_die "S6_GROUPS: load needs chez (it loads chez's objects)"
fi

# Runs m2_scheme with the args; on a failure exits with its code.
must() {
  m2_scheme "$@"
  rc=$?
  if [ $rc -ne 0 ]; then
    [ $rc -eq 1 ] && echo "run.sh: wrong result: $6" >&2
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

# cfg_tag LEVEL CP0 TRIP: l3.cp0off.trip8 (harness config-tag).
cfg_tag() {
  case $2 in
    default) echo "l$1.cp0def.trip$3" ;;
    *) echo "l$1.cp0$2.trip$3" ;;
  esac
}

# cp0_tag CP0: off -> cp0off, default -> cp0def.
cp0_tag() {
  case $1 in
    default) echo cp0def ;;
    *) echo "cp0$1" ;;
  esac
}

# round_load GROUP I: the 1-min load at the start of round I, as an
# H row.
round_load() {
  h "$1-round-load.$2" "$(cut -d' ' -f1 /proc/loadavg 2>/dev/null || echo unknown)"
}

# Group wall clock, as H rows.
group_start() {
  gs_t0=$(date +%s)
}
group_end() {
  h "group-wall.$1" "$(( $(date +%s) - gs_t0 )) s"
}

m2_h_rows spikes/s6-compile/run.sh >> "$H"
h groups "$S6_GROUPS"
h runs "$runs"
h set "$set_name"
h boot-dir "$BOOT_DIR"
h dump-level 3
# Every compile.ss compile and passes.ss run is against rt-l2. The
# chez rows name level, cp0 and trip; the rest say theirs.
h config rtl2
echo '(display (collect-trip-bytes))' > "$S/trip.ss"
h trip-default-bytes "$(timeout 30 "$SCHEME" -q --script "$S/trip.ss")"

RT2=$S/rt-l2
SCHEME=$SCHEME timeout -k 10 400 sh "$M2_BENCH/runtime-obj.sh" 2 "$RT2" \
  > "$O/rt-l2.tsv" || exit 2

# --- Capture: one vhc-backend run with --dump-scheme (README, Method).
group_start
s6_capture "$SCHEME" "$S/cap" 900 --dump $mods || exit 2
m2_proc_rows s6.capture "$S/cap/time" | emit
group_end capture
order=$(cut -d' ' -f2 "$S/cap/order" | tr '\n' ' ' | sed 's/ $//')
h the11-order "$order"

# --- Sizes.
for sh in $order; do
  m=$(grep " $sh\$" "$S/cap/order" | cut -d' ' -f1)
  must 2 "" 120 "$O/size.$sh.tsv" "$O/size.$sh.time" "$HERE/prep.ss" sizes \
    "s6.size.$sh" "$S/cap/dump/$sh.ss"
  emit < "$O/size.$sh.tsv"
  for what in vcore:$BOOT_DIR/core/ghc-internal/$m.vcore dump:$S/cap/dump/$sh.ss \
              so:$S/cap/obj/ghc-internal/$m.so; do
    b=$(wc -c < "${what#*:}")
    printf 's6.size.%s.%s\t%s\t%s\t%s\t%s\tbytes\t1\t%s\n' "$sh" "${what%%:*}" "$CHEZ" \
      "$b" "$b" "$b" "file size" | emit
  done
done

# --- Identity: each dump, compiled by compile.ss against build/obj (the
# runtime vhc-backend used), gives the same bytes as vhc-backend's .so.
# So reading the dump back loses nothing.
group_start
mkdir -p "$S/id" || m2_die "cannot make $S/id"
for sh in $order; do
  m=$(grep " $sh\$" "$S/cap/order" | cut -d' ' -f1)
  must 3 "$S6_BUILD" 300 "$O/id.$sh.tsv" "$O/id.$sh.time" "$M2_BENCH/compile.ss" \
    compile --level 3 --cp0 default --trip 8 --tag "s6.id.$sh" --so "$S/id/$sh.so" \
    "$S/cap/dump/$sh.ss"
  if cmp -s "$S/id/$sh.so" "$S/cap/obj/ghc-internal/$m.so"; then
    same=1
  else
    same=0
  fi
  printf 's6.check.%s.so-identical\t%s\t%s\t%s\t%s\tbool\t1\t%s\n' "$sh" "$CHEZ" \
    $same $same $same "compile.ss's .so = vhc-backend's" | emit
  if [ $same -ne 1 ]; then
    echo "run.sh: $sh: the dump does not compile to vhc-backend's bytes" >&2
    exit 1
  fi
done
# The check can fail: CString with cp0 off gives other bytes.
must 3 "$S6_BUILD" 300 "$O/id-neg.tsv" "$O/id-neg.time" "$M2_BENCH/compile.ss" \
  compile --level 3 --cp0 off --trip 8 --tag s6.id-neg --so "$S/id/neg.so" \
  "$S/cap/dump/CString.ss"
if cmp -s "$S/id/neg.so" "$S/cap/obj/ghc-internal/GHC.Internal.CString.so"; then
  echo "run.sh: identity check broken: cp0 off gave the same bytes" >&2
  exit 1
fi
h identity-negative ok
group_end identity

# compile_one I TAG CFGTAG LEVEL CP0 TRIP FORMS SO: run I of the
# compile of FORMS into SO, in a fresh process; rows in
# $O/TAG.CFGTAG.I.tsv.
compile_one() {
  co_out=$O/$2.$3.$1.tsv
  must 3 "$RT2" 600 "$co_out" "$co_out.time" "$M2_BENCH/compile.ss" compile \
    --level "$4" --cp0 "$5" --trip "$6" --tag "$2.$3" --so "$8" "$7"
  m2_proc_rows "$2.$3" "$co_out.time" >> "$co_out"
}

# merge_runs RUNS TAG CFGTAG: emits the merged rows TAG.CFGTAG* of runs
# 1..RUNS.
merge_runs() {
  mr_files=
  mr_i=1
  while [ $mr_i -le "$1" ]; do
    mr_files="$mr_files $O/$2.$3.$mr_i.tsv"
    mr_i=$((mr_i + 1))
  done
  # $mr_files: paths with no space, split on purpose.
  s6_merge3 "$O/$2.$3.merged.tsv" $mr_files || exit 2
  emit < "$O/$2.$3.merged.tsv"
}

# compile_runs RUNS TAG CFGTAG LEVEL CP0 TRIP FORMS SO: RUNS runs in a
# row, then merge_runs.
compile_runs() {
  cr_i=1
  while [ $cr_i -le "$1" ]; do
    compile_one $cr_i "$2" "$3" "$4" "$5" "$6" "$7" "$8"
    cr_i=$((cr_i + 1))
  done
  merge_runs "$1" "$2" "$3"
}

# The configs: "LEVEL CP0 TRIP" per line.
if [ $M2_QUICK -eq 1 ]; then
  chez_cfgs="3 off 8
3 default 8
3 default 64
2 default 8"
  gen_cfgs="3 off 8
3 default 8"
  gen_sizes=300
  cp0s="off default"
  load_levels=3
  pass_mods=Tuple
  rtd_mods=Types
else
  chez_cfgs=
  for trip in 8 64; do
    for lv in 3 2; do
      for cp0 in off once default; do
        chez_cfgs="$chez_cfgs$lv $cp0 $trip
"
      done
    done
  done
  gen_cfgs=$(echo "$chez_cfgs" | grep '^3 ')
  gen_sizes="300 3000 30000"
  cp0s="off once default"
  load_levels="2 3"
  pass_mods="Types Tuple Classes"
  rtd_mods="Types Classes"
fi

# --- gen-program modules (D182's unit): one library form each, for
# scaling. Made when gen or pass needs them (pass uses gen-3000).
if want gen || want pass; then
  for n in $gen_sizes 3000; do
    [ -f "$S/gen/$n/module.ss" ] && continue
    mkdir -p "$S/gen/$n" || m2_die "cannot make $S/gen/$n"
    timeout -k 10 120 "$SCHEME" -q --script "$M2_ROOT/spikes/chez-pin/gen-program.ss" \
      0 "$n" "$S/gen/$n" || m2_die "gen-program.ss $n failed"
  done
fi

# Every timed group is run-major: run 1 of every config, then run 2,
# ... So a slow spell of the machine hits one run of several configs,
# and the median drops it, not all runs of one config (the first full
# runs had that: README, Method). The 1-min load at the start of each
# round is an H row (GROUP-round-load.I).

# --- chez: the dumps x configs.
if want chez; then
  group_start
  i=1
  while [ $i -le $runs ]; do
    round_load chez $i
    echo "$chez_cfgs" | while read -r lv cp0 trip; do
      [ -n "$lv" ] || continue
      c=$(cfg_tag "$lv" "$cp0" "$trip")
      mkdir -p "$S/so/$c" || m2_die "cannot make $S/so/$c"
      for sh in $order; do
        compile_one $i "s6.chez.$sh" "$c" "$lv" "$cp0" "$trip" "$S/cap/dump/$sh.ss" \
          "$S/so/$c/$sh.so"
      done
    done || exit $?
    i=$((i + 1))
  done
  echo "$chez_cfgs" | while read -r lv cp0 trip; do
    [ -n "$lv" ] || continue
    c=$(cfg_tag "$lv" "$cp0" "$trip")
    for sh in $order; do
      merge_runs "$runs" "s6.chez.$sh" "$c"
    done
    # load needs only the trip8 sets.
    [ "$trip" = 8 ] || rm -rf "$S/so/$c"
  done || exit $?
  group_end chez
fi

# --- gen: gen-program modules x configs, then each trip8 object is
# checked: (fE 7) gives module.expect's value. gen-30000 takes about
# 20 s per compile: trip8 only.
if want gen; then
  group_start
  gen_jobs=
  for n in $gen_sizes; do
    gen_jobs="$gen_jobs$(echo "$gen_cfgs" | while read -r lv cp0 trip; do
      [ -n "$lv" ] || continue
      [ "$n" = 30000 ] && [ "$trip" != 8 ] && continue
      echo "$n $lv $cp0 $trip"
    done)
"
  done
  i=1
  while [ $i -le $runs ]; do
    round_load gen $i
    echo "$gen_jobs" | while read -r n lv cp0 trip; do
      [ -n "$n" ] || continue
      c=$(cfg_tag "$lv" "$cp0" "$trip")
      mkdir -p "$S/gen/$n/$c" || m2_die "cannot make $S/gen/$n/$c"
      compile_one $i "s6.chez.gen-$n" "$c" "$lv" "$cp0" "$trip" "$S/gen/$n/module.ss" \
        "$S/gen/$n/$c/gen-$n.so"
    done || exit $?
    i=$((i + 1))
  done
  echo "$gen_jobs" | while read -r n lv cp0 trip; do
    [ -n "$n" ] || continue
    c=$(cfg_tag "$lv" "$cp0" "$trip")
    merge_runs "$runs" "s6.chez.gen-$n" "$c"
    if [ "$trip" = 8 ]; then
      must 3 "$RT2" 120 "$O/gencheck.$n.$c" "$O/gencheck.$n.$c.time" \
        "$HERE/gen-check.ss" "$S/gen/$n/$c/gen-$n.so" "$S/gen/$n/module.expect"
    fi
  done || exit $?
  h gen-check ok
  # The check can fail: a wrong expected value exits 1.
  echo '(f1 7) -1' > "$S/gen/bad.expect"
  c=$(echo "$gen_cfgs" | head -n 1 |
        { read -r lv cp0 trip; cfg_tag "$lv" "$cp0" "$trip"; })
  m2_scheme 3 "$RT2" 120 "$O/gencheck-neg" "$O/gencheck-neg.time" "$HERE/gen-check.ss" \
    "$S/gen/300/$c/gen-300.so" "$S/gen/bad.expect" 2> "$O/gencheck-neg.err"
  rc=$?
  if [ $rc -ne 1 ]; then
    echo "run.sh: gen-check wrong-result path broken: gave $rc, want 1" >&2
    exit 1
  fi
  group_end gen
fi

# --- load: the trip8 objects of the set, in compile order, against
# rt-l2. Rows s6.load.SET.CFG-load (all files) and s6.load.SHORT.CFG-load.
if want load; then
  group_start
  i=1
  while [ $i -le $runs ]; do
    round_load load $i
    for lv in $load_levels; do
      for cp0 in $cp0s; do
        c=l$lv.$(cp0_tag "$cp0")
        sos=
        for sh in $order; do
          sos="$sos $S/so/$c.trip8/$sh.so"
        done
        f=$O/load.$c.$i.tsv
        # $sos: paths with no space.
        must 3 "$RT2" 300 "$f.raw" "$f.time" "$M2_BENCH/compile.ss" load \
          --tag s6.load.X $sos
        m2_proc_rows s6.load.X "$f.time" >> "$f.raw"
        # s6.load.X-load -> s6.load.SET.CFG-load; s6.load.X.SHORT-load ->
        # s6.load.SHORT.CFG-load.
        awk -v set="$set_name" -v cfg="$c" 'BEGIN { FS = OFS = "\t" }
          {
            t = $1
            sub(/^s6\.load\.X/, "", t)
            if (substr(t, 1, 1) == ".") {
              short = substr(t, 2)
              sub(/-load$/, "", short)
              $1 = "s6.load." short "." cfg "-load"
            } else {
              $1 = "s6.load." set "." cfg t
            }
            print
          }' "$f.raw" > "$f"
      done
    done
    i=$((i + 1))
  done
  for lv in $load_levels; do
    for cp0 in $cp0s; do
      c=l$lv.$(cp0_tag "$cp0")
      files=
      i=1
      while [ $i -le $runs ]; do
        files="$files $O/load.$c.$i.tsv"
        i=$((i + 1))
      done
      # $files: paths with no space.
      s6_merge3 "$O/load.$c.merged.tsv" $files || exit 2
      emit < "$O/load.$c.merged.tsv"
    done
  done
  group_end load
fi

# --- pass: Chez's own pass times, one process per module and cp0.
if want pass; then
  group_start
  mkdir -p "$S/pass" || m2_die "cannot make $S/pass"
  for name in $pass_mods gen-3000; do
    case $name in
      gen-*) forms=$S/gen/${name#gen-}/module.ss ;;
      *) forms=$S/cap/dump/$name.ss ;;
    esac
    for cp0 in $cp0s; do
      ct=$(cp0_tag "$cp0")
      must 3 "$RT2" 600 "$O/pass.$name.$ct.tsv" "$O/pass.$name.$ct.time" \
        "$HERE/passes.ss" --level 3 --cp0 "$cp0" --name "s6.pass.$name" --cfg "l3.$ct" \
        --so "$S/pass/$name.so" "$forms"
      emit < "$O/pass.$name.$ct.tsv"
    done
  done
  group_end pass
fi

# --- rtd: the %rtd variants (prep.ss), at l3.cp0def.trip8. Same bytes
# as base, or exit 1.
if want rtd; then
  group_start
  mkdir -p "$S/rtd" || m2_die "cannot make $S/rtd"
  for sh in $rtd_mods; do
    cp "$S/cap/dump/$sh.ss" "$S/rtd/$sh.base.ss" || m2_die "cannot copy $sh"
    for v in memo hoist; do
      must 2 "" 300 "$O/rtd.$sh.$v.out" "$O/rtd.$sh.$v.time" "$HERE/prep.ss" variant \
        "$v" "$S/cap/dump/$sh.ss" "$S/rtd/$sh.$v.ss"
    done
  done
  i=1
  while [ $i -le $runs ]; do
    round_load rtd $i
    for sh in $rtd_mods; do
      for v in base memo hoist; do
        compile_one $i "s6.rtd.$sh.$v" l3.cp0def.trip8 3 default 8 "$S/rtd/$sh.$v.ss" \
          "$S/rtd/$sh.$v.so"
      done
    done
    i=$((i + 1))
  done
  for sh in $rtd_mods; do
    for v in base memo hoist; do
      merge_runs "$runs" "s6.rtd.$sh.$v" l3.cp0def.trip8
    done
    for v in memo hoist; do
      if cmp -s "$S/rtd/$sh.$v.so" "$S/rtd/$sh.base.so"; then
        same=1
      else
        same=0
      fi
      printf 's6.check.%s.rtd-%s-identical\t%s\t%s\t%s\t%s\tbool\t1\t%s\n' "$sh" "$v" \
        "$CHEZ" $same $same $same ".so = base's" | emit
      if [ $same -ne 1 ]; then
        echo "run.sh: rtd $v changes the code of $sh" >&2
        exit 1
      fi
    done
  done
  group_end rtd
fi

# --- scale: one module cut into pieces (prep.ss slice): the first K
# defines, and the defines after the first 4000 alone, at
# l3.cp0def.trip8. If the cost is additive per define, the suffix costs
# what the whole module costs more than its first 4000 defines
# (derive.ss: s6.scale.M.suffix-ratio). Rows s6.scale.M.PIECE.CFG.
if want scale; then
  group_start
  if [ $M2_QUICK -eq 1 ]; then
    scale_mod=Types
    scale_pieces="prefix-1000:0:1000 prefix-4000:0:4000 all:0:all suffix-4000:4000:all"
  else
    scale_mod=Classes
    scale_pieces="prefix-1000:0:1000 prefix-2000:0:2000 prefix-4000:0:4000 all:0:all
suffix-4000:4000:all"
  fi
  h scale-module "$scale_mod"
  mkdir -p "$S/scale" || m2_die "cannot make $S/scale"
  for pc in $scale_pieces; do
    name=${pc%%:*}
    range=${pc#*:}
    must 2 "" 300 "$O/scale.$name.out" "$O/scale.$name.time" "$HERE/prep.ss" slice \
      "$S/cap/dump/$scale_mod.ss" "$S/scale/$name.ss" "${range%:*}" "${range#*:}"
  done
  i=1
  while [ $i -le $runs ]; do
    round_load scale $i
    for pc in $scale_pieces; do
      name=${pc%%:*}
      compile_one $i "s6.scale.$scale_mod.$name" l3.cp0def.trip8 3 default 8 \
        "$S/scale/$name.ss" "$S/scale/$name.so"
    done
    i=$((i + 1))
  done
  for pc in $scale_pieces; do
    merge_runs "$runs" "s6.scale.$scale_mod.${pc%%:*}" l3.cp0def.trip8
  done
  group_end scale
fi

WRAP=$(s6_wrapper "$S/bin")

# --- backend: vhc-backend on the set through the settings wrapper.
# The process RSS row (total.CFG-rss) covers the per-module chez rows:
# one process compiles all modules.
if want backend; then
  group_start
  if [ $M2_QUICK -eq 1 ]; then
    be_cfgs="off 8"
  else
    be_cfgs="default 8
default 64
off 8"
  fi
  i=1
  while [ $i -le $runs ]; do
    round_load backend $i
    echo "$be_cfgs" | while read -r cp0 trip; do
      [ -n "$cp0" ] || continue
      c=$(cp0_tag "$cp0").trip$trip
      d=$S/be/$c.$i
      (
        S6_CP0=$cp0 S6_TRIP=$trip
        export S6_CP0 S6_TRIP
        s6_capture "$WRAP" "$d" 900 $mods
      ) || exit 2
      f=$O/be.$c.$i.tsv
      s6_timing_rows "s6.backend.$set_name" "$c" "$d/timings.txt" > "$f"
      m2_proc_rows "s6.backend.$set_name.total.$c" "$d/time" >> "$f"
      # The chez phase of the big modules.
      awk -v cfg="$c" -v chez="$CHEZ" '
        $1 == "timing" && $4 == "chez" {
          short = $3
          sub(/^GHC\.Internal\./, "", short)
          gsub(/\./, "-", short)
          if (short == "Types" || short == "Tuple" || short == "Classes")
            printf "s6.backend.%s.chez.%s\t%s\t%s\t%s\t%s\tms\t1\t%s\n", short, cfg, chez,
              $5, $5, $5, "vhc-backend chez phase CPU (memory: the total.CFG-rss row)"
        }' "$d/timings.mod" >> "$f"
      rm -rf "$d"
    done || exit $?
    i=$((i + 1))
  done
  echo "$be_cfgs" | while read -r cp0 trip; do
    [ -n "$cp0" ] || continue
    c=$(cp0_tag "$cp0").trip$trip
    files=
    i=1
    while [ $i -le $runs ]; do
      files="$files $O/be.$c.$i.tsv"
      i=$((i + 1))
    done
    # $files: paths with no space.
    s6_merge3 "$O/be.$c.merged.tsv" $files || exit 2
    emit < "$O/be.$c.merged.tsv"
  done || exit $?
  group_end backend
fi

# --- runhs: tools/run-check.ss with every scheme --script through the
# wrapper at cp0 off: the 11 and the programs of tests/run/hs at -O0
# and -O1. Status 1 (a program gives another output) exits 1.
if want runhs; then
  group_start
  ghc=${GHC:-ghc}
  command -v "$ghc" > /dev/null || m2_die "runhs: no GHC ($ghc)"
  [ -f "$M2_ROOT/build/plugin/libvhc-export.so" ] ||
    m2_die "runhs: no plugin: make plugin"
  ychr_dir=$(sed -n 's/^ychr dir: //p' "$M2_ROOT/build/.toolchain")
  [ -n "$ychr_dir" ] || m2_die "runhs: no ychr dir in build/.toolchain"
  rm -rf "$S/rc" || m2_die "cannot wipe $S/rc"
  mkdir -p "$S/rc/obj" "$S/rc/work" || m2_die "cannot make $S/rc"
  real=$SCHEME
  (
    cd "$M2_ROOT" || exit 2
    # run-check runs (scheme-bin) --script bin/vhc-backend and bin/vhc-run:
    # the wrapper. run-check itself runs on the real scheme.
    SCHEME=$WRAP GHC=$ghc TIMEOUT="timeout -k 10" S6_CP0=off S6_TRIP=default
    export SCHEME GHC TIMEOUT S6_CP0 S6_TRIP
    timeout -k 10 1800 "$real" \
      --libdirs ".::build/obj:build/gen:$ychr_dir/scheme::build/ychr-rt" --libexts .sls \
      --program tools/run-check.ss "$BOOT_DIR/core" "$S/rc/obj" "$S/rc/work" \
      > "$O/runhs.out" 2> "$O/runhs.err"
  )
  rc_status=$?
  ok=$(awk -F'\t' '$NF == "ok"' "$S/rc/work/programs.tsv" 2>/dev/null | wc -l)
  all=$(grep -c . "$S/rc/work/programs.tsv" 2>/dev/null)
  all=${all:-0}
  printf 's6.check.runhs.ok.cp0off\t%s\t%s\t%s\t%s\tcount\t1\t%s\n' "$CHEZ" "$ok" "$ok" \
    "$ok" "programs ok of $all (each at -O0 and -O1), run-check status $rc_status" | emit
  h runhs-status "$rc_status"
  # The wrapper took effect: run-check's CString is the bytes of the
  # identity group's cp0-off compile.
  if cmp -s "$S/rc/obj/ghc-internal/GHC.Internal.CString.so" "$S/id/neg.so"; then
    h runhs-cp0off-applied yes
  else
    echo "run.sh: runhs: CString is not the cp0-off bytes: the wrapper did not apply" >&2
    exit 2
  fi
  awk -F'\t' -v chez="$CHEZ" '
    NF >= 6 {
      short = $1
      sub(/^GHC\.Internal\./, "", short)
      gsub(/\./, "-", short)
      printf "s6.backend.rc.%s.chez.cp0off\t%s\t%s\t%s\t%s\tms\t1\t%s\n", short, chez,
        $6, $6, $6, "run-check modules.tsv chez column (CPU; memory: peak-rss row)"
    }' "$S/rc/work/modules.tsv" | emit
  # run-check prints the peak RSS of its vhc-backend and vhc-run runs,
  # in MiB (it says MB).
  rss=$(sed -n 's/^peak RSS \([0-9]*\) MB.*/\1/p' "$O/runhs.out")
  [ -n "$rss" ] || m2_die "runhs: no peak RSS line in $O/runhs.out"
  printf 's6.backend.rc.peak-rss.cp0off\t%s\t%s\t%s\t%s\tMiB\t1\t%s\n' "$CHEZ" "$rss" \
    "$rss" "$rss" "run-check: max RSS of its vhc-backend and vhc-run runs" | emit
  group_end runhs
  case $rc_status in
    0) ;;
    1) echo "run.sh: tests/run/hs fails with cp0 off: see $O/runhs.out, $O/runhs.err" >&2
       exit 1 ;;
    *) echo "run.sh: run-check status $rc_status: see $O/runhs.err" >&2
       exit 2 ;;
  esac
fi

# --- kern: the S2 and S3 baselines compiled at each cp0, checked, and
# timed by their own bench.ss. Rows s6.kern.ORIGTAG with the cp0 part
# added (s6_retag).
if want kern; then
  group_start
  S2=$M2_ROOT/spikes/s2-dispatch
  S3=$M2_ROOT/spikes/s3-int64
  if [ $M2_QUICK -eq 1 ]; then
    kern_cp0s="off default"
    s2_groups=force
    s3_groups=
  else
    kern_cp0s="off once default"
    s2_groups="dispatch force calls"
    s3_groups="fast slow op float"
  fi
  # As s2-dispatch/run.sh.
  s2_check_dispatch="--check main:S2Dispatch.check 1000 85097"
  s2_check_force="--check main:S2Force.check 1000 8000"
  s2_check_calls="--check main:S2Calls.check 1000 9049000"
  if [ $M2_QUICK -eq 1 ]; then
    kern_runs=2
  else
    kern_runs=5
  fi
  for cp0 in $kern_cp0s; do
    ct=$(cp0_tag "$cp0")
    K=$S/kern/$ct
    # Fresh objects: a reused SCRATCH must not keep old kernels.
    rm -rf "$K" || m2_die "cannot wipe $K"
    mkdir -p "$K" || m2_die "cannot make $K"
    if [ $M2_QUICK -eq 1 ]; then
      n=2000
    elif [ "$cp0" = off ]; then
      n=1000000
    else
      n=10000000
    fi
    h "kern-n.$ct" "$n"
    must 3 "$RT2" 300 "$O/kern.$ct.S2Lib.tsv" "$O/kern.$ct.S2Lib.time" \
      "$M2_BENCH/compile.ss" compile --level 3 --cp0 "$cp0" --trip default \
      --tag "s2.compile.S2Lib" --so "$K/S2Lib.so" "$S2/baseline/S2Lib.ss"
    for g in $s2_groups; do
      case $g in
        dispatch) mod=S2Dispatch var=eqchain chk=$s2_check_dispatch ;;
        force) mod=S2Force var=base chk=$s2_check_force ;;
        calls) mod=S2Calls var=base chk=$s2_check_calls ;;
      esac
      # $chk: no space in a part, split on purpose.
      must 3 "$RT2" 300 "$O/kern.$ct.$mod.tsv" "$O/kern.$ct.$mod.time" \
        "$M2_BENCH/compile.ss" compile --level 3 --cp0 "$cp0" --trip default \
        --tag "s2.compile.$mod" --so "$K/$mod.so" --preload "$K/S2Lib.so" $chk \
        "$S2/baseline/$mod.ss"
      t=s2.run.$g.$var.rtl2
      (
        M2_N=$n M2_RUNS=$kern_runs
        export M2_N M2_RUNS
        must 3 "$RT2" 900 "$O/kern.$ct.$t.tsv" "$O/kern.$ct.$t.time" "$S2/bench.ss" \
          "$g" "$var" 2 "$K/S2Lib.so" "$K/$mod.so"
      ) || exit $?
      { cat "$O/kern.$ct.$t.tsv"; m2_proc_rows "$t" "$O/kern.$ct.$t.time"; } |
        s6_retag s2 s6.kern.s2 "$ct" | emit
    done
    for g in $s3_groups; do
      case $g in
        fast) mod=S3Fast cfg=- ;;
        slow) mod=S3Slow cfg=- ;;
        op) mod=S3Op cfg=- ;;
        float) mod=S3Float cfg=rtl2 ;;
      esac
      must 3 "$RT2" 300 "$O/kern.$ct.$mod.tsv" "$O/kern.$ct.$mod.time" \
        "$M2_BENCH/compile.ss" compile --level 3 --cp0 "$cp0" --trip default \
        --tag "s3.compile.$mod" --so "$K/$mod.so" "$S3/baseline/$mod.ss"
      t=s3.run.$g.base.rtl2
      (
        # S3's sizes: full, or max 256 (n/30) in --quick.
        M2_RUNS=$kern_runs S3_SPIKE=$S3
        export M2_QUICK M2_RUNS S3_SPIKE
        must 3 "$RT2" 1200 "$O/kern.$ct.$t.tsv" "$O/kern.$ct.$t.time" "$S3/bench.ss" \
          "$g" base "$cfg" "$K/$mod.so"
      ) || exit $?
      { cat "$O/kern.$ct.$t.tsv"; m2_proc_rows "$t" "$O/kern.$ct.$t.time"; } |
        s6_retag s3 s6.kern.s3 "$ct" | emit
    done
  done
  # Negative tests: a wrong --check value, and M2_WRONG=1, exit 1.
  K=$S/kern/cp0off
  m2_scheme 3 "$RT2" 300 "$O/kern-neg-check.tsv" "$O/kern-neg-check.time" \
    "$M2_BENCH/compile.ss" compile --level 3 --cp0 off --trip default \
    --tag s6.neg --so "$K/neg.so" --preload "$K/S2Lib.so" \
    --check main:S2Force.check 1000 8001 "$S2/baseline/S2Force.ss" \
    2> "$O/kern-neg-check.err"
  rc=$?
  if [ $rc -ne 1 ]; then
    echo "run.sh: --check wrong-result path broken: gave $rc, want 1" >&2
    exit 1
  fi
  (
    M2_N=2000 M2_RUNS=1 M2_WRONG=1
    export M2_N M2_RUNS M2_WRONG
    m2_scheme 3 "$RT2" 120 "$O/kern-neg-wrong.tsv" "$O/kern-neg-wrong.time" \
      "$S2/bench.ss" force base 2 "$K/S2Lib.so" "$K/S2Force.so" 2> "$O/kern-neg-wrong.err"
  )
  rc=$?
  if [ $rc -ne 1 ]; then
    echo "run.sh: M2_WRONG path broken on the cp0-off object: gave $rc, want 1" >&2
    exit 1
  fi
  h kern-negative ok
  group_end kern
fi

# --- Negative setup tests: no BOOT_DIR, a relative BOOT_DIR: exit 2.
for b in unset relative; do
  if [ $b = unset ]; then
    (unset BOOT_DIR; sh "$HERE/run.sh" --quick "$SCHEME" "$S/neg-boot") \
      > /dev/null 2> "$O/neg-boot.$b.err"
  else
    BOOT_DIR=build/boot sh "$HERE/run.sh" --quick "$SCHEME" "$S/neg-boot" \
      > /dev/null 2> "$O/neg-boot.$b.err"
  fi
  rc=$?
  if [ $rc -ne 2 ]; then
    echo "run.sh: BOOT_DIR $b gave $rc, want 2" >&2
    exit 1
  fi
done
h boot-negative ok

# --- Derived rows: sums, savings, orientation (derive.ss).
must 2 "" 120 "$O/derive.tsv" "$O/derive.time" "$HERE/derive.ss" "$ROWS" \
  "$M2_ROOT/bench/results/2026-11-25/step0/b.phases.tsv" "$set_name" $order
emit < "$O/derive.tsv"

h load-end "$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo unknown)"
m2_guard_check
exit 0
