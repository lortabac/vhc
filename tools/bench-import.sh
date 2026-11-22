#!/bin/sh
# Makes group A (bench/a) from a local nofib checkout and our side of
# it in bench/nofib/ (D180). No network, no GHC.
# Usage: bench-import.sh VERB GROUP [--unchecked]
#   import GROUP [--unchecked]  makes bench/GROUP; --unchecked skips the
#                 sums check (to make expected.tsv the first time)
#   sums GROUP    expected.tsv's lines for the current bench/GROUP
#   digest GROUP  the digest that bench/GROUP/.import must have
#   check GROUP   for bench-suite.sh: exit 0 if GROUP is not imported
#                 or there is no bench/nofib/commit (before T04), else
#                 exit 2 with a hint if bench/GROUP is missing, not
#                 made by bench-import, stale (another digest) or
#                 imported --unchecked
# Group b goes to bench-import-b.sh (but check b exits 0 for now).
# Environment:
#   NOFIB_DIR        the nofib checkout (deps/nofib). Read with git
#                    rev-parse and git archive only. Relative: from the
#                    repo root.
#   BENCH_ROOT       the dir that holds the groups (bench). For tests only.
#   BENCH_BUILD_DIR  staging goes in its import/ (build/bench). For tests
#                    only. On another file system than BENCH_ROOT the
#                    swap copies, so it is not atomic.
# bench/nofib/: commit, programs.tsv, expected.tsv, patches/<name>.patch,
# expected/<name>/<mode>/<file> (bench/nofib/README.md).
# Exit: 0 ok, 2 error. On an error bench/a is left as it was.
set -u
set -f

# git apply must not find a repo above the staging dir. No CDPATH: cd
# must not print or jump.
unset CDPATH GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY \
  GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_PREFIX

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(dirname "$here")
cd "$root" || exit 2

die() {
  printf 'bench-import: %s\n' "$*" >&2
  exit 2
}

tab=$(printf '\t')
usage="usage: bench-import.sh import|sums|digest|check GROUP [--unchecked]"
[ $# -ge 2 ] || die "$usage"
verb=$1
group=$2
shift 2
# Group b: tools/bench-import-b.sh. check b comes in T03.
if [ "$group" = b ] && [ "$verb" != check ]; then
  exec sh "$here/bench-import-b.sh" "$verb" "$@"
fi
checked=checked
case $verb/$* in
  import/--unchecked) checked=unchecked ;;
  import/|sums/|digest/|check/) ;;
  *) die "$usage" ;;
esac
# check: only group a, and only once bench/nofib has its commit.
if [ "$verb" = check ]; then
  [ "$group" = a ] && [ -f "${BENCH_ROOT:-bench}/nofib/commit" ] || exit 0
fi
[ -n "$group" ] || die "GROUP is needed (a)"
[ "$group" = a ] || die "nothing to import for group $group"

BENCH_ROOT=${BENCH_ROOT:-bench}
BENCH_BUILD_DIR=${BENCH_BUILD_DIR:-build/bench}
NOFIB_DIR=${NOFIB_DIR:-deps/nofib}
nofib=$BENCH_ROOT/nofib
dest=$BENCH_ROOT/$group

