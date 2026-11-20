#!/bin/sh
# From the nofib probe (P/S01.T05, spikes/bench-select).
# One nofib program into one bench program dir (bench/README.md).
# Usage: nofib-convert.sh NOFIB_TREE PATH DEST
#   NOFIB_TREE  a nofib tree (a copy: boot.sh programs run there)
#   PATH        the program under it, like spectral/hartel/event
#   DEST        the new program dir; it must not exist
# Reads only NOFIB_TREE. Writes only DEST, and DEST's parent for a
# moment (.boot-NAME, for boot.sh). On a refusal DEST is removed.
# Environment:
#   GHC           for boot.sh (ghc)
#   NOFIB_COMMIT  for SOURCE (unknown)
#   BOOT_TIMEOUT  seconds, cap on each boot.sh run (600)
# stdout: the notes, ;-separated (see the README), or nothing.
# Exit: 0 ok, 1 refused (the reason on stderr), 2 usage.
set -u
set -f

tools=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
. "$tools/nofib-lib.sh"

die() {
  echo "convert: $*" >&2
  exit 2
}
[ $# -eq 3 ] || die "usage: nofib-convert.sh NOFIB_TREE PATH DEST"
tree=$(CDPATH= cd -- "$1" && pwd) || die "no dir $1"
path=$2
dest=$3
GHC=${GHC:-ghc}
BOOT_TIMEOUT=${BOOT_TIMEOUT:-600}
src=$tree/$path
[ -f "$src/Makefile" ] || die "no $path/Makefile in $tree"
[ ! -e "$dest" ] && [ ! -L "$dest" ] || die "$dest exists"
case $dest in
  /*) ;;
  *) dest=$(pwd)/$dest ;;
esac
parent=${dest%/*}
name=${dest##*/}
boot=$parent/.boot-$name

refuse() {
  echo "convert: $path: $*" >&2
  rm -rf "${dest:?}" "${boot:?}"
  exit 1
}

load_vars "$src" || die "cannot read $path/Makefile"
p=$nprog
notes=
note() {
  notes="$notes${notes:+;}$1"
}

# Checks before any write.
if [ -f "$src/Main.hs" ] && [ -f "$src/Main.lhs" ]; then
  refuse "both Main.hs and Main.lhs"
elif [ ! -f "$src/Main.hs" ] && [ ! -f "$src/Main.lhs" ]; then
  refuse "no Main.hs or Main.lhs"
fi
set +f
for f in "$src"/*; do
  [ -e "$f" ] || continue
  b=${f##*/}
  case $b in
    args|stdin|stdin.*|expected|SOURCE|hc-opts|cabal.project)
      refuse "a file named $b clashes with the bench layout" ;;
    "$p".stdout|"$p".faststdout|"$p".normstdout|"$p".slowstdout) ;;
    "$p".stderr|"$p".faststderr|"$p".normstderr|"$p".slowstderr) ;;
    "$p".*stdout*.Z|"$p".*stderr*.Z) refuse "compressed expected file $b" ;;
    "$p".*stdout*|"$p".*stderr*) note "ignored:$b" ;;
  esac
done
set -f

# The files: all but the Makefile and the stdin and expected files.
mkdir -p "$dest" || die "cannot make $dest"
data=
set +f
for f in "$src"/*; do
  [ -e "$f" ] || continue
  b=${f##*/}
  case $b in
    Makefile|"$p".stdin|"$p".*stdin|"$p".stdout|"$p".*stdout|"$p".stderr|"$p".*stderr)
      continue ;;
  esac
  cp -R "$f" "$dest/" || refuse "cannot copy $b"
  [ ! -d "$f" ] || data="$data${data:+,}$b"
done
set -f
[ -z "$data" ] || note "data:$data"
if [ ! -e "$dest/NofibUtils.hs" ]; then
  cp "$tree/nofib-common/NofibUtils.hs" "$dest/" || refuse "no nofib-common/NofibUtils.hs"
fi

# #include "../X": X comes in from the parent dir, the line is rewritten.
inc=$(cd "$dest" && set +f && grep -l '^#include "\.\./[^"/]*"' -- *.hs *.lhs 2>/dev/null)
for f in $inc; do
  for x in $(sed -n 's|^#include "\.\./\([^"/]*\)".*|\1|p' "$dest/$f"); do
    if [ ! -e "$dest/$x" ]; then
      cp "$src/../$x" "$dest/$x" || refuse "cannot copy ../$x"
    fi
  done
  sed 's|^#include "\.\./\([^"/]*\)"|#include "\1"|' "$dest/$f" > "$dest/$f.tmp" &&
    mv "$dest/$f.tmp" "$dest/$f" || refuse "cannot patch $f"
done
[ -z "$inc" ] || note "patched:include"

