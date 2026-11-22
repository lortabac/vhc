#!/bin/sh
# Group B's upstream code (D183): unpacks the pieces that
# bench/b/PROG/upstream.tsv pins into bench/b/PROG/upstream/. No
# network, no GHC. bench-import.sh calls it for group b.
# Usage: bench-import-b.sh import|check [PROG...] | digest PROG | lint PROG...
#   import   no PROG: every bench/b/*/ with an upstream.tsv
#   digest   the digest that bench/b/PROG/upstream/.import must have
#   check    for bench-suite.sh: exit 2 with a hint if a PROG (no PROG:
#            every dir) with upstream.tsv has no marker or a stale one.
#            Writes nothing
#   lint     the import's row check of each PROG's upstream.tsv (none:
#            ok). No unpack, no cache, writes nothing
# upstream.tsv and patches/: the format is in bench/b/README.md.
# Environment:
#   BENCH_CABAL_DIR  the cabal dir with packages/ (build/bench/cabal)
#   YCHR_DIR         the YCHR clone, for git rows. Read with git only.
#                    A trusted clone: git archive uses its config and
#                    the commit's .gitattributes.
#   BENCH_ROOT, BENCH_BUILD_DIR  as in bench-import.sh, for tests.
# Exit: 0 ok, 2 error. On an error every upstream/ is left as it was.
set -u
set -f

# Same setup as bench-import.sh.
unset CDPATH GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY \
  GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_PREFIX

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(dirname "$here")
cd "$root" || exit 2

die() {
  printf 'bench-import: %s\n' "$*" >&2
  exit 2
}

# abs DIR: DIR as an absolute path (relative ones are under $root).
abs() {
  case $1 in
    /*) printf '%s\n' "$1" ;;
    *) printf '%s\n' "$root/$1" ;;
  esac
}

tab=$(printf '\t')
BENCH_ROOT=${BENCH_ROOT:-bench}
BENCH_BUILD_DIR=${BENCH_BUILD_DIR:-build/bench}
cabal=$(abs "${BENCH_CABAL_DIR:-build/bench/cabal}")
b=$BENCH_ROOT/b

# digest_of DIR: sha256 of the sha256sum lines of DIR's upstream.tsv
# and patches, and of this script. Paths are relative, so a copy of
# the tree gives the same digest.
digest_of() {
  {
    (cd "$1" && sha256sum upstream.tsv &&
       { [ ! -d patches ] || find patches -type f -exec sha256sum {} +; })
    (cd "$here" && sha256sum bench-import-b.sh)
  } | LC_ALL=C sort | sha256sum | cut -d ' ' -f 1
}

# lint_tsv FILE SHOWN: the rows of upstream.tsv FILE, SHOWN in the
# messages. read skips a last line with no newline: refuse it.
lint_tsv() {
  [ -z "$(tail -c 1 "$1")" ] || die "$2: no final newline"
  awk -F '\t' -v f="$2" '
    function bad(msg) { print f ":" NR ": " msg; err = 1 }
    $1 != "hackage" && $1 != "git" { bad("unknown kind: " $1); next }
    NF < 4 || NF > 5 { bad("want 4 or 5 tab-separated fields"); next }
    $1 == "hackage" {
      if ($2 !~ /^[A-Za-z0-9]+(-[A-Za-z0-9]+)*$/) bad("bad package: " $2)
      if ($3 !~ /^[0-9]+(\.[0-9]+)*$/) bad("bad version: " $3)
      if ($4 !~ /^[0-9a-f]+$/ || length($4) != 64) bad("bad sha256: " $4)
      t = $2 "-" $3
    }
    $1 == "git" {
      if ($2 != "YCHR_DIR") bad("git source: want YCHR_DIR, got " $2)
      if ($3 !~ /^[0-9a-f]+$/ || length($3) != 40) bad("bad commit: " $3)
      if ($4 !~ /^[a-z0-9][a-z0-9-]*$/) bad("bad name: " $4)
      t = $4
    }
    NF == 5 && $5 != "-" {
      n = split($5, fs, ",")
      if (n == 0) bad("files: empty")
      for (i = 1; i <= n; i++) {
        if (fs[i] !~ /^[A-Za-z0-9._+-]+(\/[A-Za-z0-9._+-]+)*$/ ||
            ("/" fs[i] "/") ~ /\/\.\.?\//) bad("files: bad path: " fs[i])
      }
    }
    {
      if (t in seen) bad("given twice: " t)
      seen[t]
    }
    END { if (!err && NR == 0) bad("no rows"); exit err }
  ' "$1" >&2 || die "bad upstream.tsv"
}

usage="usage: bench-import.sh import|check b [PROG...] | digest b PROG | lint b PROG..."
[ $# -ge 1 ] || die "$usage"
verb=$1
shift
case $verb in
  digest)
    [ $# -eq 1 ] || die "$usage"
    [ -f "$b/$1/upstream.tsv" ] || die "no $b/$1/upstream.tsv"
    digest_of "$b/$1"
    exit 0 ;;
  check)
    if [ $# -eq 0 ]; then
      set +f
      for d in "$b"/*/; do
        [ ! -d "$d" ] || set -- "$@" "$(basename "$d")"
      done
      set -f
    fi
    for p; do
      [ -f "$b/$p/upstream.tsv" ] || continue
      u=$b/$p/upstream
      [ ! -L "$u" ] && [ -f "$u/.import" ] ||
        die "$u/.import is missing: make bench-import GROUP=b"
      [ "$(sed -n 's/^digest //p' "$u/.import")" = "$(digest_of "$b/$p")" ] ||
        die "$u is stale: make bench-import GROUP=b"
    done
    exit 0 ;;
  lint)
    [ $# -ge 1 ] || die "$usage"
    for p; do
      case $p in
        ''|*[!A-Za-z0-9_-]*) die "bad program name b/$p" ;;
      esac
      [ -d "$b/$p" ] || die "no program b/$p"
      [ ! -f "$b/$p/upstream.tsv" ] || lint_tsv "$b/$p/upstream.tsv" "$b/$p/upstream.tsv"
    done
    exit 0 ;;
  import) ;;
  *) die "$usage" ;;
