# The variables of one nofib program Makefile, as key<TAB>value lines.
# Use: awk -v prog=NAME -f nofib-vars.awk Makefile
# NAME is the program's dir name (nofib's NOFIB_PROG), for
# NAME_RUNTEST_OPTS. POSIX awk.
# Parsing: lines ending in \ are joined as make does (the \, the newline
# and the white space around them become one space); # starts a
# comment (after the join, as in make); recipe lines (a tab first)
# and include lines are skipped. NAME = v, :=, ?= and += as in make
# (no $ refs: nofib's program Makefiles have none).
# Keys (one line each, value may be empty; only the set ones):
#   norm_opts slow_opts fast_opts
#   prog_args       PROG_ARGS, and prog_args_how: set (=, replaces the
#                   mode opts) or append (+= only)
#   runtest_opts    SRC_RUNTEST_OPTS, NAME_RUNTEST_OPTS, EXTRA_RUNTEST_OPTS
#   src_deps src_hc_opts stdin_file subdirs srcs hs_srcs excluded_srcs
#   clean_files all_dirs
#   module_hc_opts  every <M>_HC_OPTS but SRC_HC_OPTS, joined
#   rules           yes if there is a rule (target: deps)
#   conditional     yes if there is an ifeq, ifneq, ifdef, ifndef
#   unknown         names of the other variables, space separated
BEGIN {
  known["NORM_OPTS"] = "norm_opts"
  known["SLOW_OPTS"] = "slow_opts"
  known["FAST_OPTS"] = "fast_opts"
  known["SRC_DEPS"] = "src_deps"
  known["SRC_HC_OPTS"] = "src_hc_opts"
  known["STDIN_FILE"] = "stdin_file"
  known["SUBDIRS"] = "subdirs"
  known["SRCS"] = "srcs"
  known["HS_SRCS"] = "hs_srcs"
  known["EXCLUDED_SRCS"] = "excluded_srcs"
  known["CLEAN_FILES"] = "clean_files"
  known["ALL_DIRS"] = "all_dirs"
  known["PROG_ARGS"] = "prog_args"
  known["SRC_RUNTEST_OPTS"] = "rt_src"
  known["EXTRA_RUNTEST_OPTS"] = "rt_extra"
  if (prog != "") known[prog "_RUNTEST_OPTS"] = "rt_prog"
  known["TOP"] = "-"
  line = ""
}
# trim S: S without white space at both ends.
function trim(s) {
  sub(/^[ \t]+/, "", s)
  sub(/[ \t]+$/, "", s)
  return s
}
# assign KEY OP VALUE: make's meaning of OP.
function assign(k, op, v) {
  if (op == "?=" && (k in val)) return
  if (op == "+=" && (k in val) && val[k] != "") val[k] = val[k] " " v
  else if (op == "+=" && (k in val)) val[k] = v
  else val[k] = v
  if (k == "prog_args") how = (op == "+=" && how != "set") ? "append" : "set"
}
# one LINE: a whole logical line.
function one(s,    name, op, v, k) {
  if (s ~ /^\t/) return
  sub(/#.*/, "", s)
  s = trim(s)
  if (s == "") return
  if (s ~ /^-?include[ \t]/) return
  if (s ~ /^(ifeq|ifneq|ifdef|ifndef)[ \t(]/) { conditional = 1; return }
  if (s ~ /^(else|endif)$/) return
  if (match(s, /^[A-Za-z_][A-Za-z0-9_.-]*[ \t]*[:+?]?=/)) {
    name = substr(s, 1, RLENGTH)
    v = trim(substr(s, RLENGTH + 1))
    op = "="
    if (name ~ /[:+?]=$/) op = substr(name, length(name) - 1)
    sub(/[ \t]*[:+?]?=$/, "", name)
    if (name in known) k = known[name]
    else if (name ~ /_HC_OPTS$/) k = "mhc_" name
    else { if (!(name in unk)) { unk[name] = 1; unknown = unknown " " name }; return }
    if (k != "-") assign(k, op, v)
    return
  }
  if (s ~ /:/) rules = 1
}
{
  l = $0
  if (line != "") sub(/^[ \t]+/, "", l)
  if (l ~ /\\$/) {
    sub(/[ \t]*\\$/, "", l)
    line = line l " "
    next
  }
  one(line l)
  line = ""
}
# put KEY NAME: prints NAME<TAB>the value of KEY, if KEY was set.
function put(k, name) {
  if (k in val) printf "%s\t%s\n", name, val[k]
}
END {
  if (line != "") one(line)
  put("norm_opts", "norm_opts")
  put("slow_opts", "slow_opts")
  put("fast_opts", "fast_opts")
  if ("prog_args" in val) {
    put("prog_args", "prog_args")
    printf "prog_args_how\t%s\n", how
  }
  rt = ""
  if ("rt_src" in val) rt = val["rt_src"]
  if ("rt_prog" in val) rt = trim(rt " " val["rt_prog"])
  if ("rt_extra" in val) rt = trim(rt " " val["rt_extra"])
  if (("rt_src" in val) || ("rt_prog" in val) || ("rt_extra" in val))
    printf "runtest_opts\t%s\n", rt
  put("src_deps", "src_deps")
  put("src_hc_opts", "src_hc_opts")
  m = ""
  for (k in val) if (k ~ /^mhc_/) m = trim(m " " val[k])
  if (m != "") printf "module_hc_opts\t%s\n", m
  put("stdin_file", "stdin_file")
  put("subdirs", "subdirs")
  put("srcs", "srcs")
  put("hs_srcs", "hs_srcs")
  put("excluded_srcs", "excluded_srcs")
  put("clean_files", "clean_files")
  put("all_dirs", "all_dirs")
  if (rules) print "rules\tyes"
  if (conditional) print "conditional\tyes"
  if (unknown != "") printf "unknown\t%s\n", trim(unknown)
}