# boot.sh programs: boot.sh makes the expected stdout (and the stdin)
# per mode, as nofib's boot rule does: bash boot.sh SRC OUT HC MODE.
gen=
if [ -f "$src/boot.sh" ] && [ "$(var rules)" = yes ]; then
  gen=$boot
  for m in norm slow; do
    mkdir -p "$boot/$m" || refuse "cannot make $boot/$m"
    (cd "$boot/$m" && LC_ALL=C.UTF-8 timeout -k 10 "$BOOT_TIMEOUT" \
       bash "$src/boot.sh" "$src" "$boot/$m" "$GHC" "$m") \
      < /dev/null > "$boot/$m.log" 2>&1 ||
      { cat "$boot/$m.log" >&2; refuse "boot.sh $m failed"; }
  done
  note generated
fi

# file_for MODE KIND: nofib's file of KIND (stdout, stderr) in MODE, or empty.
# Only the first one: <prog>.<mode>KIND, else <prog>.KIND. runstdtest
# accepts a match with any of them (all <prog>.<mode>KIND* and
# <prog>.KIND*), so keeping one can only add false failures.
file_for() {
  if [ -n "$gen" ] && [ -f "$gen/$1/$p.$2" ]; then
    printf '%s\n' "$gen/$1/$p.$2"
  elif [ -f "$src/$p.$1$2" ]; then
    printf '%s\n' "$src/$p.$1$2"
  elif [ -f "$src/$p.$2" ]; then
    printf '%s\n' "$src/$p.$2"
  fi
}

# stdin: nofib's STDIN_FILE per mode; stdin.slow only if it differs.
for m in norm slow; do
  if [ -n "$gen" ] && [ -f "$gen/$m/$p.stdin" ]; then
    s=$gen/$m/$p.stdin
  else
    s=$(stdin_src "$src" "$m")
    [ -z "$s" ] || s=$src/$s
  fi
  if [ $m = norm ]; then
    [ -z "$s" ] || cp "$s" "$dest/stdin" || refuse "cannot copy $s"
  elif [ -n "$s" ] && ! cmp -s "$s" "$dest/stdin"; then
    cp "$s" "$dest/stdin.slow" || refuse "cannot copy $s"
  fi
done

# args, exit, expected/. The norm line comes first (bench-import.sh
# puts programs.tsv's measured mode first).
noref=
rts=
: > "$dest/args"
for m in norm slow; do
  sp=$(split_args "$m")
  a=$(printf '%s\n' "$sp" | sed -n 's/^args *//p')
  r=$(printf '%s\n' "$sp" | sed -n 's/^rts *//p')
  x=$(printf '%s\n' "$sp" | sed -n 's/^exit *//p')
  printf '%s\n' "$m${a:+ $a}" >> "$dest/args"
  [ $m = norm ] && na=$a
  [ $m = slow ] && sa=$a
  case " $rts " in
    *" $r "*) ;;
    *) rts=$(words "$rts $r") ;;
  esac
  e=$dest/expected/$m
  mkdir -p "$e" || refuse "cannot make $e"
  o=$(file_for $m stdout)
  if [ -n "$o" ]; then
    cp "$o" "$e/stdout" || refuse "cannot copy $o"
  else
    : > "$e/stdout"
    noref=1
  fi
  o=$(file_for $m stderr)
  [ -z "$o" ] || cp "$o" "$e/stderr" || refuse "cannot copy $o"
  printf '%s\n' "$x" > "$e/exit"
done
[ -z "$rts" ] || note "rts:$rts"
[ -z "$noref" ] || note noref
# slow=norm: same args, same stdin and the same expected output.
same_expected() {
  n=$dest/expected/norm
  w=$dest/expected/slow
  cmp -s "$n/stdout" "$w/stdout" && cmp -s "$n/exit" "$w/exit" || return 1
  if [ -f "$n/stderr" ] || [ -f "$w/stderr" ]; then
    cmp -s "$n/stderr" "$w/stderr" || return 1
  fi
}
if [ "$na" = "$sa" ] && [ ! -f "$dest/stdin.slow" ] && same_expected; then
  note slow=norm
fi

# hc-opts: -package for SRC_DEPS. nofib's other flags are -O2, -H and
# -Rghc-timing (heap hints and timing for the compiler): dropped.
o=
for d in $(var src_deps); do
  o="$o${o:+ }-package $d"
done
for w in $(var src_hc_opts) $(var module_hc_opts); do
  case $w in
    -H*|-O*|-Rghc-timing) ;;
    *) o="$o${o:+ }$w" ;;
  esac
done
[ -z "$o" ] || printf '%s\n' "$o" > "$dest/hc-opts"

u=$(var unknown)
[ -z "$u" ] || note "unknown:$(printf '%s' "$u" | tr ' ' ',')"
[ "$(var conditional)" != yes ] || note conditional

cat > "$dest/SOURCE" <<EOF
nofib $path, commit ${NOFIB_COMMIT:-unknown}.
Converted by tools/nofib-convert.sh (bench-import.sh writes its own SOURCE over this).
Notes: ${notes:--}
EOF
[ -z "$gen" ] || rm -rf "${boot:?}"
printf '%s\n' "$notes"
