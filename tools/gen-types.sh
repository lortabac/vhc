#!/bin/sh
# Generates Scheme libraries for the chr_types of the .chr files, and
# maybe one CHR program.
# Usage: gen-types.sh [--program GROUP] [--import SPEC]... OUT SHARED GROUP...
#   OUT     where the libraries go (build/gen)
#   SHARED  dir with the .chr files every group sees (chr)
#   GROUP   dirs with .chr files. A group sees its own files and SHARED.
#   --program GROUP  also compile GROUP (one of the GROUPs) to the
#           program (ychr generated NAME), NAME = the dir's basename.
#   --import SPEC    an R6RS import set added to the program's imports.
#           Can be given several times.
# A missing or empty dir is fine: nothing to do.
# Reads YCHR, TIMEOUT (a command, default "timeout -k 10") and
# GEN_TIMEOUT (seconds) from the environment. Never runs a
# bare ychr (it starts a REPL).
#
# Module names are global: the file name is the module name, and it
# must be unique over all dirs. The library is (ychr ground-types NAME).
#
# Each group has a stamp in OUT. It holds the list of input files. A
# group is regenerated only when that list changed, a source, ychr or
# this script is newer than the stamp, or an output is missing.
# ychr writes into a temp dir, and a file in OUT is replaced only when
# its text changed. Rewriting a library would make Chez recompile all
# its users.
# The program has its own stamp, which also holds the import specs:
# changing an import regenerates the program only.
set -u
set -f # no globbing of unquoted lists; paths have no spaces

YCHR=${YCHR:-ychr}
TIMEOUT=${TIMEOUT:-timeout -k 10}
GEN_TIMEOUT=${GEN_TIMEOUT:-120}
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
self=$here/gen-types.sh

usage() {
  echo "usage: gen-types.sh [--program GROUP] [--import SPEC]... OUT SHARED GROUP..." >&2
  exit 2
}

nl='
'
program=
imports= # one spec per line: a spec has spaces in it
while [ $# -gt 0 ]; do
  case $1 in
    --program)
      [ $# -ge 2 ] || usage
      program=${2%/}
      shift 2
      ;;
    --import)
      [ $# -ge 2 ] || usage
      imports=$imports${imports:+$nl}$2
      shift 2
      ;;
    -*) usage ;;
    *) break ;;
  esac
