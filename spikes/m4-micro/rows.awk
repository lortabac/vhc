# Spike m4-micro: the rows of bench.ss, export.ss and bare.ss to
# stats, effects, the Q rows and the table. From
# spikes/s11-callbacks/rows.awk (sortn, med, quant, qset's way), this
# spike's groups.
# Use: LC_ALL=C awk -v what=WHAT [-v tpm=TICKS_PER_MS] -f rows.awk OUT...
#   what=rows   S, E, Q and M rows (TSV)
#   what=table  the README table (Markdown)
#   tpm         ticks per ms for pct-at-rate (default 250000)
# Input: the outputs of one variant's processes, no variant column:
#   B group config shape round ns_per_op bytes_per_op gcs
#   T group config shape round ticks expiries ops
#   C export what round value unit
#   M what value unit
# A group is checked only if it has a B (or C) row (run.sh checks that
# every selected group has). The jobs of a process ran round by
# round, so their rounds pair up. Not paired: bare against event.
# Output rows:
#   S group config shape median min max
#   E group config shape base effect_% iqr_% delta_ns verdict
#     effect = median over rounds of x_r / base_r, minus 1; iqr: of
#     that ratio; delta_ns = median of x_r - base_r. verdict, where
#     the group has a control (force: master-2, ffi: unsafe-2):
#     margin = |E_ctrl| + iqr_ctrl/2; above if E - iqr/2 > margin,
#     below if E + iqr/2 < -margin, else near. Else "-".
#   Q name delta q1 q3 lo hi ratio how verdict
#     delta: the median of the per-round values (paired, abs) or the
#     difference of the medians (medians). lo, hi: the order-statistic
#     CI of that median, ranks l and m + 1 - l of the m sorted values,
#     l the largest with coverage >= 95% (M ci-coverage:GROUP gives
#     it). See README.md, "Rows", for each name.
#   M bytes:group:config:shape median bytes/op
#   M ci-coverage:group percent %  (and the ranks)
# Exit 1: no row, a missing config or round, a time not above 0, a
# bad T row (an armed call run not 1000 ticks per call within 1%, or
# an armed loop run with no ticks).
BEGIN {
  FS = "\t"; OFS = "\t"
  if (tpm == "") tpm = 250000
  want["force"] = "master-1:A master-2:A on:A claim:A " \
                  "master-1:B master-2:B whnf:B on:B claim:B"
  want["ffi"] = "unsafe-1:- unsafe-2:- safe:- plain+hooks:- cs+hooks:- abs-unsafe:- " \
                "abs-old:- abs-vhc:- dyn:- dyn-unsafe:-"
  want["callback"] = "incall:-"
  want["mask"] = "shipped:mask shipped:bracket shipped:same shipped:handler shipped:base"
  want["event"] = "armed:call none:call armed:loop none:loop expiry:loop " \
                  "armed:alloc none:alloc"
  want["bare"] = "armed:call none:call armed:loop none:loop armed:alloc none:alloc"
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
$1 == "B" {
  if (NF != 8) bad("B row with " NF " fields")
  k = $2 ":" $3 ":" $4; r = $5 + 0
  if (r < 1) bad("bad round " $5)
  if ($6 + 0 <= 0) bad("a time not above 0")
  t[k, r] = $6 + 0; by[k, r] = $7 + 0; have[k, r] = 1
  if (!(k in keyseen)) { keyseen[k] = 1; keys[++nkeys] = k }
  present[$2] = 1
  if (r > nr[$2]) nr[$2] = r
  rows++
  next
}
$1 == "T" {
  if (NF != 8) bad("T row with " NF " fields")
  k = $2 ":" $3 ":" $4; r = $5 + 0
  tk[k, r] = $6 + 0; ex[k, r] = $7 + 0; ops[k, r] = $8 + 0; thave[k, r] = 1
  next
}
$1 == "C" {
  if (NF != 6) bad("C row with " NF " fields")
  r = $4 + 0
  if (r < 1) bad("bad round " $4)
  if ($5 + 0 <= 0) bad("a C value not above 0")
  cv[$3, r] = $5 + 0; chave[$3, r] = 1; cunit[$3] = $6
  present["export"] = 1
  if (r > ncr) ncr = r
  rows++
  next
}
$1 == "M" {
  if (NF != 4) bad("M row with " NF " fields")
  mv[$2] = $3 + 0; mhave[$2] = 1
  next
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
# The CI rank l for m values: the largest l with 1 - 2 P(X <= l - 1)
# >= 0.95, X ~ Bin(m, 1/2); 1 if none. Sets cicov (its coverage, %).
function ci_rank(m,    l, j, c, cum, best) {
  cum = 0; c = 1; best = 1
  for (j = 0; j < m; j++) c /= 2
  cicov = (1 - 2 * c) * 100
  for (l = 1; l <= (m + 1) / 2; l++) {
    # cum = P(X <= l - 1); c = P(X = l - 1).
    cum += c
    if (1 - 2 * cum >= 0.95) { best = l; cicov = (1 - 2 * cum) * 100 }
    c = c * (m - (l - 1)) / l
  }
  if (best > (m + 1) / 2) best = int((m + 1) / 2)
  return best
}
function grp(k,    p) { split(k, p, ":"); return p[1] }
# The time of key k in round r. ffi:unsafe:- is the geomean of the
# two unsafe configs.
function tof(k, r) {
  if (k == "ffi:unsafe:-") return sqrt(t["ffi:unsafe-1:-", r] * t["ffi:unsafe-2:-", r])
  return t[k, r]
}
function kmed(k,    r, a, g) {
  g = grp(k)
  for (r = 1; r <= nr[g]; r++) a[r] = tof(k, r)
  return med(nr[g], a)
}
# Sets qm, q1, q3, lo, hi from vals[1..m].
function stats(m, vals,    l) {
  qm = med(m, vals); q1 = quant(m, vals, 0.25); q3 = quant(m, vals, 0.75)
  l = ci_rank(m); lo = vals[l]; hi = vals[m + 1 - l]
}
function f4(x) { return sprintf("%.4f", x) }
# One Q row, kept in order.
function q(name, delta, a1, a3, l, h, ratio, how, verdict) {
  qn[++nq] = name; qd[name] = delta; qa[name] = a1; qb[name] = a3
  ql[name] = l; qh_[name] = h; qr[name] = ratio; qh[name] = how; qv[name] = verdict
}
# A Q row from the last stats.
function qstats(name, ratio, how, verdict) {
  q(name, f4(qm), f4(q1), f4(q3), f4(lo), f4(hi), ratio, how, verdict)
}
# Paired x - y (keys of one process): stats, and pr (the median
# ratio).
# The rounds pair up as ABBA's two orders: the mean of rounds 2k-1
# and 2k cancels the order bias, so the median and CI are over those
# pair means (an odd last round stands alone). Sets pm and returns
# their count.
function pairs(m, vals,    k, n) {
  n = 0
  for (k = 1; k + 1 <= m; k += 2) pm[++n] = (vals[k] + vals[k + 1]) / 2
  if (m % 2) pm[++n] = vals[m]
  return n
}
# stats over the pair means of vals[1..m].
function pstats(m, vals,    n) {
  n = pairs(m, vals)
  stats(n, pm)
}
function paired(x, y,    g, r, d, rr, n) {
  g = grp(x)
  for (r = 1; r <= nr[g]; r++) {
    d[r] = tof(x, r) - tof(y, r); rr[r] = tof(x, r) / tof(y, r)
  }
  n = pairs(nr[g], rr)
  pr = med(n, pm)
  pstats(nr[g], d)
}
function qpaired(name, x, y, verdict) {
  paired(x, y)
  qstats(name, "-", "paired", verdict)
}
# One config's own rounds: stats.
function own(k,    g, r, a) {
  g = grp(k)
  for (r = 1; r <= nr[g]; r++) a[r] = tof(k, r)
  stats(nr[g], a)
}
# The ns per event of group g (event or bare), shape s, per round:
# stats. call: one event per op. loop, alloc: ticks/1000 events.
function per_event(g, s,    r, a, n, x) {
  a = g ":armed:" s; n = g ":none:" s
  for (r = 1; r <= nr[g]; r++) {
    if (s == "call") x[r] = t[a, r] - t[n, r]
    else x[r] = (t[a, r] - t[n, r]) * ops[a, r] * 1000 / tk[a, r]
  }
  pstats(nr[g], x)
}
function pct(ns) { return ns * tpm / 1e7 }
# The E row of key x against base b.
function erow(x, b,    g, r, rr, d, e, iq) {
  g = grp(x)
  for (r = 1; r <= nr[g]; r++) {
    rr[r] = tof(x, r) / tof(b, r); d[r] = tof(x, r) - tof(b, r)
  }
  e = med(nr[g], rr) - 1
  iq = quant(nr[g], rr, 0.75) - quant(nr[g], rr, 0.25)
  ne++; ex_[ne] = x; eb[ne] = b; ee[ne] = e; ei[ne] = iq; ed[ne] = med(nr[g], d)
  eidx[x] = ne
}
function split_key(k, p) { return split(k, p, ":") }
END {
  if (failed) exit 1
  if (rows == 0) fail("no B or C row")
  # Every config and round of each present group.
  for (g in present) {
    if (g == "export") continue
    if (!(g in want)) fail("unknown group " g)
    m = split(want[g], ws, " ")
    for (i = 1; i <= m; i++) {
      k = g ":" ws[i]
      for (r = 1; r <= nr[g]; r++) if (!((k, r) in have)) fail(k ": no round " r)
    }
  }
  if ("export" in present) {
    for (r = 1; r <= ncr; r++) {
      if (!(("cold", r) in chave) || !(("new-sig", r) in chave) ||
          !(("cached", r) in chave))
        fail("export: no round " r)
    }
  }
  if ("callback" in present)
    if (!("retained-10^4" in mhave) || !("retained-10^5" in mhave))
      fail("callback: no M rows")
  # The T rows: an armed call run takes 1000 ticks per call (Chez's
  # restart-timer), within 1%; an armed loop run takes some.
  for (g in present) {
    if (g != "event" && g != "bare") continue
    split("call loop alloc", shs, " ")
    for (si = 1; si <= 3; si++) {
      s = shs[si]; ka = g ":armed:" s
      for (r = 1; r <= nr[g]; r++) {
        if (!((ka, r) in thave)) fail(ka ": no T row, round " r)
        if (s == "call") {
          tpc = tk[ka, r] / ops[ka, r]
          if (tpc < 990 || tpc > 1010) fail(ka ": " tpc " ticks per call, round " r)
        } else if (tk[ka, r] <= 0) fail(ka ": ticks not above 0, round " r)
        if (g == "event" && s == "loop" && !(("event:expiry:loop", r) in thave))
          fail("event:expiry:loop: no T row, round " r)
      }
    }
  }

  # E rows.
  ne = 0
  if ("force" in present) {
    for (si = 1; si <= 2; si++) {
      s = (si == 1 ? "A" : "B")
      erow("force:master-2:" s, "force:master-1:" s)
      if (s == "B") erow("force:whnf:B", "force:master-1:B")
      erow("force:on:" s, "force:master-1:" s)
      erow("force:claim:" s, "force:master-1:" s)
    }
  }
  if ("ffi" in present) {
    erow("ffi:unsafe-2:-", "ffi:unsafe-1:-")
    erow("ffi:safe:-", "ffi:unsafe:-")
    erow("ffi:plain+hooks:-", "ffi:unsafe:-")
    erow("ffi:cs+hooks:-", "ffi:unsafe:-")
    erow("ffi:abs-old:-", "ffi:abs-unsafe:-")
    erow("ffi:abs-vhc:-", "ffi:abs-unsafe:-")
    erow("ffi:dyn:-", "ffi:dyn-unsafe:-")
  }
  if ("mask" in present) {
    erow("mask:shipped:mask", "mask:shipped:base")
    erow("mask:shipped:bracket", "mask:shipped:base")
    erow("mask:shipped:same", "mask:shipped:base")
    erow("mask:shipped:handler", "mask:shipped:base")
  }
  for (gi = 1; gi <= 2; gi++) {
    g = (gi == 1 ? "event" : "bare")
    if (!(g in present)) continue
    split("call loop alloc", shs, " ")
    for (si = 1; si <= 3; si++) {
      s = shs[si]
      erow(g ":armed:" s, g ":none:" s)
      if (g == "event" && s == "loop") erow("event:expiry:loop", "event:armed:loop")
    }
  }
  # Verdicts against the control (ffi's dyn has its own process: none).
  for (j = 1; j <= ne; j++) {
    x = ex_[j]; g = grp(x); ev[j] = "-"
    if (g == "force") { split_key(x, p); c = "force:master-2:" p[3] }
    else if (g == "ffi" && x != "ffi:dyn:-") c = "ffi:unsafe-2:-"
    else continue
    if (x == c) continue
    cj = eidx[c]
    margin = (ee[cj] < 0 ? -ee[cj] : ee[cj]) + ei[cj] / 2
    if (ee[j] - ei[j] / 2 > margin) ev[j] = "above"
    else if (ee[j] + ei[j] / 2 < -margin) ev[j] = "below"
    else ev[j] = "near"
  }

  # Q rows.
  nq = 0
  if ("force" in present) {
    # Q4 (coordinator's call, round 2): over if the CI lo of master-1 -
    # on is over 0.4 ns plus the control's (master-2 - master-1)
    # max(|lo|, |hi|), in a shape.
    for (si = 1; si <= 2; si++) {
      s = (si == 1 ? "A" : "B")
      paired("force:master-2:" s, "force:master-1:" s)
      cm[s] = (lo < 0 ? -lo : lo)
      if ((hi < 0 ? -hi : hi) > cm[s]) cm[s] = (hi < 0 ? -hi : hi)
      qstats("ctrl-force-" s, "-", "paired", "-")
    }
    best = ""
    for (si = 1; si <= 2; si++) {
      s = (si == 1 ? "A" : "B")
      paired("force:master-1:" s, "force:on:" s)
      v = (lo > 0.4 + cm[s] ? "over" : "within")
      qstats("q4-" s, f4(pr), "paired:ctrl=" f4(cm[s]), v)
      if (best == "" || lo - cm[s] > bmargin) {
        best = s; bmargin = lo - cm[s]
        bqm = qm; bq1 = q1; bq3 = q3; blo = lo; bhi = hi; bpr = pr
      }
      if (v == "over") q4over = 1
    }
    q("q4", f4(bqm), f4(bq1), f4(bq3), f4(blo), f4(bhi), f4(bpr), "paired:" best,
      (q4over ? "over" : "within"))
    qpaired("whnf-B", "force:whnf:B", "force:master-1:B", "-")
    qpaired("on-claim-A", "force:on:A", "force:claim:A", "-")
    qpaired("on-claim-B", "force:on:B", "force:claim:B", "-")
    for (si = 1; si <= 2; si++) {
      s = (si == 1 ? "A" : "B")
      own("force:master-1:" s)
      qstats("abs-" s, f4(qm / 7.8), "abs", (qm > 7.8 ? "above" : "within"))
    }
  }
  if ("ffi" in present) {
    qpaired("hooks", "ffi:safe:-", "ffi:unsafe:-", "-")
    paired("ffi:plain+hooks:-", "ffi:safe:-")
    qstats("copy", "-", "paired", ((qm > 2 || qm < -2) ? "differs" : "same"))
    qpaired("collect-safe", "ffi:cs+hooks:-", "ffi:plain+hooks:-", "-")
    # q2: (safe - unsafe) + (cs+hooks - plain+hooks) per round, so the
    # copy's bias cancels. Ratio: (unsafe + that) / unsafe.
    for (r = 1; r <= nr["ffi"]; r++) {
      u = tof("ffi:unsafe:-", r)
      dd[r] = tof("ffi:safe:-", r) - u
      dd[r] += tof("ffi:cs+hooks:-", r) - tof("ffi:plain+hooks:-", r)
      rq[r] = (u + dd[r]) / u
    }
    q2r = med(pairs(nr["ffi"], rq), pm)
    pstats(nr["ffi"], dd)
    qstats("q2", f4(q2r), "paired", ((qm < 10 && q2r < 2) ? "under" : "over"))
    qpaired("vhc-old", "ffi:abs-vhc:-", "ffi:abs-old:-", "-")
    paired("ffi:dyn:-", "ffi:dyn-unsafe:-")
    qstats("dyn", f4(pr), "paired", "-")
  }
  if ("callback" in present) {
    own("callback:incall:-")
    qstats("callback", f4(qm / 1280), "abs", "-")
    d = mv["retained-10^5"] - mv["retained-10^4"]
    q("leak", d, "-", "-", "-", "-", "-", "bytes", (d > 65536 ? "leak" : "ok"))
  }
  if ("export" in present) {
    for (r = 1; r <= ncr; r++) cold[r] = cv["cold", r]
    stats(ncr, cold)
    qstats("q5", f4(qm / 1), "abs", (qm > 1 ? "over" : "under"))
    cicov_of["export"] = cicov
  }
  if ("mask" in present) {
    split("mask bracket same handler", ms, " ")
    for (i = 1; i <= 4; i++)
      qpaired("mask-" ms[i], "mask:shipped:" ms[i], "mask:shipped:base", "info")
  }
  if ("event" in present) {
    split("call loop alloc", shs, " ")
    for (si = 1; si <= 3; si++) {
      s = shs[si]
      per_event("event", s)
      evm[s] = qm; evlo[s] = lo; evhi[s] = hi
      qstats("ns-per-event-" s, "-", "paired", "-")
      q("pct-at-rate-" s, f4(pct(qm)), f4(pct(q1)), f4(pct(q3)), f4(pct(lo)), f4(pct(hi)),
        "-", "tpm=" tpm, "-")
    }
    # The bound for D267: the larger hi of call and loop. Natural ticks
    # (the loop) cost more per event than explicit $event calls, in
    # plain Chez too. lo and hi here: the two his (call, loop), in %.
    # Verdict differs when the loop CI leaves out the call median.
    bound = (evhi["loop"] > evhi["call"] ? evhi["loop"] : evhi["call"])
    q("event-bound", f4(pct(bound)), "-", "-", f4(pct(evhi["call"])),
      f4(pct(evhi["loop"])), "-", "max-hi", ((evm["call"] < evlo["loop"] || evm["call"] > evhi["loop"]) ?
                 "differs" : "agrees"))
    # us per expiry: (t_expiry - t_armed) * ops / expiries, per round,
    # averaged per pair of rounds; only pairs with an expiry in both.
    kx = "event:expiry:loop"; ka = "event:armed:loop"; nu = 0
    for (r = 1; r + 1 <= nr["event"]; r += 2)
      if (ex[kx, r] > 0 && ex[kx, r + 1] > 0)
        u2[++nu] = ((t[kx, r] - t[ka, r]) * ops[ka, r] / ex[kx, r] \
                    + (t[kx, r + 1] - t[ka, r + 1]) * ops[ka, r + 1] / ex[kx, r + 1]) / 2000
    if (nu > 0) {
      stats(nu, u2)
      qstats("us-per-expiry", "-", "paired:" nu, "-")
    } else q("us-per-expiry", "-", "-", "-", "-", "-", "-", "paired:0", "no expiry")
  }
  if ("bare" in present) {
    split("call loop alloc", shs, " ")
    for (si = 1; si <= 3; si++) {
      s = shs[si]
      per_event("bare", s)
      qstats("bare-ns-per-event-" s, "-", "paired", "-")
      if ("event" in present)
        q("runtime-vs-bare-" s, f4(evm[s] - qm), "-", "-", "-", "-", "-", "medians", "-")
    }
  }

  if (what == "rows") {
    for (i = 1; i <= nkeys; i++) {
      k = keys[i]; split_key(k, p); g = p[1]
      for (r = 1; r <= nr[g]; r++) { a[r] = t[k, r]; b[r] = by[k, r] }
      mm = med(nr[g], a)
      print "S", p[1], p[2], p[3], sprintf("%.3f", mm), sprintf("%.3f", a[1]),
        sprintf("%.3f", a[nr[g]])
      kb[k] = med(nr[g], b)
    }
    if ("export" in present) {
      split("cold new-sig cached", cs, " ")
      for (i = 1; i <= 3; i++) {
        for (r = 1; r <= ncr; r++) a[r] = cv[cs[i], r]
        mm = med(ncr, a)
        print "S", "export", cs[i], "-", sprintf("%.3f", mm), sprintf("%.3f", a[1]),
          sprintf("%.3f", a[ncr])
      }
    }
    for (j = 1; j <= ne; j++) {
      split_key(ex_[j], p); split_key(eb[j], pb)
      print "E", p[1], p[2], p[3], pb[2] (pb[3] == "-" ? "" : ":" pb[3]),
        sprintf("%.3f", ee[j] * 100), sprintf("%.3f", ei[j] * 100),
        sprintf("%.3f", ed[j]), ev[j]
    }
    for (j = 1; j <= nq; j++) {
      x = qn[j]
      print "Q", x, qd[x], qa[x], qb[x], ql[x], qh_[x], qr[x], qh[x], qv[x]
    }
    for (i = 1; i <= nkeys; i++)
      print "M", "bytes:" keys[i], sprintf("%.3f", kb[keys[i]]), "bytes/op"
    for (g in nr) {
      l = ci_rank(nr[g])
      print "M", "ci-coverage:" g, sprintf("%.1f", cicov),
        "% (ranks " l " and " nr[g] + 1 - l ")"
    }
    if ("export" in present) {
      l = ci_rank(ncr)
      print "M", "ci-coverage:export", sprintf("%.1f", cicov),
        "% (ranks " l " and " ncr + 1 - l ")"
    }
  } else if (what == "table") {
    printf "ns per op, median over the rounds (min to max); bytes per op, median.\n"
    printf "E: x / base - 1, iqr: of that ratio, Delta: median of x - base (paired).\n\n"
    printf "| Group | Config | Shape | ns | Bytes | Base | E | IQR | Delta ns |"
    printf " Verdict |\n"
    printf "|---|---|---|---|---|---|---|---|---|---|\n"
    for (i = 1; i <= nkeys; i++) {
      k = keys[i]; split_key(k, p); g = p[1]
      for (r = 1; r <= nr[g]; r++) { a[r] = t[k, r]; b[r] = by[k, r] }
      mm = med(nr[g], a); bm = med(nr[g], b)
      printf "| %s | %s | %s | %.3f (%.3f to %.3f) | %.1f |", p[1], p[2], p[3], mm, a[1],
        a[nr[g]], bm
      if (k in eidx) {
        j = eidx[k]; split_key(eb[j], pb)
        printf " %s | %.2f%% | %.2f%% | %.3f | %s |\n",
          pb[2] (pb[3] == "-" ? "" : ":" pb[3]), ee[j] * 100, ei[j] * 100, ed[j], ev[j]
      } else printf " - | - | - | - | - |\n"
    }
    if ("export" in present) {
      printf "\n| Export | Median | Min | Max | Unit |\n|---|---|---|---|---|\n"
      split("cold new-sig cached", cs, " ")
      for (i = 1; i <= 3; i++) {
        for (r = 1; r <= ncr; r++) a[r] = cv[cs[i], r]
        mm = med(ncr, a)
        printf "| %s | %.3f | %.3f | %.3f | %s |\n", cs[i], mm, a[1], a[ncr], cunit[cs[i]]
      }
    }
    printf "\n| Q | Delta | q1 | q3 | CI lo | CI hi | Ratio | How | Verdict |\n"
    printf "|---|---|---|---|---|---|---|---|---|\n"
    for (j = 1; j <= nq; j++) {
      x = qn[j]
      printf "| %s | %s | %s | %s | %s | %s | %s | %s | %s |\n", x, qd[x], qa[x], qb[x],
        ql[x], qh_[x], qr[x], qh[x], qv[x]
    }
  } else {
    fail("what must be rows or table")
  }
}
