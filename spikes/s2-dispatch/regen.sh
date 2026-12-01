#!/bin/sh
# Checks that the committed kernels, baselines and variants of spike
# S2 match today's tools (S06.T01a, T01b). Needs make build. Not in ci.
# Usage: regen.sh SCHEME SCRATCH
#   SCHEME   the Chez binary (absolute)
#   SCRATCH  absolute dir outside the repo; we write only to
#            SCRATCH/regen:
#            vcore/     the .vcore files rebuilt from kernels/src
#            gi/        the ghc-internal fixtures, compiled
#            obj/       the kernels, compiled (.so and .vbi)
#            baseline/  the --dump-scheme of each kernel
#            variants/  variants/edit.ss run on those dumps
#            opt/       expand/optimize of S2Dispatch and its tree
#                       variants, and of S2Calls and its variants, at
#                       level 3: to check by eye that cp0 folds no
#                       dispatch and inlines addc only in `inlined`
# Steps: kernels/src/M.ss -> vcore (tools/vcore-build.ss) = kernels/
# M.vcore; kernels/M.vcore -> dump (bin/vhc-backend --dump-scheme) =
# baseline/M.ss; edit.ss of the dumps = variants/*.ss.
# Known drift: since S06.T01d and T01e, today's S2Calls dump differs
# from the committed one (README.md, "Expected drift"), and so do the
# six S2Calls variants. A file of known_drift may differ only by its
# known diff (the cksum of `diff COMMITTED NEW`): then it is a note,
# not a failure.
# Exit 0 all match (or differ only by the known drift), 1 another
# difference (diff on stderr), 2 bad setup.
set -u

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$HERE/../m2-bench
. "$M2_BENCH/common.sh"

[ $# -eq 2 ] || m2_die "usage: regen.sh SCHEME SCRATCH"
m2_init "$1" "$2"
m2_guard_start

R=$SCRATCH/regen
rm -rf "$R"
mkdir -p "$R/vcore" "$R/gi" "$R/obj" "$R/baseline" "$R/variants" "$R/opt" \
  || m2_die "cannot make $R"

cd "$M2_ROOT" || m2_die "cannot enter $M2_ROOT"
[ -f build/.toolchain ] || m2_die "no build: run make build"
ychr=$(sed -n 's/^ychr dir: //p' build/.toolchain)
[ -n "$ychr" ] || m2_die "build/.toolchain: no ychr dir line"
# As the Makefile's CHEZ, plus kernels/src for (s2 decls). No
# --compile-imported-libraries: nothing is written next to sources.
libdirs=".::build/obj:build/gen:$ychr/scheme::build/ychr-rt"
libdirs="$libdirs:spikes/s2-dispatch/kernels/src"
K=spikes/s2-dispatch/kernels

st=0
drift=

# FILE CKSUM: the known drift (cksum's first field of `diff A B`, A
# committed, B new).
known_drift='baseline/S2Calls.ss 3392820681
variants/S2Calls.cell-same.ss 1441901482
variants/S2Calls.direct.ss 2278237338
variants/S2Calls.eta.ss 1675670119
variants/S2Calls.inlined.ss 3495361116
variants/S2Calls.known.ss 3024484680
variants/S2Calls.value.ss 1888286568'

# differ WHAT A B: if A and B differ, and the diff is not WHAT's known
# drift, diff -u A B on stderr and st=1.
differ() {
  if ! cmp -s "$2" "$3"; then
    d_sum=$(diff "$2" "$3" | cksum | cut -d' ' -f1)
    d_want=$(echo "$known_drift" | sed -n "s|^$1 ||p")
    if [ -n "$d_want" ] && [ "$d_sum" = "$d_want" ]; then
      drift="$drift $1"
      return
    fi
    if [ -n "$d_want" ]; then
      echo "regen.sh: $1 differs, and not by its known drift:" >&2
    else
      echo "regen.sh: $1 differs:" >&2
    fi
    diff -u "$2" "$3" | head -40 >&2
    st=1
  fi
}

backend() {
  timeout -k 10 300 "$SCHEME" --script bin/vhc-backend compile --level 3 "$@"
}

for m in $(cat "$K/order"); do
  name=${m%.vcore}
  timeout -k 10 300 "$SCHEME" --libdirs "$libdirs" --libexts .sls \
    --program tools/vcore-build.ss "$K/src/$name.ss" "$R/vcore/$m" \
    || m2_die "vcore-build failed: $K/src/$name.ss"
  differ "kernels/$m" "$K/$m" "$R/vcore/$m"
done

backend --out "$R/gi" tests/run/core/ghc-internal/types.vcore \
  tests/run/core/ghc-internal/tuple.vcore > "$R/gi.log" 2>&1 \
  || m2_die "ghc-internal compile failed: $R/gi.log"

for m in $(cat "$K/order"); do
  name=${m%.vcore}
  backend --dump-scheme --out "$R/obj" --iface-dir "$R/gi" --iface-dir "$R/obj" \
    "$K/$m" > "$R/baseline/$name.ss" 2> "$R/$name.log" \
    || m2_die "dump failed: $K/$m ($R/$name.log)"
  differ "baseline/$name.ss" spikes/s2-dispatch/baseline/$name.ss "$R/baseline/$name.ss"
done

# On today's S2Calls dump the value edit matches nothing (the known
# drift: codegen already builds the pap), so it may be a no-op here.
# direct still changes goAliasP* (plusOne), so it may not.
timeout -k 10 120 "$SCHEME" -q --script spikes/s2-dispatch/variants/edit.ss \
  --noop-ok S2Calls.value "$R/baseline" "$R/variants" || m2_die "edit.ss failed"
for f in "$R"/variants/*.ss; do
  b=$(basename "$f")
  differ "variants/$b" "spikes/s2-dispatch/variants/$b" "$f"
done
for f in spikes/s2-dispatch/variants/*.ss; do
  b=$(basename "$f")
  [ "$b" = edit.ss ] && continue
  if [ ! -f "$R/variants/$b" ]; then
    echo "regen.sh: variants/$b: edit.ss no longer makes it" >&2
    st=1
  fi
done

# expand/optimize at level 3 of the baseline dispatch loops, the tree
# variants and the calls files, against the build's runtime (read
# only): to check by eye that cp0 folds no dispatch, and that addc
# stays a call in all linkage variants but `inlined`.
cat > "$R/opt.ss" <<'END'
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
for f in baseline/S2Dispatch.ss variants/S2Dispatch.tagtab-tree.ss \
         variants/S2Dispatch.eqht-tree.ss variants/S2Dispatch.rtdtag-tree.ss \
         variants/S2Dispatch.tagfield-tree.ss variants/S2Dispatch.parenttree.ss \
         baseline/S2Calls.ss variants/S2Calls.cell-same.ss \
         variants/S2Calls.known.ss variants/S2Calls.inlined.ss \
         variants/S2Calls.value.ss variants/S2Calls.direct.ss variants/S2Calls.eta.ss; do
  timeout -k 10 300 "$SCHEME" -q --libdirs "$libdirs" --libexts .sls \
    --script "$R/opt.ss" "spikes/s2-dispatch/$f" "$R/opt/$(basename "$f")" \
    || m2_die "expand/optimize failed: $f"
done

m2_guard_check
if [ $st -eq 0 ]; then
  if [ -n "$drift" ]; then
    echo "regen.sh: known drift (S06.T01d, T01e; README.md):$drift" >&2
    echo "regen.sh: the rest matches" >&2
  else
    echo "regen.sh: kernels, baselines and variants match" >&2
  fi
fi
exit $st
