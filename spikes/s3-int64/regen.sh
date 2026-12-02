#!/bin/sh
# Checks that the committed kernels, baselines and variants of spike
# S3 match today's tools and sources (S06.T02). Needs make build. Not
# in ci.
# Usage: regen.sh SCHEME SCRATCH
#   SCHEME   the Chez binary (absolute)
#   SCRATCH  absolute dir outside the repo; we write only to
#            SCRATCH/regen:
#            vcore/     the .vcore files rebuilt from kernels/src
#            gi/        the ghc-internal fixtures, compiled
#            obj/       the kernels, compiled (.so and .vbi)
#            baseline/  the --dump-scheme of each kernel
#            variants/  variants/edit.ss run on those dumps, and
#                       rt/primops-int.sls, rt/primops-int.tlv.sls,
#                       rt/primops-int.nowrap.sls (variants/rt-edit.ss
#                       sys, tlv, nowrap run on
#                       vhc/runtime/primops-int.sls)
#            opt/       expand/optimize at level 3 of the baselines and
#                       the fx variants, against the build's runtime:
#                       to read what cp0 made of them
# Steps: kernels/src/M.ss -> vcore (tools/vcore-build.ss) = kernels/
# M.vcore; kernels/M.vcore -> dump (bin/vhc-backend --dump-scheme) =
# baseline/M.ss; edit.ss of the dumps = variants/*.ss; rt-edit.ss of
# the runtime's primops-int.sls = variants/rt/*.sls.
# Exit 0 all match, 1 a difference (diff on stderr), 2 bad setup.
set -u

HERE=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
M2_BENCH=$HERE/../m2-bench
. "$M2_BENCH/common.sh"

[ $# -eq 2 ] || m2_die "usage: regen.sh SCHEME SCRATCH"
m2_init "$1" "$2"
m2_guard_start

R=$SCRATCH/regen
rm -rf "$R"
mkdir -p "$R/vcore" "$R/gi" "$R/obj" "$R/baseline" "$R/variants/rt" "$R/opt" \
  || m2_die "cannot make $R"

cd "$M2_ROOT" || m2_die "cannot enter $M2_ROOT"
[ -f build/.toolchain ] || m2_die "no build: run make build"
ychr=$(sed -n 's/^ychr dir: //p' build/.toolchain)
[ -n "$ychr" ] || m2_die "build/.toolchain: no ychr dir line"
# As the Makefile's CHEZ, plus kernels/src for (s3 decls). No
# --compile-imported-libraries: nothing is written next to sources.
libdirs=".::build/obj:build/gen:$ychr/scheme::build/ychr-rt"
libdirs="$libdirs:spikes/s3-int64/kernels/src"
K=spikes/s3-int64/kernels
V=spikes/s3-int64/variants

st=0

# differ WHAT A B: diff -u A B on stderr, st=1 if they differ.
differ() {
  if ! cmp -s "$2" "$3"; then
    echo "regen.sh: $1 differs:" >&2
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
  differ "baseline/$name.ss" spikes/s3-int64/baseline/$name.ss "$R/baseline/$name.ss"
done

timeout -k 10 120 "$SCHEME" -q --script "$V/edit.ss" "$R/baseline" "$R/variants" \
  || m2_die "edit.ss failed"
for f in "$R"/variants/*.ss; do
  b=$(basename "$f")
  differ "variants/$b" "$V/$b" "$f"
done
for f in "$V"/*.ss; do
  b=$(basename "$f")
  case $b in
    edit.ss|rt-edit.ss) continue ;;
  esac
  if [ ! -f "$R/variants/$b" ]; then
    echo "regen.sh: variants/$b: edit.ss no longer makes it" >&2
    st=1
  fi
done

for mode in sys tlv nowrap; do
  f=primops-int.sls
  [ $mode = sys ] || f=primops-int.$mode.sls
  timeout -k 10 120 "$SCHEME" -q --script "$V/rt-edit.ss" $mode \
    vhc/runtime/primops-int.sls "$R/variants/rt/$f" || m2_die "rt-edit.ss failed"
  differ "variants/rt/$f" "$V/rt/$f" "$R/variants/rt/$f"
done

# expand/optimize at level 3 against the build's runtime (read only).
# run.sh does the same against each variant's own root, with checks.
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
for f in baseline/S3Fast.ss baseline/S3Slow.ss baseline/S3Op.ss baseline/S3Float.ss \
         variants/S3Fast.fx.ss variants/S3Slow.fx.ss variants/S3Op.fx.ss \
         variants/S3Float.noflsingle.ss; do
  timeout -k 10 300 "$SCHEME" -q --libdirs "$libdirs" --libexts .sls \
    --script "$R/opt.ss" "spikes/s3-int64/$f" "$R/opt/$(basename "$f")" \
    || m2_die "expand/optimize failed: $f"
done

m2_guard_check
if [ $st -eq 0 ]; then
  echo "regen.sh: kernels, baselines and variants match" >&2
fi
exit $st
