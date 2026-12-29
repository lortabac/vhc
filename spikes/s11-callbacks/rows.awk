# Spike S11: the B rows of bench.ss to stats, effects, the Q rows and
# the README table. s10-cont's method, this bench's configs.
# Use: LC_ALL=C awk -v what=WHAT -f rows.awk bench.tsv...
#   what=rows   S, E and Q rows (TSV)
#   what=table  the README table (Markdown)
# Input: B config round ns gcs gc_ms, from all of a variant's bench
# processes. The calls group ran in one process, so its rounds pair
# up; every other config ran alone.
# Output rows:
#   S config median min max gcs_max gc_ms_max   (ns per call over the
#     rounds; the most collections and collector ms in one run)
#   E config base effect_% noise_% reliable verdict delta_ns  (calls
#     group only; base: the round's geomean of unsafe-1 and unsafe-2,
#     abs-unsafe for the abs configs, unsafe-1 for unsafe-2 (ctrl))
#     effect E = median over rounds of x_r / base_r, minus 1. noise S
#     = its interquartile range. delta_ns = median of x_r - base_r.
#     margin = |E_ctrl| + S_ctrl/2. verdict: above if E - S/2 >
#     margin, below if E + S/2 < -margin, else near; "-" for ctrl.
#     reliable: 5 rounds or more and S <= 2%.
#   Q name delta_ns ratio how verdict
#     how: paired (median of per-round values, same process) or
#     medians (difference or ratio of medians, two processes).
#     hooks         plain+hooks - unsafe
#     collect-safe  safe+hooks - plain+hooks
#     safe+hooks/unsafe: delta and ratio
#     abs-safe+hooks/abs-unsafe: delta and ratio
#     incall        cb-incall - cb-raw-safe (the machinery)
#     outer         cb-raw-safe - cb-raw-mixed (__collect_safe on the
#                   outer call of a round trip)
#     incall-outer  cb-incall - cb-incall-plain (the same, through the
#                   prototype)
#     dyn           dyn-percall - dyn-cached (C7)
#     vhc-old       abs-vhc - abs-old (s05-errno's sandbox.tsv: 3.03)
#     q2            over if safe+hooks - unsafe > 10 ns or the ratio
#                   > 2, else under
# Exit 1: no B row, a missing config or round, a time not above 0.
BEGIN { FS = "\t"; OFS = "\t"; minrounds = 5; limit = 2
  ncf = split("unsafe-1 unsafe-2 plain+hooks safe safe+hooks dyn-percall dyn-cached " \
              "dyn-safe+hooks abs-unsafe abs-safe+hooks abs-old abs-vhc cb-raw-safe " \
              "cb-raw-plain cb-raw-mixed cb-raw-n cb-incall cb-incall-plain", cfgs, " ")
  ng = split("unsafe-1 unsafe-2 plain+hooks safe safe+hooks dyn-cached abs-unsafe " \
             "abs-old abs-vhc", grp, " ")
  for (i = 1; i <= ng; i++) paired[grp[i]] = 1
  paired["unsafe"] = 1
}
$1 != "B" { next }
{
  if (NF != 6) bad("B row with " NF " fields")
  c = $2; r = $3 + 0
  if ($4 + 0 <= 0) bad("a time not above 0")
  if (r > nr) nr = r
  t[c, r] = $4 + 0; have[c, r] = 1
  if (!((c, "g") in gmax) || $5 + 0 > gmax[c, "g"]) gmax[c, "g"] = $5 + 0
  if (!((c, "m") in gmax) || $6 + 0 > gmax[c, "m"]) gmax[c, "m"] = $6 + 0
  rows++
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
function sortn(m, a,    i, j, x) {
  for (i = 2; i <= m; i++) {
    x = a[i]
    for (j = i - 1; j >= 1 && a[j] > x; j--) a[j + 1] = a[j]
    a[j + 1] = x
  }
}
function med(m, a) {
  sortn(m, a)
  if (m % 2) return a[(m + 1) / 2]
  return (a[m / 2] + a[m / 2 + 1]) / 2
}
# The P-quantile of sorted a[1..m], linear interpolation.
function quant(m, a, p,    h, f) {
  h = (m - 1) * p + 1
  f = int(h)
  if (f >= m) return a[m]
  return a[f] + (h - f) * (a[f + 1] - a[f])
}
function pct(x) { return sprintf("%.3f", x * 100) }
# The time of config c in round r; "unsafe" is the geomean.
function tof(c, r) {
  if (c == "unsafe") return sqrt(t["unsafe-1", r] * t["unsafe-2", r])
  return t[c, r]
}
# The median of config c over the rounds.
function cmed(c,    r, a) {
  for (r = 1; r <= nr; r++) a[r] = tof(c, r)
  return med(nr, a)
}
# The base of a calls-group config.
function baseof(c) {
  if (c == "unsafe-2") return "unsafe-1"
  if (c ~ /^abs-/) return "abs-unsafe"
  return "unsafe"
}
# x - y and x / y: paired when both ran in one process, else of the
# medians. Sets qd, qr, qh and qw for name.
function qset(name, x, y, withratio,    r, d, g) {
  qn[++nq] = name
  if ((x in paired) && (y in paired)) {
    for (r = 1; r <= nr; r++) {
      d[r] = tof(x, r) - tof(y, r); g[r] = tof(x, r) / tof(y, r)
    }
    qd[name] = med(nr, d); qr[name] = med(nr, g); qh[name] = "paired"
  } else {
    qd[name] = cmed(x) - cmed(y); qr[name] = cmed(x) / cmed(y); qh[name] = "medians"
  }
  qw[name] = withratio
}
END {
  if (failed) exit 1
  if (rows == 0) fail("no B row")
  for (j = 1; j <= ncf; j++)
    for (r = 1; r <= nr; r++)
      if (!((cfgs[j], r) in have)) fail(cfgs[j] ": no round " r)
  for (j = 1; j <= ncf; j++) {
    c = cfgs[j]
    for (r = 1; r <= nr; r++) a[r] = t[c, r]
    smed[c] = med(nr, a); smin[c] = a[1]; smax[c] = a[nr]
  }
  ne = 0
  for (j = 1; j <= ng; j++) {
    c = grp[j]
    if (c == "unsafe-1" || c == "abs-unsafe") continue
    b = baseof(c)
    for (r = 1; r <= nr; r++) {
      g[r] = tof(c, r) / tof(b, r); d[r] = tof(c, r) - tof(b, r)
    }
    e = med(nr, g) - 1
    noise = quant(nr, g, 0.75) - quant(nr, g, 0.25)
    ecf[++ne] = c; eb[c] = b; eff[c] = e; nz[c] = noise; dl[c] = med(nr, d)
    rel[c] = (nr >= minrounds && noise <= limit / 100) ? "reliable" : "unreliable"
  }
  margin = (eff["unsafe-2"] < 0 ? -eff["unsafe-2"] : eff["unsafe-2"]) + nz["unsafe-2"] / 2
  for (k = 1; k <= ne; k++) {
    c = ecf[k]
    if (c == "unsafe-2") { verd[c] = "-"; continue }
    if (eff[c] - nz[c] / 2 > margin) verd[c] = "above"
    else if (eff[c] + nz[c] / 2 < -margin) verd[c] = "below"
    else verd[c] = "near"
  }
  nq = 0
  qset("hooks", "plain+hooks", "unsafe", 0)
  qset("collect-safe", "safe+hooks", "plain+hooks", 0)
  qset("safe+hooks/unsafe", "safe+hooks", "unsafe", 1)
  qset("abs-safe+hooks/abs-unsafe", "abs-safe+hooks", "abs-unsafe", 1)
  qset("incall", "cb-incall", "cb-raw-safe", 0)
  qset("outer", "cb-raw-safe", "cb-raw-mixed", 0)
  qset("incall-outer", "cb-incall", "cb-incall-plain", 0)
  qset("dyn", "dyn-percall", "dyn-cached", 0)
  qset("vhc-old", "abs-vhc", "abs-old", 0)
  q2d = qd["safe+hooks/unsafe"]; q2r = qr["safe+hooks/unsafe"]
  q2 = (q2d > 10 || q2r > 2) ? "over" : "under"
  if (what == "rows") {
    for (j = 1; j <= ncf; j++) {
      c = cfgs[j]
      print "S", c, sprintf("%.3f", smed[c]), sprintf("%.3f", smin[c]),
        sprintf("%.3f", smax[c]), gmax[c, "g"], sprintf("%.3f", gmax[c, "m"])
    }
    for (k = 1; k <= ne; k++) {
      c = ecf[k]
      print "E", c, eb[c], pct(eff[c]), pct(nz[c]), rel[c], verd[c],
        sprintf("%.3f", dl[c])
    }
    for (k = 1; k <= nq; k++) {
      n = qn[k]
      print "Q", n, sprintf("%.3f", qd[n]), (qw[n] ? sprintf("%.3f", qr[n]) : "-"),
        qh[n], "-"
    }
    print "Q", "q2", sprintf("%.3f", q2d), sprintf("%.3f", q2r),
      qh["safe+hooks/unsafe"], q2
  } else if (what == "table") {
    printf "ns per call, median over %d rounds (min to max). GCs: the most\n", nr
    printf "collections in one run. E, S, Delta: calls group only (paired rounds).\n\n"
    printf "| Config | ns | GCs | Base | E | S | Delta ns | Reliable | Verdict |\n"
    printf "|---|---|---|---|---|---|---|---|---|\n"
    for (j = 1; j <= ncf; j++) {
      c = cfgs[j]
      printf "| %s | %.2f (%.2f to %.2f) | %d |", c, smed[c], smin[c], smax[c],
        gmax[c, "g"]
      if (c in eb)
        printf " %s | %s%% | %s%% | %.2f | %s | %s |\n", eb[c], pct(eff[c]), pct(nz[c]),
          dl[c], rel[c], verd[c]
      else
        printf " - | - | - | - | - | - |\n"
    }
    printf "\n| Q | Delta ns | Ratio | How |\n|---|---|---|---|\n"
    for (k = 1; k <= nq; k++) {
      n = qn[k]
      printf "| %s | %.2f | %s | %s |\n", n, qd[n],
        (qw[n] ? sprintf("%.3f", qr[n]) : "-"),
        qh[n]
    }
    printf "\nQ2: **%s** (safe+hooks - unsafe = %.2f ns, ratio %.3f; " \
      "the rule: > 10 ns or > 2).\n",
      q2, q2d, q2r
  } else {
    fail("what must be rows or table")
  }
}
