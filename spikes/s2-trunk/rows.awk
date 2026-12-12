# S2 trunk part (S07.T04a): GHC's and VHC's group files to rows.
# Use: LC_ALL=C awk -v what=WHAT -f rows.awk GHC.tsv VHC.tsv
# Run it with LC_ALL=C: under a locale with a decimal comma, awk reads
# 6.349 as 6 or 0 (run.sh sets it).
#   GHC.tsv, VHC.tsv  bench-suite group files (a.tsv or a.norm.tsv)
#   what=rows   RH, RATIO and GEOMEAN rows (TSV), for sandbox.tsv
#   what=table  the README table (Markdown)
#   what=check  "R prog x.xx" lines and "GEOMEAN x.xx", in bench-report's
#               rounding, for run.sh's cross-check
# R = VHC run_minus_init_s / GHC run_minus_init_s. The mean is
# geometric, from the unrounded ratios (as bench-report).
# Exit 1: a bad row, a file with no R row, a program on one side only,
# two modes for one program, or an R that is n/a (either side not
# above 0: bench-report leaves it out of the mean, but here it means
# something broke).
BEGIN {
  FS = "\t"; OFS = "\t"
  if (ARGC != 3) fail("want two files: GHC.tsv VHC.tsv")
}
FNR == 1 { side = (FILENAME == ARGV[1] ? "ghc" : "vhc") }
NF == 0 { next }
$1 == "I" && NF == 5 && $4 == "runs" { runs[side, $3] = $5; next }
$1 == "R" {
  if (NF != 9) bad("R row with " NF " fields")
  p = $3
  if ((side, p) in run) bad("two R rows for " p)
  mode[side, p] = $4; comp[side, p] = $5; run[side, p] = $6
  init[side, p] = $7; rmi[side, p] = $8; rss[side, p] = $9
  nrows[side]++
  if (side == "ghc") order[++np] = p
  next
}
function bad(msg) {
  printf "rows.awk: %s:%d: %s\n", FILENAME, FNR, msg > "/dev/stderr"
  failed = 1
  exit 1
}
function fail(msg) {
  printf "rows.awk: %s\n", msg > "/dev/stderr"
  failed = 1
  exit 1
}
# ratio P: the R of P, or "n/a".
function ratio(p) {
  if (rmi["ghc", p] + 0 <= 0 || rmi["vhc", p] + 0 <= 0) return "n/a"
  return rmi["vhc", p] / rmi["ghc", p]
}
function f2(v) { return sprintf("%.2f", v) }
function f3(v) { return sprintf("%.3f", v) }
# rh HC P: the RH row of P for HC.
function rh(hc, p) {
  print "RH", hc, "a", p, mode[hc, p], comp[hc, p], run[hc, p], init[hc, p],
    rmi[hc, p], rss[hc, p], ((hc, p) in runs ? runs[hc, p] : "-")
}
END {
  if (failed) exit 1
  if (nrows["ghc"] == 0) fail("no R row in the GHC file")
  if (nrows["vhc"] == 0) fail("no R row in the VHC file")
  if (nrows["ghc"] != nrows["vhc"]) fail("not the same programs on both sides")
  for (i = 1; i <= np; i++) {
    p = order[i]
    if (!(("vhc", p) in run)) fail(p " has no VHC R row")
    if (mode["ghc", p] != mode["vhc", p]) fail(p ": two modes")
    r[p] = ratio(p)
    if (r[p] == "n/a")
      fail(p ": R is n/a (run_minus_init_s GHC " rmi["ghc", p] ", VHC " rmi["vhc", p] ")")
    ls += log(r[p]); n++
  }
  g = exp(ls / n)
  if (what == "rows") {
    for (i = 1; i <= np; i++) { rh("ghc", order[i]); rh("vhc", order[i]) }
    for (i = 1; i <= np; i++) print "RATIO", order[i], f3(r[order[i]])
    print "GEOMEAN", f3(g)
  } else if (what == "table") {
    print "| prog | GHC run_s | init_s | run−init | rss_kb | VHC run_s | init_s |" \
      " run−init | rss_kb | R | trunk-hc compile_s |"
    print "|---|---|---|---|---|---|---|---|---|---|---|"
    for (i = 1; i <= np; i++) {
      p = order[i]
      printf "| %s | %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |\n", p,
        run["ghc", p], init["ghc", p], rmi["ghc", p], rss["ghc", p],
        run["vhc", p], init["vhc", p], rmi["vhc", p], rss["vhc", p],
        f2(r[p]), comp["vhc", p]
    }
    printf "| geometric mean | | | | | | | | | %s | |\n", f2(g)
  } else if (what == "check") {
    for (i = 1; i <= np; i++) print "R " order[i] " " f2(r[order[i]])
    print "GEOMEAN " f2(g)
  } else fail("what must be rows, table or check")
}
