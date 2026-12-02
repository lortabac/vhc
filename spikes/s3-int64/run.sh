#!/bin/sh
# Spike S3 (S06.T02): exact 64-bit Int#/Word#, Float# flsingle. Not in
# the build, not in ci.
# Usage: run.sh [--quick] SCHEME SCRATCH
#   SCHEME   the Chez binary (absolute)
#   SCRATCH  absolute dir outside the repo; we write only there:
#            rt-l2/, rt-l3/ (runtime roots, m2-bench), rt-guarded/,
#            rt-score/, rt-tlv/, rt-nowrap/ (variant roots,
#            rt-variant.sh), so/ROOT/ (the
#            compiled kernels), opt/ (expand/optimize of the kernels
#            against their roots), out/ (per-process rows, probes)
#   --quick  sizes max 256 (n/30), 2 rounds. About 15 s, from an empty
#            SCRATCH too (every run builds the variant roots again).
# Env: BENCH_CPU pins every timed process to that CPU (off by default).
#      S3_GROUPS  the groups to time, from "fast slow op float" (the
#                 default: all). The roots, probes, compiles and opt
#                 checks run every time.
# stdout: TSV, H rows then rows (README.md, "Rows").
# Needs no make build: the kernels are the committed baseline/ and
# variants/ files. regen.sh checks they match today's codegen.
# Exit 0 ok, 1 wrong result (or the M2_WRONG test did not fail), 2 bad
# setup, timeout, or a guarded op that Chez does not inline.
set -u

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$HERE/../m2-bench
. "$M2_BENCH/common.sh"

M2_QUICK=0
if [ "${1:-}" = --quick ]; then
  M2_QUICK=1
  shift
fi
[ $# -eq 2 ] || m2_die "usage: run.sh [--quick] SCHEME SCRATCH"
m2_init "$1" "$2"
m2_guard_start

# A variant root (rt-variant.sh) has its own copy of the sources: its
# srcdir file names it. Replaces common.sh's version.
m2_libdirs() {
  if [ -f "$1/srcdir" ]; then
    echo "$(cat "$1/srcdir")::$1/obj:$1/build/gen"
  else
    echo "$M2_ROOT::$1/obj:$1/build/gen"
  fi
}

S=$SCRATCH
O=$S/out
mkdir -p "$S/opt" || m2_die "cannot make $S/opt"
if [ $M2_QUICK -eq 1 ]; then
  M2_RUNS=2
else
  M2_RUNS=5
fi
S3_SPIKE=$HERE
export M2_RUNS M2_QUICK S3_SPIKE
S3_GROUPS=${S3_GROUPS:-fast slow op float}
for g in $S3_GROUPS; do
  case $g in
    fast|slow|op|float) ;;
    *) m2_die "S3_GROUPS: unknown group: $g" ;;
  esac
done

want() {
  case " $S3_GROUPS " in
    *" $1 "*) return 0 ;;
    *) return 1 ;;
  esac
}

# rt_tag ROOT: the root as a tag part, with no "-" (the metric
# separator): rt-l2 -> rtl2, rt-guarded -> rtguarded.
rt_tag() {
  echo "$1" | tr -d -
}

# Runs m2_scheme with the args; on a failure exits with its code.
must() {
  m2_scheme "$@"
  rc=$?
  if [ $rc -ne 0 ]; then
    [ $rc -eq 1 ] && echo "run.sh: wrong result: $6" >&2
    exit $rc
  fi
}

m2_h_rows spikes/s3-int64/run.sh
printf 'H\trounds\t%s\n' "$M2_RUNS"
printf 'H\tgroups\t%s\n' "$S3_GROUPS"
# Fixed: generated code at level 3, cp0 default, trip default. The int
# rows name their root by the variant (base, fx, fx-CLASS: rt-l2;
# base-l3: rt-l3; guarded: rt-guarded; base-score: rt-score;
# guarded-tlv: rt-tlv; nowrap: rt-nowrap); the float rows by
# rtl2/rtl3. Compile and process tags end in the root's tag part
# (rt_tag).
printf 'H\tconfig\tl3.cp0def.tripdef\n'

# Runtime roots. rt-l2 and rt-l3 as m2-bench makes them.
for lv in 2 3; do
  SCHEME=$SCHEME timeout -k 10 400 sh "$M2_BENCH/runtime-obj.sh" $lv "$S/rt-l$lv" \
    > "$O/rt-l$lv.tsv" || exit 2
done

# probe ROOT NAME [SET]: the inline probe against ROOT, into
# $O/probe.NAME. SET: guarded (default) or nowrap. Returns 0 if every
# op of SET is inlined, else 1.
probe() {
  must 2 "$1" 120 "$O/probe.$2" "$O/probe.$2.time" "$HERE/probe-inline.ss" "$2" \
    "${3:-guarded}"
  grep -q "^$2 all-inlined: yes" "$O/probe.$2"
}

