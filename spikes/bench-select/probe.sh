#!/bin/sh
# The nofib probe (P/S01.T05): builds and times nofib's spectral and
# real programs at -O1 with tools/bench-suite.sh. See the README.
# Usage: probe.sh NOFIB_DIR SCRATCH [PATH...]
#   NOFIB_DIR  a nofib checkout: read once (copied), never written
#   SCRATCH    absolute, its parent must exist; all files go there
#   PATH       programs, like spectral/hartel/event (default: all)
# Environment:
#   GHC                 the compiler (ghc)
#   PROBE_BUILD_TIMEOUT seconds, cap on a build (600)
#   PROBE_RUN_TIMEOUT   seconds, cap on a run (120)
#   PROBE_MAKE_CHECK    1: check our vars against nofib's make show (1)
#   PROBE_VARS_ONLY     1: only that check, rows in vars.tsv, no builds
#   PROBE_KEEP          1: keep obj/ and run/ of each build
# Output: SCRATCH/probe.tsv (rows: see the README), one line per program
# on stderr. A program with a row is skipped: run it again to resume.
# A resume with other settings, or while an old run's processes still
# go, is refused. One probe per SCRATCH (SCRATCH/.lock).
# Exit: 0 done, 2 usage or setup error.
set -u
set -f
# GHC's messages have UTF-8 quotes: sed must read them as characters.
LC_ALL=C.UTF-8
export LC_ALL

sel=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=$(dirname "$(dirname "$sel")")
tools=$root/tools
. "$tools/nofib-lib.sh"

die() {
  echo "probe: $*" >&2
  exit 2
}
[ $# -ge 2 ] || die "usage: probe.sh NOFIB_DIR SCRATCH [PATH...]"
nofib=$1
s=$2
shift 2
for d in "$nofib" "$s"; do
  case $d in
    /*) ;;
    *) die "not an absolute path: $d" ;;
  esac
  case $d in
    *[\ \'\":\;\\]*) die "$d has a space, quote, colon, semicolon or backslash" ;;
  esac
done
s=${s%/}
nd=$(cd -P "$nofib" 2>/dev/null && pwd) || die "no dir $nofib"
# SCRATCH fully resolved, so a link can't point it into NOFIB_DIR.
[ ! -L "$s" ] || die "SCRATCH is a symlink: give the real path"
if [ -d "$s" ]; then
  sp=$(cd -P "$s" && pwd) || die "cannot enter $s"
else
  [ ! -e "$s" ] || die "$s is not a dir"
  sp=$(cd -P "$(dirname "$s")" 2>/dev/null && pwd) || die "no parent dir of $s"
  sp=$sp/${s##*/}
fi
case $sp/ in
  "$nd"/*) die "SCRATCH is inside NOFIB_DIR" ;;
esac
case $nd/ in
  "$sp"/*) die "NOFIB_DIR is inside SCRATCH" ;;
esac
for d in mk nofib-common spectral real; do
  [ -d "$nd/$d" ] || die "no $d in $nofib: not nofib?"
done

PROBE_BUILD_TIMEOUT=${PROBE_BUILD_TIMEOUT:-600}
PROBE_RUN_TIMEOUT=${PROBE_RUN_TIMEOUT:-120}
PROBE_MAKE_CHECK=${PROBE_MAKE_CHECK:-1}
PROBE_VARS_ONLY=${PROBE_VARS_ONLY:-}
PROBE_KEEP=${PROBE_KEEP:-}
GHC=${GHC:-ghc}
hc=$(command -v "$GHC") || die "no compiler: $GHC"
case $hc in
  /*) ;;
  *) die "GHC is not a path or on PATH: $GHC" ;;
esac
hcv=$("$hc" --numeric-version) || die "$hc --numeric-version failed"

# The runner's settings: none from the caller.
for v in $(env | sed -n 's/^\(BENCH_[A-Za-z0-9_]*\)=.*/\1/p'); do
  unset "$v"