esac

# The programs: the given ones, or every dir of bench/b.
list=
add() {
  case $1 in
    ''|*[!A-Za-z0-9_-]*) die "bad program name b/$1" ;;
  esac
  [ -d "$b/$1" ] || die "no program b/$1"
  case " $list " in
    *" $1 "*) return ;;
  esac
  if [ -f "$b/$1/upstream.tsv" ]; then
    list="$list $1"
  elif [ "$2" = given ]; then
    printf 'bench-import: b/%s: no upstream.tsv, skipped\n' "$1" >&2
  fi
}
if [ $# -eq 0 ]; then
  set +f
  for d in "$b"/*/; do
    [ ! -d "$d" ] || add "$(basename "$d")" all
  done
  set -f
fi
for p; do
  add "$p" given
done

# bd: BENCH_BUILD_DIR with its existing part made physical.
bd=$(abs "$BENCH_BUILD_DIR")
e=$bd
while [ ! -d "$e" ]; do e=$(dirname "$e"); done
bd=$(cd "$e" && pwd -P)${bd#"$e"}
br=$(cd "$BENCH_ROOT" && pwd -P) || die "no $BENCH_ROOT"
case $br/ in
  "$bd"/*) die "BENCH_BUILD_DIR holds BENCH_ROOT" ;;
esac

ygit() {
  git -c safe.directory='*' -C "$YCHR_DIR" "$@"
}

# YCHR_DIR is checked once, before any write, if a program has a git
# row. The toplevel check: a plain dir inside the vhc repo is no clone.
for p in $list; do
  grep -q "^git$tab" "$b/$p/upstream.tsv" || continue
  [ -n "${YCHR_DIR:-}" ] || die "b/$p: YCHR_DIR is not set: set it to a YCHR clone"
  nr="b/$p: YCHR_DIR $YCHR_DIR is not a git repository: set YCHR_DIR to a YCHR clone"
  [ -d "$YCHR_DIR" ] || die "$nr"
  ytop=$(ygit rev-parse --show-toplevel 2>/dev/null) || die "$nr"
  [ "$ytop" = "$(cd "$YCHR_DIR" && pwd -P)" ] || die "$nr"
  case $bd/ in
    "$ytop"/*) die "BENCH_BUILD_DIR is inside YCHR_DIR" ;;
  esac
  break
done

# check_dest: upstream/ is ours to replace (it has .import), or absent.
check_dest() {
  if [ -L "$dest" ] || { [ -e "$dest" ] && [ ! -f "$dest/.import" ]; }; then
    die "$dest was not made by bench-import: refusing to remove it"
  fi
}

# unpack Z TAR TOP SHOWN: checks the names and types in TAR (Z: z for
# gzip, or empty), then extracts it, or only $paths under TOP, to $new.
unpack() {
  tar -t${1}f "$2" > "$s/names" || die "b/$p: $4: cannot list it"
  awk -v t="$3/" 'index($0, t) != 1 || ("/" $0 "/") ~ /\/\.\.?\// { exit 1 }' \
    "$s/names" || die "b/$p: $4: not all under $3/"
  [ -z "$(tar -tv${1}f "$2" | cut -c 1 | tr -d 'd-')" ] ||
    die "b/$p: $4: links or special files"
  m=
  for w in $paths; do
    awk -v w="$3/$w" '$0 == w || index($0, w "/") == 1 { f = 1; exit } END { exit !f }' \
      "$s/names" || die "b/$p: $w not in $4"
    m="$m $3/$w"
  done
  tar -x${1}f "$2" --no-same-owner --no-same-permissions -C "$new" -- $m || die "b/$p: cannot extract $4"
}

# Not in $bd/import: group a wipes that.
stage=$bd/import-b
rm -rf "$stage" && mkdir -p "$stage" || die "cannot make $stage"

# Phase 1: stage every program, so an error leaves every upstream/ as
# it was. Staging per program: in/ (a copy of our files), new/ (the new
# upstream/), old/ (the old one during the swap).
for p in $list; do
  dest=$b/$p/upstream
  s=$stage/$p
  in=$s/in
  new=$s/new
  check_dest
  [ ! -e "$b/$p/patches" ] || [ -d "$b/$p/patches" ] || die "$b/$p/patches: not a dir"
  mkdir -p "$in" "$new" || die "cannot make $s"
  cp "$b/$p/upstream.tsv" "$in/" || die "cannot copy $b/$p/upstream.tsv"
  [ ! -e "$b/$p/patches" ] || cp -R "$b/$p/patches" "$in/" ||
    die "cannot copy $b/$p/patches"
  dg=$(digest_of "$in")

  lint_tsv "$in/upstream.tsv" "$b/$p/upstream.tsv"

  targets=
  while IFS=$tab read -r kind x v y files; do
    paths=
    [ "${files:--}" = - ] || paths=$(printf '%s\n' "$files" | tr ',' ' ')
    if [ "$kind" = hackage ]; then
      t=$x-$v
      tf=$cabal/packages/hackage.haskell.org/$x/$v/$t.tar.gz
      [ -f "$tf" ] || die "b/$p: no $tf: make bench-fetch GROUP=b PROGS=$p (coordinator)"
      cp "$tf" "$s/$t.tar.gz" || die "b/$p: cannot copy $tf"
      h=$(sha256sum < "$s/$t.tar.gz") || die "b/$p: cannot sum $tf"
      [ "${h%% *}" = "$y" ] || die "b/$p: $tf: sha256 is ${h%% *}, upstream.tsv wants $y"
      unpack z "$s/$t.tar.gz" "$t" "$tf"
    else
      t=$y
      ygit cat-file -e "$v^{commit}" 2>/dev/null ||
        die "b/$p: commit $v is not in $YCHR_DIR: git -C $YCHR_DIR fetch"
      for w in $paths; do
        ygit cat-file -e "$v:$w" 2>/dev/null || die "b/$p: $w not in $YCHR_DIR at $v"
      done
      # No lazy fetch: a partial clone would go to the network.
      GIT_NO_LAZY_FETCH=1 ygit -c core.autocrlf=false archive --prefix="$t/" "$v" -- $paths > "$s/$t.tar" ||
        die "b/$p: git archive $v failed in $YCHR_DIR"
      paths=
      unpack '' "$s/$t.tar" "$t" "$YCHR_DIR at $v"
    fi
    targets="$targets $t"
  done < "$in/upstream.tsv"

  # Patches: plain files named after a row. Applied outside any repo,
  # as in bench-import.sh.
  ceil=$(cd "$new" && pwd -P)
  for f in $(cd "$in" && [ ! -d patches ] || find patches -mindepth 1 ! -type d); do
    n=${f#patches/}
    n=${n%.patch}
    [ -f "$in/$f" ] && [ ! -L "$in/$f" ] && [ "$f" = "patches/$n.patch" ] ||
      die "$b/$p/$f: want patches/NAME.patch, a plain file"
    case "$targets " in
      *" $n "*) ;;
      *) die "$b/$p/$f: no row $n in upstream.tsv" ;;
    esac
    (cd "$new/$n" && GIT_CEILING_DIRECTORIES=$ceil && export GIT_CEILING_DIRECTORIES &&
       if git rev-parse --git-dir > /dev/null 2>&1; then exit 3; fi &&
       git apply -p1 --whitespace=nowarn "$in/$f" < /dev/null)
    case $? in
      0) ;;
      3) die "b/$p: git finds a repository at or above the staging dir" ;;
      *) die "b/$p: patches/$n.patch does not apply" ;;
    esac
  done
  printf 'digest %s\n' "$dg" > "$new/.import" || die "cannot write $new/.import"
  printf '%s\n' "$targets" > "$s/targets"
done

# Phase 2: the swaps, two renames each. Only a file system failure can
# leave some programs swapped and others not.
for p in $list; do
  dest=$b/$p/upstream
  s=$stage/$p
  check_dest
  if [ -e "$dest" ]; then
    mv "$dest" "$s/old" || die "cannot move $dest away"
  fi
  if ! mv "$s/new" "$dest"; then
    [ ! -e "$s/old" ] || mv "$s/old" "$dest"
    die "cannot move $s/new to $dest"
  fi
  rm -rf "$s/old" || die "cannot remove $s/old"
  printf 'b/%s:%s\n' "$p" "$(cat "$s/targets")"
done
n=0
for p in $list; do n=$((n + 1)); done
printf '%s\n' "bench-import: b: $n projects with upstream code, ok"