# abs DIR: DIR as an absolute path (relative ones are under $root).
abs() {
  case $1 in
    /*) printf '%s\n' "$1" ;;
    *) printf '%s\n' "$root/$1" ;;
  esac
}

# read_commit DIR: DIR/commit's commit, into $c.
read_commit() {
  [ -f "$1/commit" ] || die "no $nofib/commit"
  c=$(cat "$1/commit")
  [ "$(wc -l < "$1/commit")" -eq 1 ] && [ ${#c} -eq 40 ] ||
    die "$nofib/commit: want one line with 40 hex digits"
  case $c in
    *[!0-9a-f]*) die "$nofib/commit: want one line with 40 hex digits" ;;
  esac
}

# digest_of DIR: sha256 of the sha256sum lines of DIR's inputs and of
# the tools that make the group. Not of README.md.
digest_of() {
  {
    (cd "$1" && for f in commit programs.tsv expected.tsv; do
       [ ! -f "$f" ] || sha256sum "$f"
     done &&
       for d in patches expected; do
         [ ! -d "$d" ] || find "$d" -type f -exec sha256sum {} +
       done)
    (cd "$here" && sha256sum bench-import.sh nofib-convert.sh nofib-lib.sh nofib-vars.awk)
  } | LC_ALL=C sort | sha256sum | cut -d ' ' -f 1
}

sums_header="name${tab}mode${tab}file${tab}bytes${tab}sha256"

# sums_of DIR: the header, then name, mode, file, bytes and sha256 of
# each expected/{norm,slow}/{stdout,stderr,exit} of DIR's programs.
# A file it cannot read is an error, not a short table.
sums_of() {
  rows=$(set +f
   for p in "$1"/*/; do
     [ -d "$p" ] || continue
     p=${p%/}
     for m in norm slow; do
       for f in stdout stderr exit; do
         x=$p/expected/$m/$f
         [ -f "$x" ] || continue
         b=$(wc -c < "$x") && h=$(sha256sum < "$x") || exit 2
         printf '%s\t%s\t%s\t%s\t%s\n' "${p##*/}" $m $f $((b)) "${h%% *}"
       done
     done
   done) || die "cannot sum $1"
  printf '%s\n' "$sums_header"
  [ -z "$rows" ] || printf '%s\n' "$rows" | LC_ALL=C sort
}

case $verb in
  sums)
    [ -d "$dest" ] || die "no $dest: make bench-import GROUP=$group"
    sums_of "$dest"
    exit 0 ;;
  digest)
    read_commit "$nofib"
    digest_of "$nofib"
    exit 0 ;;
  check)
    hint="make bench-import GROUP=$group"
    [ -e "$dest" ] || [ -L "$dest" ] || die "$dest is missing: $hint"
    if [ -L "$dest" ] || [ ! -f "$dest/.import" ]; then
      die "$dest was not made by bench-import: remove it, then $hint"
    fi
    read_commit "$nofib"
    [ "$(sed -n 's/^digest //p' "$dest/.import")" = "$(digest_of "$nofib")" ] ||
      die "$dest is stale: $hint"
    # --unchecked is for making expected.tsv, not for runs.
    ! grep -qx 'sums unchecked' "$dest/.import" ||
      die "$dest was imported unchecked: $hint"
    exit 0 ;;
esac

# import. Checks before any write.
read_commit "$nofib"
clone="clone nofib at $c into $NOFIB_DIR: git clone https://gitlab.haskell.org/ghc/nofib"
clone="$clone $NOFIB_DIR && git -C $NOFIB_DIR checkout $c"
[ -d "$NOFIB_DIR" ] || die "$clone"
top=$(git -C "$NOFIB_DIR" rev-parse --show-toplevel 2>/dev/null) || die "$clone"
[ "$top" = "$(cd "$NOFIB_DIR" && pwd -P)" ] || die "$clone"
# The checkout is there but on another commit: git clone would fail.
head=$(git -C "$NOFIB_DIR" rev-parse -q --verify HEAD)
[ "$head" = "$c" ] || die "nofib in $NOFIB_DIR is at ${head:-no commit}, not $c:" \
  "git -C $NOFIB_DIR fetch && git -C $NOFIB_DIR checkout $c"

# check_dest: bench/a is ours to replace (it has .import), or absent.
check_dest() {
  if [ -L "$dest" ] || { [ -e "$dest" ] && [ ! -f "$dest/.import" ]; }; then
    die "$dest was not made by bench-import: refusing to remove it"
  fi
}
check_dest
# read skips a last line with no newline: refuse it.
for f in programs.tsv expected.tsv; do
  [ -f "$nofib/$f" ] || die "no $nofib/$f"
  [ -z "$(tail -c 1 "$nofib/$f")" ] || die "$nofib/$f: no final newline"
done
[ "$(head -n 1 "$nofib/expected.tsv")" = "$sums_header" ] ||
  die "$nofib/expected.tsv: line 1 is not the header: $sums_header"

