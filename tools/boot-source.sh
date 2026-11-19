#!/bin/sh
# Gets the GHC 9.14.1 source release into BOOT_DIR/src.
# Usage: boot-source.sh BOOT_DIR
#   BOOT_DIR  absolute dir for the boot export (Make checks it)
# Environment:
#   VHC_GHC_SRC  a release tarball (.tar.xz) or an extracted tree. With
#                neither, the tarball is downloaded (needs curl).
#   GHC_SRC_SHA256_FILE  file with the pinned sha256 (default
#                tools/ghc-src-sha256). For tests only.
#   GHC_SRC_URL  download URL: a mirror, or file:// in the test. The
#                sha still applies.
# A tarball is checked against the pin and extracted to
# BOOT_DIR/src/ghc-9.14.1. A mismatch stops with exit 1 and nothing is
# extracted. The stamp BOOT_DIR/src/.done holds the sha. A second run
# with the same sha and the tree in place does nothing.
# A tree is used in place and never written. It has no sha, so the
# stamp BOOT_DIR/src/.done holds "tree PATH" (absolute) and the later
# steps read the tree from there. An old src/ghc-9.14.1 stays unused.
# VHC_GHC_SRC (after making it absolute) and BOOT_DIR must have no
# space, quote, colon or semicolon.
set -u
set -f # no globbing of $need; paths have no spaces

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
pin_file=${GHC_SRC_SHA256_FILE:-$here/ghc-src-sha256}
url=${GHC_SRC_URL:-https://downloads.haskell.org/ghc/9.14.1/ghc-9.14.1-src.tar.xz}
ver=ghc-9.14.1

die() {
  echo "boot-source: $*" >&2
  exit 1
}

[ $# -eq 1 ] || { echo "usage: boot-source.sh BOOT_DIR" >&2; exit 2; }
boot=$1
src=$boot/src
pin=$(tr -d ' \t\r\n' < "$pin_file") || die "cannot read $pin_file"
case $pin in
  *[!0-9a-f]*) die "bad pin in $pin_file: not 64 hex chars" ;;
esac
[ ${#pin} -eq 64 ] || die "bad pin in $pin_file: not 64 hex chars"

# The files a tree must have.
need="libraries/ghc-internal/configure
libraries/ghc-internal/include/HsBaseConfig.h.in
utils/genprimopcode/Lexer.hs"

# check_tree DIR: exit 1 on the first missing file.
check_tree() {
  for f in $need; do
    [ -f "$1/$f" ] || die "not a GHC source tree, missing $f in $1"
  done
}

# tree_ok DIR: true when all the files are there.
tree_ok() {
  for f in $need; do
    [ -f "$1/$f" ] || return 1
  done
}

mkdir -p "$src" || die "cannot create $src"
src_in=${VHC_GHC_SRC:-}

# Makes src_in absolute and checks its characters.
if [ -n "$src_in" ]; then
  if [ -d "$src_in" ]; then
    src_in=$(CDPATH= cd -- "$src_in" && pwd) || die "cannot enter $src_in"
  elif [ -f "$src_in" ]; then
    d=$(CDPATH= cd -- "$(dirname "$src_in")" && pwd) || die "cannot enter dir of $src_in"
    src_in=$d/$(basename "$src_in")
  else
    die "VHC_GHC_SRC is not a file or a dir: $src_in"
  fi
  case $src_in in
    /*) ;;
    *) die "VHC_GHC_SRC must be absolute: $src_in" ;;
  esac
  case $src_in in
    *[\ \'\":\;]*) die "VHC_GHC_SRC has a space, quote, colon or semicolon: $src_in" ;;
  esac
fi

# A tree: use it in place.
if [ -n "$src_in" ] && [ -d "$src_in" ]; then
  check_tree "$src_in"
  echo "tree $src_in" > "$src/.done" || die "cannot write $src/.done"
  echo "boot-source: using the tree $src_in (read only)"
  echo "boot-source: stamp $src/.done"
  exit 0
fi

# A tarball, or none: download.
if [ -n "$src_in" ]; then
  tarball=$src_in
else
  tarball=$src/$ver-src.tar.xz
  if [ ! -f "$tarball" ]; then
    echo "boot-source: downloading $url"
    rm -f "$tarball.part"
    curl --fail --location --silent --show-error -o "$tarball.part" "$url" \
      || die "download failed: $url"
    psum=$(sha256sum "$tarball.part" | cut -d ' ' -f 1)
    if [ "$psum" != "$pin" ]; then
      rm -f "$tarball.part"
      die "sha256 mismatch for $url: got $psum, want $pin. Download removed."
    fi
    mv "$tarball.part" "$tarball" || die "cannot rename $tarball.part"
  fi
fi

sum=$(sha256sum "$tarball" | cut -d ' ' -f 1)
if [ "$sum" != "$pin" ]; then
  die "sha256 mismatch for $tarball: got $sum, want $pin. Nothing extracted."
fi
echo "boot-source: sha256 $sum"

if [ -f "$src/.done" ] && [ "$(cat "$src/.done")" = "$sum" ] \
   && tree_ok "$src/$ver"; then
  echo "boot-source: $src/$ver is up to date"
  exit 0
fi

# Extract to a temp dir, so a broken run leaves no half tree.
rm -rf "$src/.done" "$src/$ver" "$src/.extract"
mkdir "$src/.extract" || die "cannot create $src/.extract"
tar -xJf "$tarball" -C "$src/.extract" || die "tar failed on $tarball"
[ -d "$src/.extract/$ver" ] || die "no $ver dir in $tarball"
check_tree "$src/.extract/$ver"
mv "$src/.extract/$ver" "$src/$ver" || die "cannot move $src/.extract/$ver"
rmdir "$src/.extract" || die "$src/.extract is not empty (extra top-level entries in the tarball?)"
echo "$sum" > "$src/.done" || die "cannot write $src/.done"
echo "boot-source: extracted to $src/$ver"
