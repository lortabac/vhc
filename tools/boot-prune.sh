#!/bin/sh
# Removes from a boot store what no tool reads (D253).
# Usage: boot-prune.sh [-n] BOOT_DIR
#   -n        only list what would go, with sizes, and the total.
#   BOOT_DIR  the boot store (absolute; only A-Z a-z 0-9 / . _ + -).
# It runs "boot-export.sh verify" first (it writes nothing) and refuses
# when that fails. It removes:
#   - what is inside src/ghc-9.14.1, when src/.done is a sha and the
#     tarball src/ghc-9.14.1-src.tar.xz has that sha. The tree is moved
#     to src/.prune-old, an empty dir takes its place, then the old one
#     goes. So a killed run never leaves a half tree in place. The empty
#     dir stays: verify wants it, and boot-source extracts the tarball
#     again when the files are gone. A tree stamp: the tree stays.
#   - a src/.prune-old left by a killed run.
#   - the object files (*.o, *.o-boot, and the dyn_ and p_ ones) under
#     dist/*/build, but the three that verify checks.
# It never follows a symlink: a symlinked src, tree, dist, dist/X or
# dist/X/build stays as it is.
# Everything else stays: core/, db/, obj/, pkg/, gen/, setup/,
# stamps/, logs/, check/, src/.done and the tarball, and in
# dist/*/build the .a, .hi, .hi-boot, include/, autogen/ and the rest.
# Then it runs verify again. A second run finds nothing to remove.
# After a prune, re-export with make boot-export (it runs boot-source
# first), not with a boot-export.sh step: a step needs the tree.
# Environment: GHC, GHC_PKG and VHC_PLUGIN go to verify (see
# boot-export.sh).
# Exit: 0 done (or listed), 1 verify failed or a remove failed, 2 usage.
set -u

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
die_st=1
die() {
  echo "boot-prune: $*" >&2
  exit $die_st
}
. "$here/boot-lib.sh"

usage() {
  echo "usage: boot-prune.sh [-n] BOOT_DIR" >&2
  exit 2
}

dry=0
if [ $# -eq 2 ] && [ "$1" = -n ]; then
  dry=1
  shift
fi
[ $# -eq 1 ] || usage
case $1 in -*) usage ;; esac
B=$1
die_st=2
check_path BOOT_DIR "$B"
# Only plain characters: the paths go through read loops and rm.
case $B in
  *[!A-Za-z0-9/._+-]*) die "BOOT_DIR may only have A-Z a-z 0-9 / . _ + -: $B" ;;
esac
[ -d "$B" ] || die "no dir $B"
die_st=1

# verify: boot-export.sh verify on the store (it writes nothing).
verify() {
  BOOT_DIR=$B sh "$here/boot-export.sh" verify
}
verify || die "verify failed: nothing removed (if it says the source dir is missing,
run make boot-source first)"

# The hint on a failed remove. A run killed between the mv and the
# mkdir leaves no tree: verify then says so, and boot-source fixes it.
again="run boot-prune again (if verify says the source dir is missing,
run make boot-source first)"

# The objects verify checks (obj in gi_vars and simple_vars of
# boot-export.sh). They stay.
keep_objs="$B/dist/ghc-internal/build/GHC/Internal/Base.o
$B/dist/ghc-prim/build/Dummy.o
$B/dist/base/build/Prelude.o"

# link_says PATH: true (and says so) when PATH is a symlink.
link_says() {
  [ -L "$1" ] || return 1
  echo "boot-prune: $1 is a symlink: it stays"
}

# What goes. old: the leftover src/.prune-old ("" none). tree: the src
# tree to empty ("" none). objs: object files, one per line.
src=$B/src
old=$src/.prune-old
tree=$src/ghc-9.14.1
tarball=$src/ghc-9.14.1-src.tar.xz
oldp=
treep=
if link_says "$src"; then
  :
else
  if [ -e "$old" ] || [ -L "$old" ]; then
    oldp=$old
  fi
  done_line=$(cat "$src/.done") || die "cannot read $src/.done"
  case $done_line in
    "tree "*) echo "boot-prune: src/.done is a tree stamp: the src dir stays" ;;
    *)
      if link_says "$tree"; then
        :
      elif [ ! -f "$tarball" ]; then
        echo "boot-prune: no $tarball: the src tree stays"
      elif [ "$(sha256sum < "$tarball" | cut -d ' ' -f 1)" != "$done_line" ]; then
        echo "boot-prune: the tarball's sha is not src/.done's: the src tree stays"
      elif [ -d "$tree" ] && [ -n "$(ls -A "$tree")" ]; then
        treep=$tree
      fi
      ;;
  esac
fi
nl='
'
objs=
if ! link_says "$B/dist"; then
  for x in "$B"/dist/*; do
    [ -d "$x" ] || continue
    link_says "$x" && continue
    b=$x/build
    [ -d "$b" ] || continue
    link_says "$b" && continue
    # A name with a newline would split into two paths: skipped.
    o=$(find "$b" -type f \( -name '*.o' -o -name '*.o-boot' -o -name '*.dyn_o' \
          -o -name '*.dyn_o-boot' -o -name '*.p_o' -o -name '*.p_o-boot' \) \
          ! -name "*$nl*" \
        | grep -v -x -F "$keep_objs" | LC_ALL=C sort)
    [ -z "$o" ] || objs="$objs$o
"
  done
fi
objs=$(printf '%s' "$objs" | sed '/^$/d')

if [ -z "$oldp$treep$objs" ]; then
  echo "boot-prune: nothing to remove (0.0 MB)"
  exit 0
fi

# line PATH SHOWN: "KB SHOWN", PATH's KB (du -s: a dir counts with its
# contents). Fails when du fails.
line() {
  k=$(du -sk -- "$1") || return 1
  echo "${k%%[[:space:]]*} $2"
}

# Sizes, one "KB PATH" line per entry. The tree's line is the dir: its
# contents go, the dir stays.
sizes=$(
  [ -z "$oldp" ] || line "$oldp" "$oldp" || exit 1
  [ -z "$treep" ] || line "$treep" "$treep/*" || exit 1
  [ -z "$objs" ] || printf '%s\n' "$objs" | while IFS= read -r f; do
    line "$f" "$f" || exit 1
  done
) || die "du failed: nothing removed"
total=$(printf '%s\n' "$sizes" | awk '{ s += $1 } END { printf "%.1f", s / 1024 }')
n=$(printf '%s\n' "$sizes" | wc -l | tr -d ' ')

if [ $dry = 1 ]; then
  printf '%s\n' "$sizes" | while IFS= read -r l; do
    echo "would remove ${l#* } (${l%% *} KB)"
  done
  echo "boot-prune: would remove $n entries, $total MB"
  exit 0
fi

# The leftover first, so the tree's move has a free name.
if [ -n "$oldp" ]; then
  rm -rf -- "$oldp" || die "rm of $oldp failed: $again"
fi
if [ -n "$treep" ]; then
  mv -- "$treep" "$old" || die "mv of $treep failed: $again"
  mkdir -- "$treep" || die "mkdir $treep failed: $again"
  rm -rf -- "$old" || die "rm of $old failed: $again"
fi
if [ -n "$objs" ]; then
  printf '%s\n' "$objs" | while IFS= read -r f; do
    rm -f -- "$f" || exit 1
  done || die "rm of an object failed: $again"
fi
echo "boot-prune: removed $n entries, $total MB freed"
verify || die "verify failed after the prune (did something else change the store?)"
echo "boot-prune: verify ok after the prune"
