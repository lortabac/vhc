# step0's tool wrapper (bench/README.md, "Step 0"). POSIX sh, sourced
# by the small scripts that bench-suite.sh step0 writes in its .wrap
# dir, with tool (gcc, ld or ar), real (the real program) and wrap (the
# .wrap dir) set. Runs real with the same args, without wrap on PATH,
# then adds a line to $VHC_STEP0_LOG:
#   role  wall_start  wall_end  times_before  times_after
# times_* are the children's user and sys CPU from `times`, like
# "0m0.012s 0m0.004s". The runner sums them into TT rows.

if [ "$real" = "$0" ] || [ -z "${VHC_STEP0_LOG-}" ] || [ -z "${wrap-}" ]; then
  echo "bench-wrap: $tool: real is the wrapper ($real), or no VHC_STEP0_LOG or wrap" >&2
  exit 127
fi
# Tools run by this tool (gcc's collect2 and ld) are not counted again.
VHC_STEP0_IN=1
export VHC_STEP0_IN

# The role, from the args, with @file args read (one arg per line, in
# quotes, as GHC writes them). First match wins. gcc: -E cpp, -x
# assembler* as, -c cc (link-cc if a source is in GHC's temp dir
# $TMPDIR/ghc*_*/: its link-time stubs), -o with -shared ld-shared (TH's
# .so), -o ld; ld: -r merge, -o ld; ar: ar; else other. A gcc call with a source right in $TMPDIR is
# cabal's probe (via ghc -c): other.
e= x= c= o= r= s= g= pb= prev=
tmp=${TMPDIR%/}
s0_arg() {
  case $1 in
    -E) e=1 ;;
    -c) c=1 ;;
    -o*) o=1 ;;
    -r|--relocatable) r=1 ;;
    -shared) s=1 ;;
    -xassembler*) x=1 ;;
    assembler*) [ "$prev" != -x ] || x=1 ;;
  esac
  if [ -n "$tmp" ] && [ "$prev" != -o ]; then
    case $1 in
      "$tmp"/ghc*_*/*) g=1 ;;
      "$tmp"/*/*) ;;
      "$tmp"/?*) pb=1 ;;
    esac
  fi
  prev=$1
}
for a; do
  case $a in
    @?*)
      if [ -r "${a#@}" ]; then
        while IFS= read -r l || [ -n "$l" ]; do
          l=${l#\"}
          s0_arg "${l%\"}"
        done < "${a#@}"
      else
        s0_arg "$a"
      fi ;;
    *) s0_arg "$a" ;;
  esac
done
role=other
case $tool in
  gcc)
    if [ -n "$e" ]; then role=cpp
    elif [ -n "$x" ]; then role=as
    elif [ -n "$c" ] && [ -n "$g" ]; then role=link-cc
    elif [ -n "$c" ]; then role=cc
    elif [ -n "$o" ] && [ -n "$s" ]; then role=ld-shared
    elif [ -n "$o" ]; then role=ld
    fi ;;
  ld)
    if [ -n "$r" ]; then role=merge
    elif [ -n "$o" ]; then role=ld
    fi ;;
  ar) role=ar ;;
esac
# Only GHC's calls count: cabal's probes are other. A parent we can't
# read counts as GHC.
if [ "$tool" != ar ]; then
  pc=ghc
  read -r pc 2>/dev/null < "/proc/$PPID/comm" || pc=ghc
  case $pc in
    ghc*) ;;
    *) role=other ;;
  esac
fi
[ "$tool" != gcc ] || [ -z "$pb" ] || role=other

# The real tool and its children never see a wrapper, even if they look
# for gcc on PATH (ccache does): no loop. VHC_STEP0_IN is the backup.
s0p= s0n= s0r=$PATH:
while [ -n "$s0r" ]; do
  d=${s0r%%:*}
  s0r=${s0r#*:}
  [ "$d" != "$wrap" ] || continue
  if [ -n "$s0n" ]; then s0p=$s0p:$d; else s0p=$d; s0n=1; fi
done
PATH=$s0p

# Wall: EPOCHREALTIME (bash), else date. CPU: `times` before and after.
# It writes to a file and read reads it back: no fork. One file per
# wrapper process.
t=$VHC_STEP0_LOG.times.$$
t0=${EPOCHREALTIME:-$(date +%s.%N)}
times > "$t" && { read -r c0; read -r c0; } < "$t" || { rm -f "$t"; exit 1; }
"$real" "$@"
st=$?
times > "$t" && { read -r c1; read -r c1; } < "$t" || { rm -f "$t"; exit 1; }
t1=${EPOCHREALTIME:-$(date +%s.%N)}
rm -f "$t"
printf '%s\t%s\t%s\t%s\t%s\n' "$role" "$t0" "$t1" "$c0" "$c1" >> "$VHC_STEP0_LOG" ||
  exit 1
exit $st