# H rows of a probe: the ops that stay calls, at level 3.
probe_rows() {
  sed -n -e "s/^$1 l3 \\(calls\\): /\\1 /p" \
    -e "s/^$1 l3 \\(guarded-calls\\): /\\1 /p" "$O/probe.$1" |
    while read -r what list; do
      printf 'H\tinline.%s.%s\t%s\n' "$1" "$what" "$list"
    done
}

probe "$S/rt-l2" base
probe_rows base

# rt-guarded: the smallest cp0-score-limit of 20, 30, 40, 60 at which
# Chez inlines every guarded op (README, "Inlining").
score=
for sc in 20 30 40 60; do
  SCHEME=$SCHEME timeout -k 10 400 sh "$HERE/rt-variant.sh" guarded "$sc" \
    "$S/rt-guarded" "$HERE/variants/rt/primops-int.sls" || exit 2
  probe "$S/rt-guarded" "guarded-s$sc"
  rc=$?
  probe_rows "guarded-s$sc"
  if [ $rc -eq 0 ]; then
    score=$sc
    break
  fi
done
[ -n "$score" ] || m2_die "no score up to 60 inlines every guarded op"
printf 'H\tguarded-score\t%s\n' "$score"

# rt-score: today's runtime at the same score (the base-score control).
SCHEME=$SCHEME timeout -k 10 400 sh "$HERE/rt-variant.sh" score "$score" "$S/rt-score" \
  || exit 2
probe "$S/rt-score" score
probe_rows score

# rt-tlv: rt-guarded with top-level-value for the slow path (the op
# rows' guarded-tlv variant).
SCHEME=$SCHEME timeout -k 10 400 sh "$HERE/rt-variant.sh" tlv "$score" "$S/rt-tlv" \
  "$HERE/variants/rt/primops-int.tlv.sls" || exit 2
probe "$S/rt-tlv" tlv || m2_die "rt-tlv: a guarded op is a call ($O/probe.tlv)"
probe_rows tlv

# rt-nowrap: Int# + and - with no wrap test on fixnum args (the nowrap
# variant), at the smallest score that inlines them.
nowrap_score=
for sc in 20 30 40 60; do
  SCHEME=$SCHEME timeout -k 10 400 sh "$HERE/rt-variant.sh" nowrap "$sc" "$S/rt-nowrap" \
    "$HERE/variants/rt/primops-int.nowrap.sls" || exit 2
  probe "$S/rt-nowrap" "nowrap-s$sc" nowrap
  rc=$?
  probe_rows "nowrap-s$sc"
  if [ $rc -eq 0 ]; then
    nowrap_score=$sc
    break
  fi
done
[ -n "$nowrap_score" ] || m2_die "no score up to 60 inlines the nowrap ops"
printf 'H\tnowrap-score\t%s\n' "$nowrap_score"

# Edge test of each int root's inlined + and - (the timed rows never
# leave the fixnum range there): exit 1 on a wrong result.
for r in rt-l2 rt-guarded rt-score rt-tlv rt-nowrap; do
  must 3 "$S/$r" 120 "$O/edge.$r" "$O/edge.$r.time" "$HERE/edge-test.ss" "$r"
done
printf 'H\tedge-test\tok\n'

B=$HERE/baseline
V=$HERE/variants

# compile ROOT NAME FORMS: compiles FORMS into $S/so/ROOT/NAME.so
# against the root $S/ROOT, at level 3, cp0 default. Prints its -so
# and -retained rows (tag s3.compile.NAME.RT, RT from rt_tag).
compile() {
  mkdir -p "$S/so/$1" || m2_die "cannot make $S/so/$1"
  must 3 "$S/$1" 600 "$O/compile.$1.$2.tsv" "$O/compile.$1.$2.time" \
    "$M2_BENCH/compile.ss" compile --level 3 --cp0 default --trip default \
    --tag "s3.compile.$2.$(rt_tag "$1")" --so "$S/so/$1/$2.so" "$3"
  grep -E -e '-(so|retained)	' "$O/compile.$1.$2.tsv"
}

for m in S3Fast S3Slow S3Op; do
  compile rt-l2 "$m.base" "$B/$m.ss"
  compile rt-l2 "$m.fx" "$V/$m.fx.ss"
  compile rt-guarded "$m.base" "$B/$m.ss"
  compile rt-score "$m.base" "$B/$m.ss"
done
compile rt-tlv S3Op.base "$B/S3Op.ss"
compile rt-nowrap S3Fast.base "$B/S3Fast.ss"
compile rt-nowrap S3Op.base "$B/S3Op.ss"
# The knights-arith breakdown: one class of primops as fx at a time,
# and today's code against the level-3 runtime.
classes="arith cmp div load logic"
for c in $classes; do
  compile rt-l2 "S3Fast.fx-$c" "$V/S3Fast.fx-$c.ss"
done
compile rt-l3 S3Fast.base "$B/S3Fast.ss"
for r in rt-l2 rt-l3; do
  compile $r S3Float.base "$B/S3Float.ss"
  compile $r S3Float.noflsingle "$V/S3Float.noflsingle.ss"