done
BENCH_HC=$hc
BENCH_HC_OPTS=-O1
BENCH_BUILD_RUNS=1
BENCH_RUNS=1
BENCH_JOBS=
BENCH_RUN_PREFIX=
BENCH_TIMINGS=
BENCH_ROOT=$s/bench
BENCH_BUILD_DIR=$s/build
BENCH_OUT=$s/out
export BENCH_HC BENCH_HC_OPTS BENCH_BUILD_RUNS BENCH_RUNS BENCH_JOBS BENCH_RUN_PREFIX \
  BENCH_TIMINGS BENCH_ROOT BENCH_BUILD_DIR BENCH_OUT GHC

mkdir -p "$s/logs" || die "cannot make $s"

# One probe per SCRATCH. The lock holds the pid; a dead pid's lock is
# removed. Then no process of an old run may still use SCRATCH: a
# killed probe leaves its build or run going (timeout puts it in its
# own process group), and a resume would race with it.
lock=$s/.lock
if ! mkdir "$lock" 2>/dev/null; then
  old=$(cat "$lock/pid" 2>/dev/null)
  if [ -n "$old" ] && kill -0 "$old" 2>/dev/null; then
    die "another probe (pid $old) uses $s"
  fi
  echo "probe: removing the stale lock of pid ${old:-unknown}" >&2
  rm -rf "${lock:?}"
  mkdir "$lock" || die "cannot make $lock"
fi
trap 'rm -rf "$lock"' EXIT
trap 'exit 2' HUP INT TERM
echo $$ > "$lock/pid" || die "cannot write $lock/pid"
for d in "$s" "$sp"; do
  if pgrep -f "$d/build/" > /dev/null; then
    die "processes of an old run still use $d (pgrep -af $d/build/): wait for them"
  fi
done

# Copy first. After that NOFIB_DIR is read only for the commit (git
# rev-parse) on a resume. The commit: only if NOFIB_DIR is the top of
# its git tree (else git finds an outer repo). rev-parse reads only.
commit=unknown
if [ "$(git -C "$nd" rev-parse --show-toplevel 2>/dev/null)" = "$nd" ]; then
  commit=$(git -C "$nd" rev-parse HEAD 2>/dev/null) || commit=unknown
fi
src=$s/src
if [ -f "$src/.commit" ]; then
  [ "$commit" != unknown ] ||
    die "$nofib is not a git tree: its old copy can't be checked: use a new SCRATCH"
  [ "$(cat "$src/.commit")" = "$commit" ] ||
    die "$src is a copy of another nofib commit: use a new SCRATCH"
else
  rm -rf "${src:?}"
  mkdir -p "$src" && touch "$s/.start" &&
    cp -R "$nd/mk" "$nd/nofib-common" "$nd/spectral" "$nd/real" "$src/" &&
    chmod -R u+w "$src" && printf '%s\n' "$commit" > "$src/.commit" ||
    die "cannot copy $nofib to $src"
fi
NOFIB_COMMIT=$commit
export NOFIB_COMMIT

# The global packages: SRC_DEPS must be there.
pkgs=" $(set +f; cat "$("$hc" --print-libdir)"/package.conf.d/*.conf |
         sed -n 's/^name: *//p' | tr '\n' ' ')"

# The program list: SUBDIRS of spectral and real, one more level for a
# dir that has SUBDIRS (hartel, eff). Also any direct subdir with a
# Makefile that SUBDIRS leaves out (note not-in-SUBDIRS). Lines: path,
# then the note.
walk() {
  for g in spectral real; do
    load_vars "$src/$g"
    listed=$(var subdirs)
    for d in $listed; do
      [ -f "$src/$g/$d/Makefile" ] || continue
      load_vars "$src/$g/$d"
      sub=$(var subdirs)
      if [ -n "$sub" ]; then
        for e in $sub; do
          [ ! -f "$src/$g/$d/$e/Makefile" ] || printf '%s\t\n' "$g/$d/$e"
        done
      else
        printf '%s\t\n' "$g/$d"
      fi
    done
    set +f
    for f in "$src/$g"/*/Makefile; do
      [ -f "$f" ] || continue
      d=${f%/Makefile}
      d=${d##*/}
      case " $(words "$listed") " in
        *" $d "*) ;;
        *) printf '%s\tnot-in-SUBDIRS\n' "$g/$d" ;;
      esac
    done
    set -f
  done
}

