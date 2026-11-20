# Shared by nofib-convert.sh and spikes/bench-select/probe.sh (sourced,
# needs set -f): nofib's rules for one program, from the keys of
# nofib-vars.awk. The rules come from nofib's mk/opts.mk (PROG_ARGS,
# RUNTEST_OPTS) and mk/target.mk (STDIN_FILE, the runstdtest call).
# Needs $tools (this dir).

# nofib's default runstdtest flags (mk/opts.mk, not the "mp" way).
nofib_runtest='-ghc-timing +RTS -V0 -RTS'

# load_vars DIR: the keys of DIR/Makefile into $vars, its NOFIB_PROG
# (the dir name) into $nprog. Returns awk's status.
load_vars() {
  nprog=${1##*/}
  vars=$(awk -v prog="$nprog" -f "$tools/nofib-vars.awk" "$1/Makefile")
}

# var KEY: the value of KEY in $vars, or empty.
var() {
  printf '%s\n' "$vars" |
    awk -F '\t' -v k="$1" '$1 == k { sub(/^[^\t]*\t/, ""); print; exit }'
}

# words TEXT: TEXT with white space normalised (one space, none at the ends).
words() {
  set -- $1
  printf '%s\n' "$*"
}

# raw_args MODE: nofib's PROG_ARGS in MODE (norm or slow): the mode's
# opts, or PROG_ARGS if set with =, then what += added.
raw_args() {
  if [ "$(var prog_args_how)" = set ]; then
    words "$(var prog_args)"
  else
    words "$(var "$1_opts") $(var prog_args)"
  fi
}

# runtest_opts: nofib's RUNTEST_OPTS, defaults first.
runtest_opts() {
  words "$nofib_runtest $(var runtest_opts)"
}

# stdin_src DIR MODE: the name of nofib's STDIN_FILE in MODE, or empty.
stdin_src() {
  s=$(var stdin_file)
  if [ -n "$s" ]; then
    printf '%s\n' "$s"
  elif [ -f "$1/$nprog.$2stdin" ]; then
    printf '%s\n' "$nprog.$2stdin"
  elif [ -f "$1/$nprog.stdin" ]; then
    printf '%s\n' "$nprog.stdin"
  fi
}

# split_args MODE: the words runstdtest gets (RUNTEST_OPTS, then
# PROG_ARGS) as three lines: "args ...", the program's args; "rts ...",
# the +RTS ... -RTS groups we drop; "exit N", from -x N (0 if none).
# runstdtest's own flags are dropped (runstdtest/runstdtest.prl: -v,
# -ghc-timing, -stdout-binary, -stderr-binary; no Makefile has others).
# runstdtest's full rule is wider: it takes as its own any word that
# starts with -i, -t, -x (also -x3), -o1, -o2, -O, -fail, -prescript,
# -postscript, -accept-output, -cachegrind, -cpu-counting-, and all
# after --; -N<n> is its own and also goes to the program. No program
# arg of spectral or real hits it today (checked by hand). A port must
# add the rest.
split_args() {
  printf '%s %s\n' "$(runtest_opts)" "$(raw_args "$1")" | awk '{
    a = ""; r = ""; x = 0; inrts = 0
    for (i = 1; i <= NF; i++) {
      w = $i
      if (inrts) { if (w == "-RTS") inrts = 0; else r = r " " w; continue }
      if (w == "+RTS") { inrts = 1; continue }
      if (w == "-v" || w == "-ghc-timing" || w ~ /^-std(out|err)-binary/) continue
      if (w == "-x" && i < NF) { x = $(++i); continue }
      a = a " " w
    }
    sub(/^ /, "", a); sub(/^ /, "", r)
    print "args " a; print "rts " r; print "exit " x
  }'
}
