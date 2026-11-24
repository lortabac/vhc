# The compiler wrapper of the build verb (D190, bench/README.md "How a
# program is built"). POSIX sh, sourced by the shims bench-suite.sh
# writes in <build root>/.hc/ (ghc, ghc-pkg), with tool (ghc or pkg)
# and real (the real program) set. The shim's first line already ran
# real when there is no VHC_HC_LOG, or inside a logged call.
# Runs real with the same args, then adds a line to $VHC_HC_LOG:
#   role  wall_start  wall_end
# role: make (an arg is --make or @file: cabal's real compile work, C
# sources and the link too), probe (any other ghc call), pkg (ghc-pkg).
# The runner sums the walls: hc_s, cabal_s, probe_s.

# Not reachable from the runner (it refuses such a BENCH_HC), so no
# test mutates it.
if [ "$real" = "$0" ]; then
  echo "bench-hc: $tool: real is the wrapper ($real)" >&2
  exit 127
fi
# Calls made by this one (ghc's own ghc-pkg, say) are not counted again.
VHC_HC_IN=1
export VHC_HC_IN

role=$tool
if [ "$tool" = ghc ]; then
  role=probe
  for a; do
    case $a in
      --make|@*) role=make; break ;;
    esac
  done
fi
t0=${EPOCHREALTIME:-$(date +%s.%N)}
"$real" "$@"
st=$?
t1=${EPOCHREALTIME:-$(date +%s.%N)}
printf '%s\t%s\t%s\n' "$role" "$t0" "$t1" >> "$VHC_HC_LOG" || exit 1
exit $st