# name_of PATH: the bench name: the leaf, or parent-leaf, lowercased.
name_of() {
  case $1 in
    */*/*) n=${1#*/} ;;
    *) n=${1##*/} ;;
  esac
  printf '%s\n' "$n" | tr 'A-Z' 'a-z' | sed 's|/|-|g'
}

# mk_show PATH VALUE MODE: nofib's value, white space normalised.
mk_show() {
  v=$(timeout -k 5 60 make -s -C "$src/$1" show VALUE="$2" mode="$3" WithNofibHc="$hc" \
        < /dev/null 2>/dev/null) || return 1
  words "$(printf '%s\n' "$v" | sed -n "s/^$2=\"\\(.*\\)\"\$/\\1/p")"
}

# vars_check PATH: same, differs:V,... or error:make. Needs load_vars.
# Details in logs/NAME.vars.
vars_check() {
  vlog=$s/logs/$name.vars
  : > "$vlog"
  bad=
  for c in PROG_ARGS.norm PROG_ARGS.slow STDIN_FILE.norm STDIN_FILE.slow \
           RUNTEST_OPTS.norm SRC_DEPS.norm; do
    v=${c%.*}
    m=${c#*.}
    theirs=$(mk_show "$1" "$v" "$m") || { echo error:make; return 0; }
    case $v in
      PROG_ARGS) ours=$(raw_args "$m") ;;
      STDIN_FILE) ours=$(stdin_src "$src/$1" "$m") ;;
      RUNTEST_OPTS) ours=$(runtest_opts) ;;
      SRC_DEPS) ours=$(words "$(var src_deps)") ;;
    esac
    printf '%s\tmake=%s\tours=%s\n' "$c" "$theirs" "$ours" >> "$vlog"
    [ "$theirs" = "$ours" ] || bad="$bad${bad:+,}$c"
  done
  if [ -n "$bad" ]; then echo "differs:$bad"; else echo same; fi
}

# The reason of a failed build, from build.log and the runner's stderr.
build_reason() {
  log=$s/build/$group/$name/build.log
  r=
  [ ! -f "$log" ] || r=$(sed -n \
    -e "s/.*hidden package [‘'\`]\\([^’']*\\)[’'].*/needs \\1/p" \
    -e "s/.*cannot satisfy -package \\([^ ]*\\).*/needs \\1/p" \
    -e "s/.*Could not find module [‘'\`]\\([^’']*\\)[’'].*/missing module \\1/p" \
    "$log" | head -n 1)
  if [ -z "$r" ] && grep -q "timed out" "$1"; then
    r="build timeout"
  fi
  if [ -z "$r" ] && [ -f "$log" ]; then
    r=$(grep -i 'error' "$log" | head -n 1 | tr -d '\t' | cut -c 1-100)
  fi
  if [ -z "$r" ]; then
    r=$(grep 'FAIL' "$1" | head -n 1 | tr -d '\t' | cut -c 1-100)
  fi
  printf '%s\n' "${r:-build failed}"
}

