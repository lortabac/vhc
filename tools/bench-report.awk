# Markdown report of bench-suite.sh's group files (bench/README.md "Report").
# Use: awk [-v refdir=DIR] -f bench-report.awk GROUP.tsv...
# Reads B, R and I rows (blank lines are skipped, other lines are an
# error, and so is a file with no B or R row). B has 9 fields, or 12
# with hc_s cabal_s probe_s (D190). BS (11 or 14 fields) and RS (8
# fields) rows, the single samples, are checked and skipped. With
# refdir, the same file names are read from DIR for the ratios S (ref
# time / time) and R (run_minus_init_s / ref's). The time: hc_s if it
# is a number, else compile_s if not a cabal build (noop_s -), else
# none: a cabal row from before D190 has S n/a. A group with cabal
# builds also gets S_with_cabal (ref compile_s / compile_s, S before
# D190), information.
# A program with a B row and no R row is compile only (group c, smoke's
# compile-only): it goes in a second table, "Compile only", with S and
# no R. Its S goes in group c's S mean only.
# Run with LC_ALL=C.UTF-8 (numbers use a dot).
# SMALL: a compile_s under this (s) on either side flags S as "small":
# timer noise and fixed costs weigh a lot there.
BEGIN { SMALL = 0.5 }
function isnum(v) { return v ~ /^[0-9]+(\.[0-9]*)?$/ || v ~ /^\.[0-9]+$/ }
function fs(v) { return isnum(v) ? sprintf("%.3f", v) : (v == "" ? "-" : v) }
function bad(file, n, msg) {
  printf "bench-report: %s:%d: %s\n", file, n, msg > "/dev/stderr"
  failed = 1
}
# add SIDE LINE FILE N: one row (line N of FILE). Side "n" is the
# report's file, "r" the ref.
function add(side, line, file, n,    f, nf, g, p) {
  nf = split(line, f, "\t")
  if (f[1] == "I") {
    if (nf == 5 && !((side, f[2], f[4]) in info)) info[side, f[2], f[4]] = f[5]
    return
  }
  if ((f[1] == "BS" && (nf == 11 || nf == 14)) || (f[1] == "RS" && nf == 8)) return
  if (((f[1] == "B" && (nf == 9 || nf == 12)) || (f[1] == "R" && nf == 9)) && side == "n")
    rows[file] = 1
  if (f[1] == "B" && (nf == 9 || nf == 12)) {
    g = f[2]; p = f[3]
    bc[side, g, p] = f[4]; bcpu[side, g, p] = f[5]; brss[side, g, p] = f[6]
    noop[side, g, p] = f[7]
    plan[side, g, p] = f[8]; jn[side, g, p] = f[9]
    hcs[side, g, p] = f[10]; cabs[side, g, p] = f[11]; prs[side, g, p] = f[12]
    if (side == "n" && isnum(f[10])) hashc[g] = 1
    if (side == "n" && f[7] != "-") hascab[g] = 1
    seen(side, g, p)
  } else if (f[1] == "R" && nf == 9) {
    g = f[2]; p = f[3]
    mode[side, g, p] = f[4]; rc[side, g, p] = f[5]; run[side, g, p] = f[6]
    init[side, g, p] = f[7]; rmi[side, g, p] = f[8]; rss[side, g, p] = f[9]
    hasr[side, g, p] = 1
    seen(side, g, p)
  } else bad(file, n, "bad row: " f[1] " with " nf " fields")
}
# seen SIDE G P: the first time a program shows up.
function seen(side, g, p,    k) {
  k = g SUBSEP p
  if (side == "r") {
    if (!(k in rk)) { rk[k] = 1; rl[++nr] = k }
    return
  }
  if (k in nk) return
  nk[k] = 1
  if (!(g in gi)) { gi[g] = ++ng; gname[ng] = g }
  np[g]++
  pname[g, np[g]] = p
}
# stime SIDE G P: the time S uses (see the top), "" if none.
function stime(side, g, p) {
  if (isnum(hcs[side, g, p])) return hcs[side, g, p]
  if (!((side, g, p) in bc)) return rc[side, g, p]
  if (noop[side, g, p] == "-") return bc[side, g, p]
  return ""
}
function base(path,    n, a) { n = split(path, a, "/"); return a[n] }
# load FILE: reads the ref file; 0 if it can't be read.
function load(file,    line, st, n) {
  while ((st = (getline line < file)) > 0) {
    n++
    if (line !~ /^[ \t]*$/) add("r", line, file, n)
  }
  if (st < 0) return 0
  close(file)
  return 1
}
FNR == 1 && refdir != "" {
  if (!load(refdir "/" base(FILENAME))) noref[++nn] = base(FILENAME)
}
/^[ \t]*$/ { next }
{ add("n", $0, FILENAME, FNR) }
# ratio: a ratio num/den, or "n/a" (a - or 0 on either side).
function ratio(num, den) {
  if (!isnum(num) || !isnum(den) || num + 0 <= 0 || den + 0 <= 0) return "n/a"
  return (num + 0) / (den + 0)
}
# acc G KIND V: V goes into the geometric mean (unless n/a).
function acc(g, kind, v) {
  if (v == "n/a") return 0
  ls[g, kind] += log(v); cnt[g, kind]++
  return 1
}
function gmean(g, kind) { return exp(ls[g, kind] / cnt[g, kind]) }
function f2(v) { return v == "n/a" ? v : sprintf("%.2f", v) }
# sides G: each side's compiler (I rows), and a warning if they look odd.
function sides(g,    n, r) {
  n = "hc " info["n", g, "hc"] " " info["n", g, "hc_version"] ", opts '" \
    info["n", g, "hc_opts"] "'"
  r = "hc " info["r", g, "hc"] " " info["r", g, "hc_version"] ", opts '" \
    info["r", g, "hc_opts"] "'"
  printf "New: %s. Ref: %s.\n\n", n, r
  if (!(("n", g, "hc") in info) || !(("r", g, "hc") in info)) return
  if (info["n", g, "hc"] == info["r", g, "hc"] &&
      info["n", g, "hc_version"] == info["r", g, "hc_version"])
    printf "Warning: same hc and version on both sides (same compiler?).\n\n"
  if (info["n", g, "hc_opts"] != info["r", g, "hc_opts"])
    printf "Warning: hc_opts differ.\n\n"
}
function join(s, x) { return s == "" ? x : s ", " x }
# small V: V is a time under SMALL.
function small(v) { return isnum(v) && v + 0 < SMALL }
END {
  for (i = 1; i < ARGC; i++)
    if (!(ARGV[i] in rows)) {
      printf "bench-report: no rows in %s\n", ARGV[i] > "/dev/stderr"
      failed = 1
    }
  if (failed) exit 1
  for (i = 1; i <= ng; i++) {
    g = gname[i]
    printf "## Group %s\n\n", g
    # nrun, nco: programs with an R row, and compile only.
    nrun = nco = 0
    for (j = 1; j <= np[g]; j++)
      if (("n", g, pname[g, j]) in hasr) nrun++; else nco++
    if (nrun > 0) {
      # hc_s cabal_s probe_s only if the group has them.
      printf "| prog | mode | compile_s | noop_s | plan_s | compile_jn_s | run_s |" \
        " init_s | run_minus_init_s | rss_kb |%s\n", hashc[g] ? " hc_s | cabal_s | probe_s |" : ""
      print "|---|---|---|---|---|---|---|---|---|---|" (hashc[g] ? "---|---|---|" : "")
      for (j = 1; j <= np[g]; j++) {
        p = pname[g, j]
        if (!(("n", g, p) in hasr)) continue
        c = (("n", g, p) in bc) ? bc["n", g, p] : rc["n", g, p]
        m = mode["n", g, p]
        printf "| %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |", p,
          m == "" ? "-" : m, fs(c), fs(noop["n", g, p]), fs(plan["n", g, p]),
          fs(jn["n", g, p]), fs(run["n", g, p]), fs(init["n", g, p]),
          fs(rmi["n", g, p]), (rss["n", g, p] == "" ? "-" : rss["n", g, p])
        if (hashc[g])
          printf " %s | %s | %s |", fs(hcs["n", g, p]), fs(cabs["n", g, p]), fs(prs["n", g, p])
        printf "\n"
      }
      print ""
    }
    if (nco > 0) {
      print "Compile only:\n"
      print "| prog | compile_s | compile_cpu_s | compile_rss_kb | compile_jn_s |"
      print "|---|---|---|---|---|"
      for (j = 1; j <= np[g]; j++) {
        p = pname[g, j]
        if (("n", g, p) in hasr) continue
        printf "| %s | %s | %s | %s | %s |\n", p, fs(bc["n", g, p]),
          fs(bcpu["n", g, p]), (brss["n", g, p] == "" ? "-" : brss["n", g, p]),
          fs(jn["n", g, p])
      }
      print ""
    }
    if (refdir == "") continue
    printf "Ratios of %s (ref %s):\n\n", g, refdir
    sides(g)
    na = ""; miss = ""; old = ""
    if (nrun > 0) {
      print "| prog | mode | S | R | flag |" (hascab[g] ? " S_with_cabal |" : "")
      print "|---|---|---|---|---|" (hascab[g] ? "---|" : "")
      for (j = 1; j <= np[g]; j++) {
        p = pname[g, j]
        if (!(("n", g, p) in hasr)) continue
        m = mode["n", g, p]
        k = g SUBSEP p
        if (!(k in rk) || mode["r", g, p] != m) {
          printf "| %s | %s | missing | missing |  |%s\n", p, m == "" ? "-" : m,
            hascab[g] ? " missing |" : ""
          miss = join(miss, g "/" p)
          continue
        }
        c = (("n", g, p) in bc) ? bc["n", g, p] : rc["n", g, p]
        rcv = (("r", g, p) in bc) ? bc["r", g, p] : rc["r", g, p]
        tn = stime("n", g, p); tr = stime("r", g, p)
        s = ratio(tr, tn)
        if (tn == "" || tr == "") old = join(old, g "/" p)
        r = ratio(rmi["n", g, p], rmi["r", g, p])
        flag = (r != "n/a" && r > 5) ? "R > 5" : ""
        if (flag != "" && (g == "a" || g == "b")) over = join(over, g "/" p)
        if (s == "n/a") na = join(na, g "/" p " (S)")
        if (r == "n/a") na = join(na, g "/" p " (R)")
        acc(g, "S", s); acc(g, "R", r)
        printf "| %s | %s | %s | %s | %s |", p, m == "" ? "-" : m, f2(s), f2(r), flag
        if (hascab[g]) {
          sw = ratio(rcv, c)
          acc(g, "SW", sw)
          printf " %s |", f2(sw)
        }
        printf "\n"
      }
      print ""
    }
    # Compile only: S, and a flag for small times. A ref with an R row
    # for it is another shape: missing.
    if (nco > 0) {
      print "Compile only, S:\n"
      print "| prog | S | flag |"
      print "|---|---|---|"
      for (j = 1; j <= np[g]; j++) {
        p = pname[g, j]
        if (("n", g, p) in hasr) continue
        k = g SUBSEP p
        if (!(k in rk) || (("r", g, p) in hasr)) {
          printf "| %s | missing |  |\n", p
          miss = join(miss, g "/" p)
          continue
        }
        s = ratio(bc["r", g, p], bc["n", g, p])
        flag = (small(bc["n", g, p]) || small(bc["r", g, p])) ? "small" : ""
        if (s == "n/a") na = join(na, g "/" p " (S)")
        if (g == "c") acc(g, "S", s)
        printf "| %s | %s | %s |\n", p, f2(s), flag
      }
      print ""
    }
    # Programs only in the ref.
    for (j = 1; j <= nr; j++) {
      k = rl[j]
      split(k, kk, SUBSEP)
      if (kk[1] == g && !(k in nk)) miss = join(miss, g "/" kk[2])
    }
    if (old != "")
      printf "S n/a, cabal build without hc_s (file from before D190): %s\n\n", old
    if (na != "") printf "Left out of the means (n/a): %s\n\n", na
    if (miss != "") printf "Missing on one side, left out of the means: %s\n\n", miss
  }
  if (refdir == "") exit 0
  for (j = 1; j <= nn; j++)
    printf "No ref file for %s: all its programs are missing.\n\n", noref[j]
  print "## Summary\n"
  if (cnt["b", "S"] > 0) {
    S = gmean("b", "S"); printf "- S (geometric mean over group b): %.2f\n", S
  } else print "- S: n/a (no group b ratios)"
  if (hascab["b"] && cnt["b", "SW"] > 0)
    printf "- S with cabal's own cost (before D190), information: %.2f\n", gmean("b", "SW")
  if (cnt["a", "S"] > 0)
    printf "- Group a S, fixed costs (H10), not in the target: %.2f\n", gmean("a", "S")
  if (cnt["c", "S"] > 0)
    printf "- Group c S, information only: %.2f\n", gmean("c", "S")
  ra = cnt["a", "R"] > 0; rb = cnt["b", "R"] > 0
  if (ra) printf "- Group a R (geometric mean): %.2f\n", gmean("a", "R")
  if (rb) printf "- Group b R (geometric mean): %.2f\n", gmean("b", "R")
  if (ra && rb) R = sqrt(gmean("a", "R") * gmean("b", "R"))
  else if (ra) R = gmean("a", "R")
  else if (rb) R = gmean("b", "R")
  if (ra || rb) {
    note = ""
    if (!(ra && rb)) {
      o = ra ? "b" : "a"
      note = "; only " (ra ? "a" : "b") ", " o \
        (o in gi ? " has no R ratios" : " is not there")
    }
    printf "- R (geometric mean of the geometric means of a and b%s): %.2f\n", note, R
  } else print "- R: n/a (no ratios in a or b)"
  if (over != "")
    printf "- R > 5 (spec 1.1 wants R <= 5 per program), a and b: %s\n", over
  rule = "Target (S >= 2*max(R,1), R <= 5, and R <= 5 per program)"
  if (cnt["b", "S"] > 0 && (ra || rb)) {
    why = ""
    if (S < 2 * (R > 1 ? R : 1)) why = join(why, "S < 2*max(R,1)")
    if (R > 5) why = join(why, "R > 5")
    if (over != "") why = join(why, "per-program R > 5: " over)
    printf "\n%s: %s (S %.2f, R %.2f)\n", rule, why == "" ? "met" : "not met: " why, S, R
  } else printf "\n%s: not evaluated (needs S and R)\n", rule
}
