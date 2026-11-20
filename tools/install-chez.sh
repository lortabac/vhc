#!/bin/sh
# Builds and installs Chez Scheme from the release tarball.
# Usage: install-chez.sh VERSION PREFIX [--dry-run]
#   VERSION  must be the one in tools/chez-version
#   PREFIX   absolute dir to install into (bin/scheme goes there). An
#            existing install there is overwritten.
#   --dry-run  print the commands, do nothing (no download)
# The tarball must match the sha256 in tools/chez-sha256. Needs curl, tar,
# a C compiler, make and the Chez build deps (ncurses, X11 headers).
# CHEZ_URL overrides the download URL (a mirror; the sha still applies).
# Then set SCHEME=PREFIX/bin/scheme.
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)

die() {
  echo "install-chez: $*" >&2
  exit 1
}

[ $# -ge 2 ] && [ $# -le 3 ] \
  || { echo "usage: install-chez.sh VERSION PREFIX [--dry-run]" >&2; exit 2; }
ver=$1
prefix=$2
dry=0
if [ $# -eq 3 ]; then
  [ "$3" = --dry-run ] || { echo "usage: install-chez.sh VERSION PREFIX [--dry-run]" >&2; exit 2; }
  dry=1
fi

pin_ver=$(tr -d ' \t\r\n' < "$here/chez-version") || die "cannot read tools/chez-version"
pin=$(tr -d ' \t\r\n' < "$here/chez-sha256") || die "cannot read tools/chez-sha256"
[ "$ver" = "$pin_ver" ] || die "VERSION is $ver, tools/chez-version says $pin_ver"
case $pin in
  *[!0-9a-f]*) die "bad pin in tools/chez-sha256: not 64 hex chars" ;;
esac
[ ${#pin} -eq 64 ] || die "bad pin in tools/chez-sha256: not 64 hex chars"
case $prefix in
  /*) ;;
  *) die "PREFIX must be absolute: $prefix" ;;
esac

url=${CHEZ_URL:-https://github.com/cisco/ChezScheme/releases/download/v$ver/csv$ver.tar.gz}
jobs=$(nproc 2>/dev/null || echo 2)

if [ "$dry" -eq 1 ]; then
  echo "install-chez: dry run, nothing is done"
  echo "curl --fail --location --silent --show-error -o TMP/csv$ver.tar.gz $url"
  echo "sha256sum TMP/csv$ver.tar.gz  # must be $pin"
  echo "tar -xzf TMP/csv$ver.tar.gz -C TMP"
  echo "cd TMP/csv$ver"
  echo "./configure --threads --installprefix='$prefix'"
  echo "make -j$jobs"
  echo "make install"
  exit 0
fi

mkdir -p "$prefix" || die "cannot create $prefix"
[ -w "$prefix" ] || die "$prefix is not writable"

tmp=$(mktemp -d) || die "cannot make a temp dir"
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
start=$(date +%s)

echo "install-chez: downloading $url"
curl --fail --location --silent --show-error -o "$tmp/csv$ver.tar.gz" "$url" \
  || die "download failed: $url"
sum=$(sha256sum "$tmp/csv$ver.tar.gz" | cut -d ' ' -f 1)
[ "$sum" = "$pin" ] || die "sha256 mismatch for $url: got $sum, want $pin"
echo "install-chez: sha256 $sum"

tar -xzf "$tmp/csv$ver.tar.gz" -C "$tmp" || die "tar failed"
[ -d "$tmp/csv$ver" ] || die "no csv$ver dir in the tarball"
cd "$tmp/csv$ver"
./configure --threads --installprefix="$prefix"
make -j"$jobs"
make install

end=$(date +%s)
echo "install-chez: installed in $prefix (set SCHEME=$prefix/bin/scheme)"
echo "install-chez: build time $((end - start)) s"
