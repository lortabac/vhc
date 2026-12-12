# S2 variants (S07.T06): the V rows of variants.sh to stats and gains.
# Use: LC_ALL=C awk -v what=WHAT -f var-rows.awk variants.tsv
# Run it with LC_ALL=C (a decimal comma locale misreads the numbers).
#   what=rows   VS, VG and VGEO rows (TSV)
#   what=table  the README table (Markdown)
# V rows: V prog variant round run_minus_init init mut gc rss_kb wall.
# Gain of V against REF on a program: (REF median - V median) / REF
# median, in %, on run_minus_init: above 0 means V is faster.
# Disjoint: V's min..max and REF's don't overlap. The pairs: l3, s40
# and nowrap against l2; nowrap against s40 too (same score).
# VGEO: 1 - the geometric mean of V median / REF median, in %.
# Exit 1: a bad V row, no V row, or a variant with a program missing.
BEGIN { FS = "\t"; OFS = "\t" }
$1 != "V" { next }
{
  if (NF != 10) bad("V row with " NF " fields")
  p = $2; v = $3
  if (!(p in seenp)) { seenp[p] = 1; progs[++np] = p }
  if (!(v in seenv)) { seenv[v] = 1; vars[++nv] = v }
  k = p SUBSEP v
  n[k]++
  rmi[k, n[k]] = $5; init[k, n[k]] = $6; mut[k, n[k]] = $7
  gc[k, n[k]] = $8; rss[k, n[k]] = $9
  rows++
}
function bad(msg) {
  printf "var-rows.awk: %s:%d: %s\n", FILENAME, FNR, msg > "/dev/stderr"
  failed = 1
  exit 1
}
function fail(msg) {
  printf "var-rows.awk: %s\n", msg > "/dev/stderr"
  failed = 1
  exit 1
}
# med K ARR: the median of ARR[K, 1..n[K]] (the mean of the middle
# two for an even count).
function med(k, arr,    i, j, m, t, s) {
  m = n[k]
  for (i = 1; i <= m; i++) s[i] = arr[k, i] + 0
  for (i = 2; i <= m; i++) {
    t = s[i]
    for (j = i - 1; j >= 1 && s[j] > t; j--) s[j + 1] = s[j]
    s[j + 1] = t
  }
  if (m % 2) return s[(m + 1) / 2]
  return (s[m / 2] + s[m / 2 + 1]) / 2
}
function lo(k,    i, x) {
  x = rmi[k, 1] + 0
  for (i = 2; i <= n[k]; i++) if (rmi[k, i] + 0 < x) x = rmi[k, i] + 0
  return x
}
function hi(k,    i, x) {
  x = rmi[k, 1] + 0
  for (i = 2; i <= n[k]; i++) if (rmi[k, i] + 0 > x) x = rmi[k, i] + 0
  return x
}
function f3(x) { return sprintf("%.3f", x) }
function f1(x) { return sprintf("%+.1f", x) }
# The references of variant V, space separated.
function refs(v) {
  if (v == "l2" || !("l2" in seenv)) return ""
  if (v == "nowrap" && ("s40" in seenv)) return "s40 l2"
  return "l2"
}
function gain(p, v, r) { return (mrmi[p, r] - mrmi[p, v]) / mrmi[p, r] * 100 }
function disjoint(p, v, r) {
  return (hi(p SUBSEP v) < lo(p SUBSEP r) || lo(p SUBSEP v) > hi(p SUBSEP r)) ? "yes" : "no"
}
END {
  if (failed) exit 1
  if (rows == 0) fail("no V row")
  for (i = 1; i <= np; i++)
    for (j = 1; j <= nv; j++) {
      k = progs[i] SUBSEP vars[j]
      if (!(k in n)) fail(vars[j] " has no row for " progs[i])
      mrmi[k] = med(k, rmi)
      if (mrmi[k] <= 0) fail(progs[i] " " vars[j] ": median run_minus_init not above 0")
    }
  if (what == "rows") {
    for (i = 1; i <= np; i++)
      for (j = 1; j <= nv; j++) {
        p = progs[i]; v = vars[j]; k = p SUBSEP v
        print "VS", p, v, n[k], f3(mrmi[k]), f3(lo(k)), f3(hi(k)), f3(med(k, init)),
          f3(med(k, mut)), f3(med(k, gc)), med(k, rss)
      }
    for (i = 1; i <= np; i++)
      for (j = 1; j <= nv; j++) {
        p = progs[i]; v = vars[j]
        nr = split(refs(v), rr, " ")
        for (m = 1; m <= nr; m++)
          print "VG", p, v, rr[m], f1(gain(p, v, rr[m])), disjoint(p, v, rr[m])
      }
    for (j = 1; j <= nv; j++) {
      v = vars[j]
      nr = split(refs(v), rr, " ")
      for (m = 1; m <= nr; m++) {
        ls = 0
        for (i = 1; i <= np; i++) ls += log(mrmi[progs[i], v] / mrmi[progs[i], rr[m]])
        print "VGEO", v, rr[m], f1((1 - exp(ls / np)) * 100)
      }
    }
  } else if (what == "table") {
    print "| prog | variant | runs | run−init median | min | max | MUT | GC | rss_kb |" \
      " gain (disjoint) |"
    print "|---|---|---|---|---|---|---|---|---|---|"
    for (i = 1; i <= np; i++)
      for (j = 1; j <= nv; j++) {
        p = progs[i]; v = vars[j]; k = p SUBSEP v
        g = ""
        nr = split(refs(v), rr, " ")
        for (m = 1; m <= nr; m++)
          g = g (m > 1 ? "; " : "") "vs " rr[m] " " f1(gain(p, v, rr[m])) "% (" \
            disjoint(p, v, rr[m]) ")"
        printf "| %s | %s | %d | %s | %s | %s | %s | %s | %s | %s |\n", p, v, n[k],
          f3(mrmi[k]), f3(lo(k)), f3(hi(k)), f3(med(k, mut)), f3(med(k, gc)),
          med(k, rss), g
      }
    for (j = 1; j <= nv; j++) {
      v = vars[j]
      nr = split(refs(v), rr, " ")
      for (m = 1; m <= nr; m++) {
        ls = 0
        for (i = 1; i <= np; i++) ls += log(mrmi[progs[i], v] / mrmi[progs[i], rr[m]])
        printf "| geometric mean | %s | | | | | | | | vs %s %s%% |\n", v, rr[m],
          f1((1 - exp(ls / np)) * 100)
      }
    }
  } else fail("what must be rows or table")
}