done
if [ $# -lt 2 ]; then
  usage
fi
out=$1
shared=$2
shift 2

if [ -n "$program" ]; then
  found=0
  for g in "$@"; do
    [ "${g%/}" = "$program" ] && found=1
  done
  if [ "$found" -eq 0 ]; then
    echo "error: --program $program is not one of the groups" >&2
    exit 2
  fi
  prog_name=${program##*/}
  case $prog_name in
    '' | [!a-z]* | *[!a-z0-9_]*)
      echo "error: --program $program: the dir name must be a-z, 0-9 and _," \
        "starting with a letter" >&2
      exit 2
      ;;
  esac
fi

libdir=$out/ychr/ground-types
progdir=$out/ychr/generated
tmp=$out/.gen-err.txt
new=$out/.gen-new
trap 'rm -rf "$tmp" "$new"' EXIT
mkdir -p "$libdir"

# The .chr files of a dir, one per line. Nothing if there are none.
chr_files() {
  set +f
  for f in "$1"/*.chr; do
    [ -f "$f" ] && echo "$f"
  done
  set -f
}

# Each file declares the module its name says?
bad=0
for d in "$shared" "$@"; do
  for f in $(chr_files "$d"); do
    b=${f##*/}
    b=${b%.chr}
    if ! grep -q "^:- *module( *$b *[,)]" "$f"; then
      echo "error: $f: expected ':- module($b' (module name = file name)" >&2
      bad=1
    fi
  done
done
[ "$bad" -eq 0 ] || exit 1

# Module names are unique over all dirs?
dups=$(for d in "$shared" "$@"; do chr_files "$d"; done |
  while read -r f; do
    b=${f##*/}
    echo "${b%.chr} $f"
  done | sort | awk '
    $1 == prev { print "error: two modules named " $1 ": " pf ", " $2 }
    { prev = $1; pf = $2 }')
if [ -n "$dups" ]; then
  echo "$dups" >&2
  exit 1
fi

# Runs ychr with a time limit. On failure prints what ychr said.
run_ychr() {
  if $TIMEOUT "$GEN_TIMEOUT" "$YCHR" "$@" >"$tmp" 2>&1; then
    return 0
  fi
  cat "$tmp" >&2
  echo "error: ychr $1 failed (or timed out after ${GEN_TIMEOUT}s)" >&2
  return 1
}

# Moves the files under $new to the same paths under OUT, but only
# the ones whose text changed. Then empties $new.
install_new() {
  for f in $(CDPATH= cd -- "$new" && find . -type f); do
    f=${f#./}
    if ! cmp -s "$new/$f" "$out/$f"; then
      mkdir -p "$(dirname "$out/$f")" || return 1
      mv -f "$new/$f" "$out/$f" || return 1
    fi
  done
  rm -rf "$new"
}

# Does the group need regenerating? $1 = stamp, $2 = the input list,
# the rest = files to compare with the stamp (inputs and outputs).
stale() {
  st=$1
  list=$2
  shift 2
  [ -f "$st" ] || return 0
  [ "$(cat "$st")" = "$list" ] || return 0
  [ "$self" -nt "$st" ] && return 0
  ychr_bin=$(command -v "$YCHR" 2>/dev/null)
  [ -n "$ychr_bin" ] && [ "$ychr_bin" -nt "$st" ] && return 0
  for x in "$@"; do
    [ -f "$x" ] || return 0
    [ "$x" -nt "$st" ] && return 0
  done
  return 1
}

# gen_group DIR: check the inputs, then generate for each file of DIR.
gen_group() {
  dir=$1
  own=$(chr_files "$dir")
  [ -n "$own" ] || return 0
  if [ "$dir" = "$shared" ]; then
    inputs=$own
  else
    inputs=$(chr_files "$shared"; echo "$own")
  fi
  # Escape - first, so two dirs can't share a stamp.
  st=$out/.stamp-$(echo "$dir" | sed 's/-/--/g; s,/,-,g')
  deps=$inputs
  for f in $own; do
    b=${f##*/}
    b=${b%.chr}
    deps="$deps
$libdir/$b.sls
$libdir/$b.schema.scm"
  done
  # shellcheck disable=SC2086
  if ! stale "$st" "$inputs" $deps; then
    return 0
  fi
  echo "gen-types: $dir"
  # shellcheck disable=SC2086
  run_ychr check --Werror $inputs || return 1
  rm -rf "$new"
  for f in $own; do
    b=${f##*/}
    b=${b%.chr}
    # shellcheck disable=SC2086
    run_ychr scheme-types --ground --schema --all --no-check \
      -m "$b" -d "$new" $inputs || return 1
  done
  install_new || return 1
  echo "$inputs" >"$st"
}

# gen_program DIR: compile DIR and SHARED to the program
# (ychr generated NAME), with the --import specs. No ychr check here:
# gen_group just ran it on the same files.
gen_program() {
  dir=$1
  name=${dir##*/}
  own=$(chr_files "$dir")
  if [ -z "$own" ]; then
    echo "error: --program $dir: no .chr files" >&2
    return 1
  fi
  inputs=$(chr_files "$shared"; echo "$own")
  st=$out/.stamp-prog-$name
  prog=$progdir/$name.sls
  # The stamp holds the inputs and the imports. Build the ychr
  # arguments at the same time: a spec has spaces, so split on
  # newlines only.
  list=$inputs
  set -- compile -t scheme --no-check -n "$name" -d "$new"
  IFS=$nl
  for spec in $imports; do
    list="$list$nl--import $spec"
    set -- "$@" --import "$spec"
  done
  IFS=' 	'"$nl"
  # shellcheck disable=SC2086
  if ! stale "$st" "$list" $inputs "$prog"; then
    return 0
  fi
  echo "gen-types: program $name"
  rm -rf "$new"
  # shellcheck disable=SC2086
  run_ychr "$@" $inputs || return 1
  install_new || return 1
  echo "$list" >"$st"
}

gen_group "$shared" || exit 1
for g in "$@"; do
  gen_group "$g" || exit 1
done
if [ -n "$program" ]; then
  gen_program "$program" || exit 1
fi

# Remove libraries of modules that have no .chr file any more.
known=$(for d in "$shared" "$@"; do chr_files "$d"; done |
  while read -r f; do
    b=${f##*/}
    echo "${b%.chr}"
  done)
set +f
libs=$(for f in "$libdir"/*.sls; do [ -f "$f" ] && echo "$f"; done)
set -f
for f in $libs; do
  b=${f##*/}
  b=${b%.sls}
  if ! echo "$known" | grep -qxF -- "$b"; then
    echo "gen-types: removing orphan $b"
    rm -rf "$libdir/$b.sls" "$libdir/$b.so" "$libdir/$b.schema.scm" \
      "$libdir/$b"
  fi
done

# Remove programs other than the current one (or all, with no
# --program). ychr compile writes no sub-dirs.
set +f
progs=$(for f in "$progdir"/*.sls "$out"/.stamp-prog-*; do
  [ -f "$f" ] && echo "$f"
done)
set -f
for f in $progs; do
  case $f in
    */.stamp-prog-*) b=${f##*/.stamp-prog-} ;;
    *) b=${f##*/}; b=${b%.sls} ;;
  esac
  if [ -z "$program" ] || [ "$b" != "$prog_name" ]; then
    case $f in
      *.sls) echo "gen-types: removing orphan program $b" ;;
    esac
    rm -f "$progdir/$b.sls" "$progdir/$b.so" "$out/.stamp-prog-$b"
  fi
done
exit 0
