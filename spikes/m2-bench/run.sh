#!/bin/sh
# Self-test of the m2-bench harness (S06.T00). Not in the build, not
# in ci.
# Usage: run.sh [--quick] SCHEME SCRATCH
#   SCHEME   the Chez binary
#   SCRATCH  absolute dir outside the repo; we write only there:
#            rt-l2/, rt-l3/ (runtime roots), so/ (toy objects), out/
#            (per-process rows and time files)
#   --quick  10^6 iterations, 2 rounds, 1 compile process per config
#            (2 for one config, to test merge). Under a minute.
# Env: BENCH_CPU pins every timed process to that CPU (off by default).
# stdout: TSV, H rows then rows (README.md, "Rows").
# Exit 0 ok, 1 wrong result, 2 bad setup or timeout, or a negative
# test that did not fail as it should (1).
set -u

M2_BENCH=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
. "$M2_BENCH/common.sh"

M2_QUICK=0
if [ "${1:-}" = --quick ]; then
  M2_QUICK=1
  shift
fi
[ $# -eq 2 ] || m2_die "usage: run.sh [--quick] SCHEME SCRATCH"
m2_init "$1" "$2"
m2_guard_start

S=$SCRATCH
O=$S/out
mkdir -p "$S/so" || m2_die "cannot make $S/so"
if [ $M2_QUICK -eq 1 ]; then
  M2_N=1000000 M2_RUNS=2 procs=1
else
  M2_N=100000000 M2_RUNS=5 procs=3
fi
export M2_N M2_RUNS
toy=$M2_BENCH/toy.ss
# m2:Toy.check 1000 = 1000 + 1000*999/2 + 42.
check_arg=1000
check_want=500542

# Runs m2_scheme with the args; on a failure exits with its code.
must() {
  m2_scheme "$@"
  rc=$?
  if [ $rc -ne 0 ]; then
    [ $rc -eq 1 ] && echo "run.sh: wrong result: $6" >&2
    exit $rc
  fi
}

# cfg_tag LEVEL CP0 RT: the config part of a tag, as harness
# config-tag, with the axes the self-test varies: l2.cp0off.rtl2. The
# trip is fixed (H config tripdef).
cfg_tag() {
  case $2 in
    default) echo "l$1.cp0def.rtl$3" ;;
    *) echo "l$1.cp0$2.rtl$3" ;;
  esac
}

# compile_toy LEVEL CP0 RT NAME COUNT: compiles the toy COUNT times,
# each in a fresh process, into $S/so/NAME.so, and prints the rows
# (merged if COUNT > 1). Tags m2.self.compile.toy.NAME*.
compile_toy() {
  ct_files=
  ct_i=1
  while [ $ct_i -le "$5" ]; do
    ct_out=$O/compile.$4.$ct_i.tsv
    must "$1" "$3" 300 "$ct_out" "$O/compile.$4.$ct_i.time" \
      "$M2_BENCH/compile.ss" compile --level "$1" --cp0 "$2" --trip default \
      --tag "m2.self.compile.toy.$4" --so "$S/so/$4.so" \
      --check 'm2:Toy.check' $check_arg $check_want "$toy"
    m2_proc_rows "m2.self.compile.toy.$4" "$O/compile.$4.$ct_i.time" >> "$ct_out"
    ct_files="$ct_files $ct_out"
    ct_i=$((ct_i + 1))
  done
  if [ "$5" -gt 1 ]; then
    # $ct_files: paths with no space (m2_check_dir), split on purpose.
    must 2 "" 60 "$O/compile.$4.merged.tsv" "$O/compile.$4.merged.time" \
      "$M2_BENCH/compile.ss" merge $ct_files
    cat "$O/compile.$4.merged.tsv"
  else
    cat "$O/compile.$4.1.tsv"
  fi
}

# run_toy LEVEL RT NAME: times the toy loops of $S/so/NAME.so in a
# fresh process. Tags m2.self.loop.empty.NAME*, m2.self.loop.sum.NAME*,
# m2.self.run.toy.NAME-proc*.
run_toy() {
  must "$1" "$2" 600 "$O/self.$3.tsv" "$O/self.$3.time" \
    "$M2_BENCH/selftest.ss" m2.self.loop "$3" "$S/so/$3.so"
  cat "$O/self.$3.tsv"
  m2_proc_rows "m2.self.run.toy.$3" "$O/self.$3.time"
}

# expect_fail CODE WHAT: the last command gave CODE, or exit 1.
expect_fail() {
  if [ "$rc" -ne "$1" ]; then
    echo "self-test: wrong-result path broken: $2 gave $rc, want $1" >&2
    exit 1
  fi
}