# Staging: in/ (a copy of bench/nofib), src/ (git archive), a/ (the
# new group), old/ (the old bench/a during the swap).
# Staging is wiped: not in the checkout, and not around bench/.
# bd: BENCH_BUILD_DIR with its existing part made physical.
bd=$(abs "$BENCH_BUILD_DIR")
e=$bd
while [ ! -d "$e" ]; do e=$(dirname "$e"); done
bd=$(cd "$e" && pwd -P)${bd#"$e"}
br=$(cd "$BENCH_ROOT" && pwd -P)
case $bd/ in
  "$top"/*) die "BENCH_BUILD_DIR is inside NOFIB_DIR" ;;
esac
case $br/ in
  "$bd"/*) die "BENCH_BUILD_DIR holds BENCH_ROOT" ;;
esac
stage=$bd/import
in=$stage/in
rm -rf "$stage" && mkdir -p "$in" "$stage/src" "$stage/a" || die "cannot make $stage"
cp "$nofib/commit" "$nofib/programs.tsv" "$nofib/expected.tsv" "$in/" ||
  die "cannot copy $nofib"
for d in patches expected; do
  [ ! -e "$nofib/$d" ] || cp -R "$nofib/$d" "$in/" || die "cannot copy $nofib/$d"
done
dg=$(digest_of "$in")

# programs.tsv: name, path, first, norm_args, slow_args, pkgs. - is
# none (pkgs) or nofib's (args).
awk -F '\t' -v hdr="name${tab}path${tab}first${tab}norm_args${tab}slow_args${tab}pkgs" '
  function bad(msg) { print "programs.tsv:" NR ": " msg; err = 1 }
  NR == 1 { if ($0 != hdr) bad("the header is not: " hdr); next }
  NF != 6 { bad("want 6 tab-separated fields"); next }
  {
    for (i = 1; i <= 6; i++) if ($i == "") bad("field " i " is empty")
    if ($1 !~ /^[a-z0-9_][a-z0-9_-]*$/ || $1 ~ /^(dist|obj|run)$/)
      bad("bad name: " $1)
    if ($2 !~ /^[A-Za-z0-9_-]+(\/[A-Za-z0-9_-]+)*$/) bad("bad path: " $2)
    if ($3 != "norm" && $3 != "slow") bad("first: want norm or slow, got " $3)
    if ($6 != "-" && $6 !~ /^[A-Za-z0-9-]+(,[A-Za-z0-9-]+)*$/) bad("bad pkgs: " $6)
    if ($1 in names) bad("name given twice: " $1)
    if ($2 in paths) bad("path given twice: " $2)
    names[$1]; paths[$2]; n++
  }
  END { if (!err && n == 0) bad("no programs"); exit err }
' "$in/programs.tsv" > "$stage/err" || { cat "$stage/err" >&2; die "bad programs.tsv"; }
tail -n +2 "$in/programs.tsv" > "$stage/list"
names=" $(cut -f 1 "$stage/list" | tr '\n' ' ')"

# Patches and own outputs: regular files, for programs of the list.
for f in $(cd "$in" && [ ! -d patches ] || find patches -mindepth 1 ! -type d); do
  n=${f#patches/}
  n=${n%.patch}
  [ -f "$in/$f" ] && [ ! -L "$in/$f" ] && [ "$f" = "patches/$n.patch" ] ||
    die "$nofib/$f: want patches/NAME.patch, a plain file"
  case $names in
    *" $n "*) ;;
    *) die "$nofib/$f: no program $n in programs.tsv" ;;
  esac
done
for f in $(cd "$in" && [ ! -d expected ] || find expected -mindepth 1 ! -type d); do
  n=${f#expected/}
  n=${n%%/*}
  case ${f#expected/$n/} in
    norm/stdout|norm/stderr|norm/exit|slow/stdout|slow/stderr|slow/exit) ;;
    *) die "$nofib/$f: want expected/NAME/MODE/FILE, MODE norm or slow," \
         "FILE stdout, stderr or exit" ;;
  esac
  [ -f "$in/$f" ] && [ ! -L "$in/$f" ] || die "$nofib/$f: not a plain file"
  case $names in
    *" $n "*) ;;
    *) die "$nofib/$f: no program $n in programs.tsv" ;;
  esac
done

# The sources, from the commit (never from the work tree).
tops=$(cut -f 2 "$stage/list" | cut -d / -f 1 | sort -u)
# No lazy fetch: a partial clone would go to the network.
GIT_NO_LAZY_FETCH=1 git -C "$NOFIB_DIR" archive "$c" -- nofib-common $tops \
  > "$stage/src.tar" ||
  die "git archive $c failed in $NOFIB_DIR"
tar -xf "$stage/src.tar" -C "$stage/src" || die "cannot extract $stage/src.tar"
rm -f "$stage/src.tar"
ceil=$(cd "$stage/a" && pwd -P)

# drop_note NOTE NOTES: the ;-separated NOTES without NOTE.
drop_note() {
  printf ';%s;\n' "$2" | sed "s/;$1;/;/; s/^;//; s/;\$//"
}

# mode_line MODE ARGS: the args line of MODE, ARGS or (-) the converter's.
mode_line() {
  if [ "$2" = - ]; then
    awk -v m="$1" '$1 == m { print; exit }' "$d/args"
  else
    printf '%s %s\n' "$1" "$2"
  fi
}

# changed MODE ARGS: "MODE ARGS (nofib: OLD)" when ARGS is not -.
changed() {
  [ "$2" != - ] || return 0
  old=$(awk -v m="$1" '$1 == m { $1 = ""; sub(/^ /, ""); print; exit }' "$d/args")
  printf '%s %s (nofib: %s)' "$1" "$2" "${old:-none}"
}

while IFS=$tab read -r name path first na sa pkgs; do
  s=$stage/src/$path
  d=$stage/a/$name
  [ ! -f "$s/boot.sh" ] || die "$name: boot.sh program, the import needs no GHC"
  notes=$(NOFIB_COMMIT=$c sh "$here/nofib-convert.sh" "$stage/src" "$path" "$d" \
            < /dev/null 2> "$stage/err") ||
    { cat "$stage/err" >&2; die "$name: nofib-convert.sh failed"; }

  # args: the first mode on top, overrides from programs.tsv.
  [ $first = norm ] && other=slow || other=norm
  [ $first = norm ] && fa=$na oa=$sa || fa=$sa oa=$na
  ach=$(changed norm "$na")
  sch=$(changed slow "$sa")
  ach="$ach${ach:+${sch:+; }}$sch"
  { mode_line $first "$fa" && mode_line $other "$oa"; } > "$d/args.new" &&
    mv "$d/args.new" "$d/args" || die "$name: cannot write args"

  # hc-opts: only base and pkgs. SRC_DEPS must be in pkgs.
  pk=
  [ "$pkgs" = - ] || pk=$(printf '%s\n' "$pkgs" | tr ',' ' ')
  o="-hide-all-packages -package base"
  for p in $pk; do
    o="$o -package $p"
  done
  rest=
  [ ! -f "$d/hc-opts" ] || set -- $(cat "$d/hc-opts")
  [ -f "$d/hc-opts" ] || set --
  while [ $# -gt 0 ]; do
    if [ "$1" = -package ] && [ $# -ge 2 ]; then
      case " base $pk " in
        *" $2 "*) ;;
        *) die "$name: SRC_DEPS has $2, not in pkgs" ;;
      esac
      shift 2
    else
      rest="$rest $1"
      shift
    fi
  done
  o="$o$rest"
  printf '%s\n' "$o" > "$d/hc-opts" || die "$name: cannot write hc-opts"

  pf=$in/patches/$name.patch
  own=$(cd "$in" && [ ! -d "expected/$name" ] ||
          find "expected/$name" -type f | sed "s|^expected/$name/||" | LC_ALL=C sort |
            tr '\n' ' ')
  own=${own% }
  rts=$(printf '%s\n' "$notes" | tr ';' '\n' | sed -n 's/^rts://p')
  # slow=norm is false once a mode's args changed; noref once we have
  # our own stdout.
  if [ -n "$ach" ]; then
    notes=$(drop_note slow=norm "$notes")
  fi
  case " $own " in
    *" norm/stdout "*|*" slow/stdout "*) notes=$(drop_note noref "$notes") ;;
  esac
  {
    printf '%s\n' "nofib $path, commit $c, https://gitlab.haskell.org/ghc/nofib" \
      "Imported by tools/bench-import.sh from a local checkout, not in this repository." \
      "Measured mode: $first."
    if [ -n "$ach" ]; then
      printf '%s\n' "Args scaled (D178 (3)): $ach"
    else
      printf '%s\n' "Args: nofib's"
    fi
    printf '%s\n' "hc-opts: $o (bench/nofib/programs.tsv)" \
      "RTS flags dropped: ${rts:-none}"
    if [ -f "$pf" ]; then
      printf '%s\n' "Patched: bench/nofib/patches/$name.patch"
    else
      printf '%s\n' "Patched: no"
    fi
    printf '%s\n' "Own expected: ${own:--}" "Converter notes: ${notes:--}" \
      "Licence: see bench/nofib/README.md."
  } > "$d/SOURCE" || die "$name: cannot write SOURCE"

  # The patch, by git apply outside any repo (inside one it skips
  # paths outside the current dir and says nothing).
  if [ -f "$pf" ]; then
    (cd "$d" && GIT_CEILING_DIRECTORIES=$ceil && export GIT_CEILING_DIRECTORIES &&
       if git rev-parse --git-dir > /dev/null 2>&1; then exit 3; fi &&
       git apply -p1 --whitespace=nowarn "$pf" < /dev/null)
    case $? in
      0) ;;
      3) die "$name: git finds a repository at or above the staging dir" ;;
      *) die "$name: patches/$name.patch does not apply" ;;
    esac
  fi
  for f in $own; do
    cp "$in/expected/$name/$f" "$d/expected/$f" || die "$name: cannot copy expected/$f"
  done
done < "$stage/list"

# Every expected file has its row in expected.tsv, and the other way.
if [ $checked = checked ]; then
  sums_of "$stage/a" > "$stage/sums" || die "cannot sum $stage/a"
  E=$in/expected.tsv awk -F '\t' '
    BEGIN { e = ENVIRON["E"] }
    FILENAME == e && FNR == 1 { next }
    FILENAME == e {
      k = $1 FS $2 FS $3
      if (NF != 5 || $4 !~ /^[0-9]+$/ || length($5) != 64 || $5 ~ /[^0-9a-f]/) {
        print "expected.tsv:" FNR ": bad row"; err = 1
      } else if (k in want) {
        print "expected.tsv:" FNR ": row given twice"; err = 1
      }
      want[k] = $4 FS $5
      next
    }
    FNR == 1 { next }
    {
      k = $1 FS $2 FS $3
      f = "a/" $1 "/expected/" $2 "/" $3
      if (!(k in want)) print f ": no row in expected.tsv"
      else if (want[k] != $4 FS $5) {
        split(want[k], w, FS)
        if (w[1] != $4) print f ": bytes differ from bench/nofib/expected.tsv"
        else print f ": sha256 differs from bench/nofib/expected.tsv"
      }
      if (!(k in want) || want[k] != $4 FS $5) err = 1
      seen[k]
    }
    END {
      for (k in want) if (!(k in seen)) {
        gsub(FS, " ", k); print "expected.tsv: " k ": no such file"; err = 1
      }
      exit err
    }
  ' "$in/expected.tsv" "$stage/sums" > "$stage/err" ||
    { sort "$stage/err" >&2; die "sums check failed (bench/a left as it was)"; }
fi
printf 'commit %s\ndigest %s\nsums %s\n' "$c" "$dg" $checked > "$stage/a/.import" ||
  die "cannot write $stage/a/.import"

# The swap: two renames on one file system.
check_dest
if [ -e "$dest" ]; then
  mv "$dest" "$stage/old" || die "cannot move $dest away"
fi
if ! mv "$stage/a" "$dest"; then
  [ ! -e "$stage/old" ] || mv "$stage/old" "$dest"
  die "cannot move $stage/a to $dest"
fi
rm -rf "$stage/old"

awk -F '\t' -v g="$group" '{ print g "/" $1 ": " $2 }' "$stage/list"
n=$(wc -l < "$stage/list")
[ $checked = checked ] && ok=ok || ok=unchecked
c12=$(printf '%.12s' "$c")
printf '%s\n' "bench-import: $group: $((n)) programs, nofib $c12, sums $ok"
