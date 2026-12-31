# Spike S4: the T rows of run.sh to stats, the effect and the verdict.
# Use: LC_ALL=C awk -v what=WHAT [-v base=B] [-v decides=D] -f rows.awk timer.tsv
#   what=rows   S, E, Q, U, W and X rows (TSV)
#   what=table  the README table (Markdown)
#   base        the config the others are paired with (default base,
#               M4/S01; run.sh passes off)
#   decides     the config whose verdict counts (default link, M4/S01;
#               run.sh passes on)
# The defaults keep the committed M4/S01 .tsv files giving their
# numbers.
# Input rows:
#   T prog config round run_minus_init init mut gc rss_kb wall cpu colls
#   C prog ticks_ms ticks_ms_mut slices min med p90 max words segs
#   N prog config expiries switches checks quantum stack_limit tick_rate
#     walk_hops mut prims_variant (the took-effect count run, M4/S07)
#   H load-rounds L ... (the load just before the rounds; else the
#     first number of H load-start)
# Output rows:
#   S prog config median min max rss_median cpu_median spread
#     (run_minus_init in s; spread = (max - min) / median, in %)
#   E config effect_% noise_% reliable verdict role rss_% gc_% colls_%
#     range_%   (noise_% is the IQR; range_% = max - min, the old S)
#   X ticks_ms min max max/min (over the programs, from the C rows)
#   Q prog config effect_% q1_% q3_%   (per program: the median over
#     rounds of t[p,c,r] / t[p,base,r], minus 1, and its quartiles.
#     Not P: P is the micro's process rows)
#   U prog|all config delta_s q1_s q3_s expiries us_per_expiry
#     (the median over rounds of t[p,c,r] - t[p,base,r], and its
#     quartiles; all: of the sum over programs. expiries from the N
#     rows, summed for all; n/a with no N row or 0 expiries)
#   W prog|all delta_s q1_s q3_s effect_% q1_% q3_%   (only with both
#     on and nok: t[p,on,r] - t[p,nok,r] paired in the same round, the
#     -K walk; effect_% as Q, n/a for all)
# Per round i, G[c,i] = geomean over programs of t[p,c,i] / t[p,base,i]
# (paired: same round).
# Effect E[c] = median over rounds of G[c,i], minus 1: the change of
# the geometric-mean R (GHC's time is the same denominator in R for
# every config).
# Noise S[c] = the interquartile range q3 - q1 of G[c,i] over rounds
# (linear interpolation between the sorted values). One outlier round
# does not move it. The old S, max - min (the range), is kept as an
# extra column ("range") for comparison.
# reliable = 5 rounds or more and S <= 2% (the coordinator's call,
# D267). The load does not decide it; it is reported, and the table
# warns when it is 1 or more, or unknown.
# verdict: below if E + S/2 < 2%, above if E - S/2 > 2%, else near.
# role: decides (the decides config) or info.
# Memory, reported, not in the verdict, each the median over rounds,
# minus 1: rss_% from the geomean over programs of the RSS ratio;
# gc_% and colls_% from the ratio of the sums over programs (n/a when
# base's sum is 0 or a -s file had no colls line).
# Exit 1: a bad T row, no T row, a missing program or round, or a
# time not above 0.
BEGIN {
  FS = "\t"; OFS = "\t"; limit = 2; minrounds = 5
  if (base == "") base = "base"
  if (decides == "") decides = "link"
}
$1 == "H" && $2 == "load-start" && !haveload {
  split($3, la, " ")
  if (la[1] ~ /^[0-9.]+$/) { load = la[1] + 0; haveload = 1 }
  next
}
$1 == "H" && $2 == "load-rounds" {
  haveload = 0
  if ($3 ~ /^[0-9.]+$/) { load = $3 + 0; haveload = 1 }
  next
}
$1 == "C" { nc++; ct[nc] = $3 + 0; next }
$1 == "N" {
  if (NF != 12) bad("N row with " NF " fields")
  nexp[$2, $3] = $4 + 0
  next
}
$1 != "T" { next }
{
  if (NF != 12) bad("T row with " NF " fields")
  p = $2; c = $3; r = $4 + 0
  if (!(p in seenp)) { seenp[p] = 1; progs[++np] = p }
  if (!(c in seenc)) { seenc[c] = 1; cfgs[++ncf] = c }
  if (r > nr) nr = r
  k = p SUBSEP c
  n[k]++
  t[k, n[k]] = $5 + 0; rss[k, n[k]] = $9 + 0; cpu[k, n[k]] = $11 + 0
  tr[p, c, r] = $5 + 0; have[p, c, r] = 1
  rr[p, c, r] = $9 + 0; gr[p, c, r] = $8 + 0; cr[p, c, r] = $12 + 0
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
# sortmed M ARR: the median of ARR[1..M] (the mean of the middle two
# for an even count). Sorts ARR.
function sortmed(m, s,    i, j, x) {
  for (i = 2; i <= m; i++) {
    x = s[i]
    for (j = i - 1; j >= 1 && s[j] > x; j--) s[j + 1] = s[j]
    s[j + 1] = x
  }
  if (m % 2) return s[(m + 1) / 2]
  return (s[m / 2] + s[m / 2 + 1]) / 2
}
# med K ARR: the median of ARR[K, 1..n[K]].
function med(k, arr,    i, s) {
  for (i = 1; i <= n[k]; i++) s[i] = arr[k, i]
  return sortmed(n[k], s)
}
function lo(k,    i, x) {
  x = t[k, 1]
  for (i = 2; i <= n[k]; i++) if (t[k, i] < x) x = t[k, i]
  return x
}
function hi(k,    i, x) {
  x = t[k, 1]
  for (i = 2; i <= n[k]; i++) if (t[k, i] > x) x = t[k, i]
  return x
}
# quant M ARR P: the P-quantile (0..1) of the sorted ARR[1..M], by
# linear interpolation.
function quant(m, s, p,    h, f) {
  h = (m - 1) * p + 1
  f = int(h)
  if (f >= m) return s[m]
  return s[f] + (h - f) * (s[f + 1] - s[f])
}
function pct(x) { return sprintf("%.3f", x * 100) }
function pctna(x) { return x == "n/a" ? x : pct(x) }
# sumratio C R ARR: sum over programs of ARR[p, C, R] / the same for
# base; "n/a" when base's sum is 0 or a value is negative.
function sumratio(c, r, arr,    i, a, b) {
  a = 0; b = 0
  for (i = 1; i <= np; i++) {
    if (arr[progs[i], c, r] < 0 || arr[progs[i], base, r] < 0) return "n/a"
    a += arr[progs[i], c, r]; b += arr[progs[i], base, r]
  }
  return b > 0 ? a / b : "n/a"
}
# paired P C B: fills pq[1..3] with the median, q1 and q3 over rounds
# of t[P,C,r] / t[P,B,r], and dq[1..3] with the same of t[P,C,r] -
# t[P,B,r]. P "all": the delta of the sums over programs (pq is then
# not filled).
function paired(p, c, b0,    r, i, a, b, x, y) {
  for (r = 1; r <= nr; r++) {
    if (p == "all") {
      a = 0; b = 0
      for (i = 1; i <= np; i++) { a += tr[progs[i], c, r]; b += tr[progs[i], b0, r] }
      y[r] = a - b
    } else {
      x[r] = tr[p, c, r] / tr[p, b0, r]
      y[r] = tr[p, c, r] - tr[p, b0, r]
    }
  }
  if (p != "all") {
    pq[1] = sortmed(nr, x); pq[2] = quant(nr, x, 0.25); pq[3] = quant(nr, x, 0.75)
  }
  dq[1] = sortmed(nr, y); dq[2] = quant(nr, y, 0.25); dq[3] = quant(nr, y, 0.75)
}
# expof P C: the expiries of the N row(s) of P (all: summed), or n/a.
function expof(p, c,    i, e) {
  if (p != "all") return ((p, c) in nexp) ? nexp[p, c] : "n/a"
  e = 0
  for (i = 1; i <= np; i++) {
    if (!((progs[i], c) in nexp)) return "n/a"
    e += nexp[progs[i], c]
  }
  return e
}
# usper D E: D s over E expiries, in us per expiry, or n/a.
function usper(d, e) {
  if (e == "n/a" || e <= 0) return "n/a"
  return sprintf("%.1f", d * 1e6 / e)
}
# medratio C ARR: the median over rounds of sumratio, minus 1.
function medratio(c, arr,    r, m, s, x) {
  m = 0
  for (r = 1; r <= nr; r++) {
    x = sumratio(c, r, arr)
    if (x == "n/a") return "n/a"
    s[++m] = x
  }
  return sortmed(m, s) - 1
}
END {
  if (failed) exit 1
  if (rows == 0) fail("no T row")
  if (!(base in seenc)) fail("no " base " row")
  for (i = 1; i <= np; i++)
    for (j = 1; j <= ncf; j++) {
      k = progs[i] SUBSEP cfgs[j]
      if (!(k in n)) fail(cfgs[j] " has no row for " progs[i])
      for (r = 1; r <= nr; r++)
        if (!((progs[i], cfgs[j], r) in have))
          fail(progs[i] " " cfgs[j] ": no round " r)
      m[k] = med(k, t)
      if (lo(k) <= 0) fail(progs[i] " " cfgs[j] ": a run_minus_init not above 0")
      mrss[k] = med(k, rss); mcpu[k] = med(k, cpu)
      spread[k] = (hi(k) - lo(k)) / m[k]
    }
  quiet = haveload && load < 1
  walk = ("on" in seenc) && ("nok" in seenc)
  # Effect, noise and memory per config, against base.
  for (j = 1; j <= ncf; j++) {
    c = cfgs[j]
    if (c == base) continue
    gmin = ""; gmax = ""
    for (r = 1; r <= nr; r++) {
      s = 0; sr = 0
      for (i = 1; i <= np; i++) {
        s += log(tr[progs[i], c, r] / tr[progs[i], base, r])
        sr += log(rr[progs[i], c, r] / rr[progs[i], base, r])
      }
      g[r] = exp(s / np)
      gm[r] = exp(sr / np)
      if (gmin == "" || g[r] < gmin) gmin = g[r]
      if (gmax == "" || g[r] > gmax) gmax = g[r]
    }
    eff[c] = sortmed(nr, g) - 1   # this sorts g; quant below needs it
    range[c] = gmax - gmin
    noise[c] = quant(nr, g, 0.75) - quant(nr, g, 0.25)
    rssd[c] = sortmed(nr, gm) - 1
    gcd[c] = medratio(c, gr)
    colld[c] = medratio(c, cr)
    rel[c] = (nr >= minrounds && noise[c] <= limit / 100) ? "reliable" : "unreliable"
    if (eff[c] + noise[c] / 2 < limit / 100) verd[c] = "below"
    else if (eff[c] - noise[c] / 2 > limit / 100) verd[c] = "above"
    else verd[c] = "near"
    role[c] = (c == decides) ? "decides" : "info"
  }
  if (what == "rows") {
    for (i = 1; i <= np; i++)
      for (j = 1; j <= ncf; j++) {
        k = progs[i] SUBSEP cfgs[j]
        print "S", progs[i], cfgs[j], sprintf("%.3f", m[k]), sprintf("%.3f", lo(k)),
          sprintf("%.3f", hi(k)), mrss[k], sprintf("%.2f", mcpu[k]), pct(spread[k])
      }
    for (j = 1; j <= ncf; j++) {
      c = cfgs[j]
      if (c == base) continue
      print "E", c, pct(eff[c]), pct(noise[c]), rel[c], verd[c], role[c],
        pct(rssd[c]), pctna(gcd[c]), pctna(colld[c]), pct(range[c])
    }
    if (nc > 0) {
      xmin = ct[1]; xmax = ct[1]
      for (i = 2; i <= nc; i++) {
        if (ct[i] < xmin) xmin = ct[i]
        if (ct[i] > xmax) xmax = ct[i]
      }
      print "X", "ticks_ms", xmin, xmax, (xmin > 0 ? sprintf("%.2f", xmax / xmin) : "n/a")
    }
    for (i = 1; i <= np; i++)
      for (j = 1; j <= ncf; j++) {
        c = cfgs[j]
        if (c == base) continue
        paired(progs[i], c, base)
        print "Q", progs[i], c, pct(pq[1] - 1), pct(pq[2] - 1), pct(pq[3] - 1)
      }
    for (i = 0; i <= np; i++)
      for (j = 1; j <= ncf; j++) {
        c = cfgs[j]
        if (c == base) continue
        p = (i == 0) ? "all" : progs[i]
        paired(p, c, base)
        e = expof(p, c)
        print "U", p, c, sprintf("%.3f", dq[1]), sprintf("%.3f", dq[2]), sprintf("%.3f", dq[3]),
          e, usper(dq[1], e)
      }
    if (walk)
      for (i = 0; i <= np; i++) {
        p = (i == 0) ? "all" : progs[i]
        paired(p, "on", "nok")
        print "W", p, sprintf("%.3f", dq[1]), sprintf("%.3f", dq[2]), sprintf("%.3f", dq[3]),
          (p == "all" ? "n/a" : pct(pq[1] - 1)), (p == "all" ? "n/a" : pct(pq[2] - 1)),
          (p == "all" ? "n/a" : pct(pq[3] - 1))
      }
  } else if (what == "table") {
    printf "| Program |"
    for (j = 1; j <= ncf; j++) printf " %s (s) |", cfgs[j]
    printf " %s spread |\n|---|", base
    for (j = 1; j <= ncf; j++) printf "---|"
    printf "---|\n"
    for (i = 1; i <= np; i++) {
      printf "| %s |", progs[i]
      for (j = 1; j <= ncf; j++) printf " %.3f |", m[progs[i], cfgs[j]]
      printf " %s%% |\n", pct(spread[progs[i], base])
    }
    printf "\nEffect E and noise S against %s, %d rounds. `%s` decides D267;" \
      " the others are for information. RSS, GC time and collections are" \
      " reported, not judged.\n\n", base, nr, decides
    printf "S is the interquartile range of the paired per-round ratios;" \
      " Range is max - min of them (the old S).\n\n"
    printf "| Config | Role | E | S | Reliable | Verdict | RSS | GC time | Collections | Range |\n"
    printf "|---|---|---|---|---|---|---|---|---|---|\n"
    for (j = 1; j <= ncf; j++) {
      c = cfgs[j]
      if (c == base) continue
      printf "| %s | %s | %s%% | %s%% | %s | %s | %s%% | %s | %s | %s%% |\n", c, role[c],
        pct(eff[c]), pct(noise[c]), rel[c], verd[c], pct(rssd[c]),
        (gcd[c] == "n/a" ? "n/a" : pct(gcd[c]) "%"),
        (colld[c] == "n/a" ? "n/a" : pct(colld[c]) "%"), pct(range[c])
    }
    printf "\nPer program against %s: the median over rounds of the paired ratio" \
      " minus 1 (q1 to q3), the median paired delta in s (q1 to q3), the" \
      " expiries of the count run, and us per expiry (the delta over the" \
      " expiries; n/a with no count).\n\n", base
    printf "| Program | Config | Paired | Delta (s) | Expiries | us/expiry |\n"
    printf "|---|---|---|---|---|---|\n"
    for (i = 0; i <= np; i++)
      for (j = 1; j <= ncf; j++) {
        c = cfgs[j]
        if (c == base) continue
        p = (i == 0) ? "all" : progs[i]
        paired(p, c, base)
        e = expof(p, c)
        printf "| %s | %s | %s | %.3f (%.3f to %.3f) | %s | %s |\n", p, c,
          (p == "all" ? "-" : sprintf("%s%% (%s to %s)", pct(pq[1] - 1), pct(pq[2] - 1),
                                      pct(pq[3] - 1))),
          dq[1], dq[2], dq[3], e, usper(dq[1], e)
      }
    if (walk) {
      printf "\nThe -K walk: on against nok, paired in the same round: the median" \
        " delta in s (q1 to q3) and the paired ratio minus 1 (q1 to q3).\n\n"
      printf "| Program | Delta (s) | Paired |\n|---|---|---|\n"
      for (i = 0; i <= np; i++) {
        p = (i == 0) ? "all" : progs[i]
        paired(p, "on", "nok")
        printf "| %s | %.3f (%.3f to %.3f) | %s |\n", p, dq[1], dq[2], dq[3],
          (p == "all" ? "-" : sprintf("%s%% (%s to %s)", pct(pq[1] - 1), pct(pq[2] - 1),
                                      pct(pq[3] - 1)))
      }
    }
    printf "\nLoad before the rounds: %s.%s\n", (haveload ? load : "unknown"),
      (quiet ? "" : " Warning: not a quiet machine (load 1 or more, or unknown).")
  } else {
    fail("what must be rows or table")
  }
}
