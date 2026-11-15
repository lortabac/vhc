#!/bin/sh
# H5 spike (S04.T01): how much does unify cost, and how much more when
# stored facts watch the variables it binds? Throwaway, not part of
# make build.
#
# Method: 10k unifies in a CHR-side loop (so Scheme -> CHR calls don't
# count), timed with time-monotonic, bytes from sstats-bytes (as YCHR's
# bench/scheme/run-chez.scm does). Median of 3 runs, fresh session per
# run. Phases:
#   A   two fresh depth-5 types, 3 bindings each, no stored facts;
#   A2  a fresh var against a depth-5 type, no stored facts;
#   B   as A2, but each var sits in one of 1k stored watch facts (10
#       vars each): every binding wakes that fact;
#   C   as A, with 1k watch facts whose vars are never bound;
#   D0  10k var-var unifies, no stored facts;
#   D   as D0, both vars watched (2k facts): the observer lists of the
#       two vars get joined;
#   E   fan-out: 100 vars, each held by 100 watch facts, each bound
#       once to a depth-5 type: 100 facts wake per binding.
# B/A2 is the cost of one wake-up per binding, nothing more. D and E
# cover var-var bindings and fan-out. Numbers are sandbox-relative.
#
# Needs make build first (runtime objects and ground-types in build/).
# Run from the repo root: sh spikes/h5-unify/run.sh
# Writes only under build/spike-h5.
set -eu
YCHR=${YCHR:-ychr}
SCHEME=${SCHEME:-scheme}
YCHR_DIR=${YCHR_DIR:-/home/lorenzo/Development/ychr}
out=build/spike-h5
mkdir -p "$out/obj"
timeout -k 10 120 "$YCHR" compile -t scheme --no-check -n h5 \
  -d "$out" \
  --import '(only (checker hosts) vhc_log vhc_symbol_text vhc_int_text)' \
  chr/scheme.chr checker/sx.chr checker/check_diag.chr checker/ty.chr \
  checker/ty_print.chr checker/unify.chr spikes/h5-unify/h5.chr
# src::obj pairs, so objects go under build/ only.
timeout -k 10 600 "$SCHEME" \
  --libdirs "$out::$out/obj:.::build/obj:build/gen:$YCHR_DIR/scheme::build/ychr-rt" \
  --libexts .sls --compile-imported-libraries --optimize-level 2 \
  --program spikes/h5-unify/h5.ss