done

# cp0 check: expand/optimize of each int module against the root it
# runs on, into $S/opt/. No prim: name may be left in the fx files;
# none of the guarded ops in the guarded files (each would be a call).
cat > "$S/opt.ss" <<'END'
(let* ([args (cdr (command-line))]
       [forms (call-with-input-file (car args)
                (lambda (p)
                  (let loop ([acc '()])
                    (let ([x (read p)])
                      (if (eof-object? x) (reverse acc) (loop (cons x acc)))))))])
  (eval (car forms))
  (call-with-output-file (cadr args)
    (lambda (p)
      (parameterize ([optimize-level 3])
        (pretty-print (expand/optimize (cadr forms)) p)))
    'replace))
END
guarded_ops=$(sed -n 's/^guarded-s[0-9]* l3 via-top-level: (\(.*\))$/\1/p' \
  "$O/probe.guarded-s$score")
[ -n "$guarded_ops" ] || m2_die "no guarded ops in $O/probe.guarded-s$score"
for m in S3Fast S3Slow S3Op; do
  must 3 "$S/rt-l2" 300 "$O/opt.$m.base.out" "$O/opt.$m.base.time" \
    "$S/opt.ss" "$B/$m.ss" "$S/opt/$m.base.ss"
  must 3 "$S/rt-l2" 300 "$O/opt.$m.fx.out" "$O/opt.$m.fx.time" \
    "$S/opt.ss" "$V/$m.fx.ss" "$S/opt/$m.fx.ss"
  must 3 "$S/rt-guarded" 300 "$O/opt.$m.guarded.out" "$O/opt.$m.guarded.time" \
    "$S/opt.ss" "$B/$m.ss" "$S/opt/$m.guarded.ss"
  if grep -q 'prim:' "$S/opt/$m.fx.ss"; then
    m2_die "a prim: name is left in $S/opt/$m.fx.ss"
  fi
  for op in $guarded_ops; do
    if grep -qF "{$op " "$S/opt/$m.guarded.ss"; then
      m2_die "$op is a call in $S/opt/$m.guarded.ss"
    fi
  done
done
printf 'H\topt-check\tok\n'

# bench GROUP VARIANT ROOT CFG FILE: times the loops of FILE (a .so in
# $S/so/ROOT) in a fresh process, prints its rows and its process
# rows (s3.run.GROUP.VARIANT.RT-proc-*, RT from rt_tag).
bench() {
  b_tag=s3.run.$1.$2.$(rt_tag "$3")
  must 3 "$S/$3" 1200 "$O/$b_tag.tsv" "$O/$b_tag.time" \
    "$HERE/bench.ss" "$1" "$2" "$4" "$S/so/$3/$5.so"
  cat "$O/$b_tag.tsv"
  m2_proc_rows "$b_tag" "$O/$b_tag.time"
}

must 3 "" 60 "$O/sizes.tsv" "$O/sizes.time" "$HERE/bench.ss" sizes - - -
cat "$O/sizes.tsv"

for g in fast slow op; do
  want $g || continue
  case $g in
    fast) m=S3Fast ;;
    slow) m=S3Slow ;;
    op) m=S3Op ;;
  esac
  bench $g base rt-l2 - $m.base
  bench $g fx rt-l2 - $m.fx
  bench $g guarded rt-guarded - $m.base
  if [ $g = op ]; then
    bench $g guarded-tlv rt-tlv - $m.base
  else
    bench $g base-score rt-score - $m.base
  fi
  if [ $g = fast ]; then
    for c in $classes; do
      bench fast "fx-$c" rt-l2 - "S3Fast.fx-$c"
    done
    bench fast base-l3 rt-l3 - S3Fast.base
  fi
  [ $g = slow ] || bench $g nowrap rt-nowrap - $m.base
done
if want float; then
  for r in rt-l2 rt-l3; do
    cfg=$(rt_tag "$r")
    bench float base $r "$cfg" S3Float.base
    bench float noflsingle $r "$cfg" S3Float.noflsingle
  done
  # flsingle in plain Chez code: the range around the rows above.
  must 3 "" 300 "$O/probe-flsingle.tsv" "$O/probe-flsingle.time" \
    "$HERE/probe-flsingle.ss"
  cat "$O/probe-flsingle.tsv"
fi

# Negative test: a wrong expected value must exit 1.
(
  M2_QUICK=1 M2_RUNS=1 M2_WRONG=1
  export M2_QUICK M2_RUNS M2_WRONG
  m2_scheme 3 "$S/rt-l2" 120 "$O/neg-wrong.tsv" "$O/neg-wrong.time" \
    "$HERE/bench.ss" slow base - "$S/so/rt-l2/S3Slow.base.so" 2> "$O/neg-wrong.err"
)
rc=$?
if [ $rc -ne 1 ]; then
  echo "run.sh: wrong-result path broken: M2_WRONG=1 gave $rc, want 1" >&2
  exit 1
fi

m2_guard_check
exit 0