# run_mode MODE: one runner run. Sets t (run_s), o (*_out), k (rss_kb).
run_mode() {
  m=$1
  marker=$s/logs/.marker
  touch "$marker"
  rerr=$s/logs/$name.$m.err
  rd=$s/build/$group/$name/run
  rm -rf "${rd:?}"
  row=$(BENCH_MODE=$m BENCH_TIMEOUT=$PROBE_RUN_TIMEOUT \
          sh "$root/tools/bench-suite.sh" run "$group" "$name" < /dev/null 2> "$rerr")
  st=$?
  e=$s/bench/$group/$name/expected/$m
  w=$(find "$bd" -newer "$marker" -type f | while read -r f; do
         printf '%s\n' "${f#"$bd/"}"
       done | sort | tr '\n' ',' | sed 's/,$//')
  [ -z "$w" ] || writes="$writes${writes:+,}$w"
  if [ $st -eq 0 ]; then
    t=$(printf '%s\n' "$row" | cut -f 6)
    k=$(printf '%s\n' "$row" | cut -f 9)
    if [ -s "$e/stdout" ] || [ -f "$e/stderr" ]; then o=ok; else o=ok-empty; fi
    return 0
  fi
  t=-
  k=-
  o=-
  if [ -f "$rd/time" ]; then
    t=$(tail -n 1 "$rd/time" | cut -d ' ' -f 1)
    k=$(tail -n 1 "$rd/time" | cut -d ' ' -f 4)
  fi
  {
    [ ! -f "$rd/stdout" ] || diff -u "$e/stdout" "$rd/stdout" | head -n 200
    if [ -f "$e/stderr" ] && [ -f "$rd/stderr" ]; then
      diff -u "$e/stderr" "$rd/stderr" | head -n 200
    elif [ -s "$rd/stderr" ]; then
      diff -u /dev/null "$rd/stderr" | head -n 200
    fi
  } > "$s/logs/$name.$m.diff"
  want=$(cat "$e/exit" 2>/dev/null)
  got=$(sed -n 's/^Command exited with non-zero status \([0-9]*\)$/\1/p' "$rd/time" \
          2>/dev/null)
  sig=$(sed -n 's/^Command terminated by signal \([0-9]*\)$/\1/p' "$rd/time" 2>/dev/null)
  if [ ! -f "$rd/time" ]; then
    o=fail # it did not run: see logs/NAME.MODE.err
  elif grep -q "timed out after" "$rerr"; then
    o=timeout
  elif [ -n "$sig" ]; then
    o="signal $sig"
  elif [ "${got:-0}" != "$want" ]; then
    o="exit ${got:-0}"
  elif ! cmp -s "$e/stdout" "$rd/stdout"; then
    o=stdout
  elif grep -q -e 'stderr differs' -e 'stderr is not empty' "$rerr"; then
    o=stderr
  elif grep -q "no INIT line" "$rerr"; then
    o=noinit
  else
    o=fail
  fi
}