m2_h_rows spikes/m2-bench/run.sh
printf 'H\tn\t%s\n' "$M2_N"
printf 'H\trounds\t%s\n' "$M2_RUNS"
printf 'H\tconfig\ttripdef\n'

# Runtime roots.
RT2=$S/rt-l2
RT3=$S/rt-l3
SCHEME=$SCHEME timeout -k 10 400 sh "$M2_BENCH/runtime-obj.sh" 2 "$RT2" || exit 2
SCHEME=$SCHEME timeout -k 10 400 sh "$M2_BENCH/runtime-obj.sh" 3 "$RT3" || exit 2

# Main matrix, runtime at level 2: code level x cp0.
for level in 2 3; do
  for cp0 in off default; do
    name=$(cfg_tag $level $cp0 2)
    count=$procs
    if [ $M2_QUICK -eq 1 ] && [ $level -eq 2 ] && [ $cp0 = off ]; then
      count=2
    fi
    compile_toy $level $cp0 "$RT2" "$name" $count
    run_toy $level "$RT2" "$name"
  done
done

# The level-3 runtime root runs the toy too.
name=$(cfg_tag 3 default 3)
compile_toy 3 default "$RT3" "$name" $procs
run_toy 3 "$RT3" "$name"

# Load mode: the l2 cp0-off toy in a fresh process.
name=$(cfg_tag 2 off 2)
must 2 "$RT2" 120 "$O/load.$name.tsv" "$O/load.$name.time" \
  "$M2_BENCH/compile.ss" load --tag "m2.self.load.toy.$name" \
  --check 'm2:Toy.check' $check_arg $check_want "$S/so/$name.so"
cat "$O/load.$name.tsv"
m2_proc_rows "m2.self.load.toy.$name" "$O/load.$name.time"

# Negative tests: each must fail with its code. stderr goes to a file.
m2_scheme 2 "$RT2" 120 "$O/neg-check.tsv" "$O/neg-check.time" \
  "$M2_BENCH/compile.ss" compile --level 2 --cp0 off --trip default \
  --tag m2.neg --so "$S/so/neg.so" \
  --check 'm2:Toy.check' $check_arg $((check_want + 1)) "$toy" \
  2> "$O/neg-check.err"
rc=$?
expect_fail 1 "compile --check with a wrong EXPECTED"

# A subshell: an assignment before a function call may stay set.
(
  M2_N=1000 M2_WRONG=1
  export M2_N M2_WRONG
  m2_scheme 2 "$RT2" 120 "$O/neg-wrong.tsv" "$O/neg-wrong.time" \
    "$M2_BENCH/selftest.ss" m2.neg x "$S/so/$name.so" 2> "$O/neg-wrong.err"
)
rc=$?
expect_fail 1 "selftest with M2_WRONG=1"

m2_scheme 2 "$RT2" 120 "$O/neg-missing.tsv" "$O/neg-missing.time" \
  "$M2_BENCH/compile.ss" compile --level 2 --cp0 off --trip default \
  --tag m2.neg --so "$S/so/neg.so" "$S/no-such-forms.ss" 2> "$O/neg-missing.err"
rc=$?
expect_fail 2 "compile of a missing forms file"

# Probe scripts, written to scratch. loop.ss never ends. error.ss
# raises outside any loop (bad setup). raise.ss raises inside a timed
# loop (the kernel's fault).
P=$S/probe
mkdir -p "$P" || m2_die "cannot make $P"
echo '(let loop () (loop))' > "$P/loop.ss"
echo '(car (quote ()))' > "$P/error.ss"
cat > "$P/raise.ss" <<'END'
(load (string-append (getenv "M2_BENCH") "/harness.ss"))
(import (m2-bench harness))
(run-group (list (make-bench "m2.neg.raise" "raises" 0
                             (list (lambda () (car (quote ()))))))
           10 1 (chez-version))
END

m2_scheme 2 "" 1 "$O/neg-loop.tsv" "$O/neg-loop.time" "$P/loop.ss" \
  2> "$O/neg-loop.err"
rc=$?
expect_fail 2 "a script past its timeout"

m2_scheme 2 "" 60 "$O/neg-error.tsv" "$O/neg-error.time" "$P/error.ss" \
  2> "$O/neg-error.err"
rc=$?
expect_fail 2 "an uncaught error in a script"

m2_scheme 2 "" 60 "$O/neg-raise.tsv" "$O/neg-raise.time" "$P/raise.ss" \
  2> "$O/neg-raise.err"
rc=$?
expect_fail 1 "a raise inside a timed loop"
echo "self-test: negative tests ok" >&2

m2_guard_check
exit 0