# probe PATH NOTE: one program, one row.
probe() {
  path=$1
  notes=$2
  name=$(name_of "$path")
  group=${path%%/*}
  load_vars "$src/$path" || { echo "probe: cannot read $path/Makefile" >&2; return 0; }
  vc=skip
  if [ -n "$PROBE_VARS_ONLY" ]; then
    vc=$(vars_check "$path")
    printf 'V\t%s\t%s\t%s\n' "$path" "$name" "$vc" >> "$s/vars.tsv"
    echo "probe: $path: vars $vc" >&2
    return 0
  fi
  [ "$PROBE_MAKE_CHECK" != 1 ] || vc=$(vars_check "$path")
  deps=$(words "$(var src_deps)")
  missing=
  for d in $deps; do
    case $pkgs in
      *" $d "*) ;;
      *) missing="$missing${missing:+,}$d" ;;
    esac
  done
  build=y
  reason=-
  c=-
  ns=- no=- nk=- ss=- so=- sk=-
  writes=
  bd=$s/bench/$group/$name
  if [ -n "$missing" ]; then
    build=excluded
    reason="needs $missing"
  else
    rm -rf "${bd:?}" "${s:?}/build/$group/$name"
    mkdir -p "$s/bench/$group" || die "cannot make $s/bench/$group"
    cv=$(GHC=$hc sh "$tools/nofib-convert.sh" "$src" "$path" "$bd" < /dev/null \
           2> "$s/logs/$name.convert")
    if [ $? -ne 0 ]; then
      build=n
      reason="convert: $(tail -n 1 "$s/logs/$name.convert" | sed 's/^convert: //' |
                         tr -d '\t' | cut -c 1-100)"
    else
      notes="$notes${notes:+;}$cv"
      notes=${notes%;}
      brow=$(BENCH_TIMEOUT=$PROBE_BUILD_TIMEOUT \
               sh "$root/tools/bench-suite.sh" build "$group" "$name" \
               < /dev/null 2> "$s/logs/$name.build")
      if [ $? -ne 0 ]; then
        build=n
        reason=$(build_reason "$s/logs/$name.build")
      else
        c=$(printf '%s\n' "$brow" | cut -f 4)
        run_mode norm
        ns=$t no=$o nk=$k
        case ";$notes;" in
          *";slow=norm;"*) ss=$ns so=$no sk=$nk ;;
          *) run_mode slow; ss=$t so=$o sk=$k ;;
        esac
      fi
    fi
  fi
  [ -z "$writes" ] || notes="$notes${notes:+;}writes:$writes"
  pick=-
  for pm in norm slow; do
    if [ $pm = norm ]; then pt=$ns po=$no; else pt=$ss po=$so; fi
    case $po in ok|ok-empty) ;; *) continue ;; esac
    if awk -v t="$pt" 'BEGIN { exit !(t + 0 >= 1 && t + 0 <= 10) }'; then
      pick=$pm
      break
    fi
  done
  dcol=$(printf '%s' "$deps" | tr ' ' ',')
  printf 'P\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$path" "$name" "$build" "$reason" "${dcol:--}" "$c" "$ns" "$no" "$nk" \
    "$ss" "$so" "$sk" "$pick" "$vc" "${notes:--}" >> "$s/probe.tsv"
  echo "probe: $path: build $build ($reason), compile $c, norm $ns $no, slow $ss $so" >&2
  [ -n "$PROBE_KEEP" ] || rm -rf "${s:?}/build/$group/$name/obj" "$s/build/$group/$name/run"
}

lfile=$s/logs/.list
: > "$lfile" || die "cannot write $lfile"
if [ $# -gt 0 ]; then
  for p in "$@"; do
    p=${p%/}
    case /$p/ in
      */../*|*/./*|//*) die "bad PATH: $p" ;;
    esac
    case $p in
      spectral/*|real/*) ;;
      *) die "PATH not under spectral/ or real/: $p" ;;
    esac
    [ -f "$src/$p/Makefile" ] || die "no program $p"
    printf '%s\t\n' "$p" >> "$lfile"
  done
else
  walk > "$lfile"
fi

if [ -n "$PROBE_VARS_ONLY" ]; then tsv=$s/vars.tsv; else tsv=$s/probe.tsv; fi
# A resume must have the settings of the I rows.
settings="hc	$hc
hc_version	$hcv
hc_opts	$BENCH_HC_OPTS
build_timeout	$PROBE_BUILD_TIMEOUT
run_timeout	$PROBE_RUN_TIMEOUT"
if [ -f "$tsv" ]; then
  tab=$(printf '\t')
  old=$(awk -F "$tab" '$1 == "I" && ($2 == "hc" || $2 == "hc_version" ||
          $2 == "hc_opts" || $2 == "build_timeout" || $2 == "run_timeout") {
          print $2 "\t" $3 }' "$tsv")
  [ "$old" = "$settings" ] ||
    die "$tsv has other settings (I rows: hc, hc_version, hc_opts or a timeout)"
else
  {
    printf 'I\tnofib_commit\t%s\n' "$commit"
    printf '%s\n' "$settings" | while IFS= read -r l; do printf 'I\t%s\n' "$l"; done
    printf 'I\tdate\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    printf 'I\thost\t%s\n' "$(uname -m), $(nproc) cpus"
  } > "$tsv"
fi

tab=$(printf '\t')
while IFS=$tab read -r p n; do
  [ -n "$p" ] || continue
  tag=P
  [ -z "$PROBE_VARS_ONLY" ] || tag=V
  if awk -F "$tab" -v t="$tag" -v p="$p" '$1 == t && $2 == p { f = 1 } END { exit !f }' \
       "$tsv"; then
    continue
  fi
  probe "$p" "$n"
done < "$lfile"
exit 0
