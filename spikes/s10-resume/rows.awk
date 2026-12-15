# Spike S10: the B rows of bench.ss to stats, the effect and the
# verdict (the S4 rule, spikes/s4-timer/rows.awk).
# Use: LC_ALL=C awk -v what=WHAT -f rows.awk bench.tsv
#   what=rows   S and E rows (TSV)
#   what=table  the README table (Markdown)
# Input: B shape config round ns (ns per force). Configs: before-1,
# before-2, after-1, after-2, reread-1, reread-2, fallback-1, on,
# claim.
# Per shape and round i: b_i = geomean of before-1 and before-2, a_i
# the same for after, r_i for reread, f_i = fallback-1, on_i, ctrl_i =
# before-2 / before-1.
# Output rows:
#   S shape config median min max   (ns per force over the rounds)
#   E shape what effect_% noise_% reliable verdict role delta_ns
#     what: ctrl (before-2/before-1), after (a/b), reread (r/b),
#     fallback (f/b), after-on (a/on), reread-on (r/on).
#     effect E = median over rounds of the ratio, minus 1. noise S =
#     its interquartile range. delta_ns = median of (x_i - b_i), or of
#     (x_i - on_i) for *-on.
#     margin = |E_ctrl| + S_ctrl/2 (two copies of the same code). verdict:
#     above if E - S/2 > margin, below if E + S/2 < margin, else near;
#     "-" for ctrl. reliable: 5 rounds or more and S <= 2%. role: after
#     decides (plan §B7); the others are for information.
# Exit 1: no B row, a missing config or round, a time not above 0.
BEGIN { FS = "\t"; OFS = "\t"; minrounds = 5; limit = 2
  ncf = split("before-1 before-2 after-1 after-2 reread-1 reread-2 fallback-1 on claim", cfgs, " ")
  nw = split("ctrl after reread fallback after-on reread-on", whats, " ")
}
$1 != "B" { next }
{
  if (NF != 5) bad("B row with " NF " fields")
  s = $2; c = $3; r = $4 + 0
  if ($5 + 0 <= 0) bad("a time not above 0")
  if (!(s in seens)) { seens[s] = 1; shapes[++ns] = s }
  if (r > nr) nr = r
  t[s, c, r] = $5 + 0; have[s, c, r] = 1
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
# x and the base of what in shape s, round r.
function xof(s, w, r) {
  if (w == "ctrl") return t[s, "before-2", r]
  if (w == "after" || w == "after-on") return sqrt(t[s, "after-1", r] * t[s, "after-2", r])
  if (w == "reread" || w == "reread-on") return sqrt(t[s, "reread-1", r] * t[s, "reread-2", r])
  if (w == "fallback") return t[s, "fallback-1", r]
}
function baseof(s, w, r) {
  if (w == "ctrl") return t[s, "before-1", r]
  if (w ~ /-on$/) return t[s, "on", r]
  return sqrt(t[s, "before-1", r] * t[s, "before-2", r])
}
END {
  if (failed) exit 1
  if (rows == 0) fail("no B row")
  for (i = 1; i <= ns; i++)
    for (j = 1; j <= ncf; j++)
      for (r = 1; r <= nr; r++)
        if (!((shapes[i], cfgs[j], r) in have))
          fail(shapes[i] " " cfgs[j] ": no round " r)
  for (i = 1; i <= ns; i++) {
    s = shapes[i]
    for (j = 1; j <= ncf; j++) {
      c = cfgs[j]
      for (r = 1; r <= nr; r++) a[r] = t[s, c, r]
      m = med(nr, a)
      smed[s, c] = m; smin[s, c] = a[1]; smax[s, c] = a[nr]
    }
    for (k = 1; k <= nw; k++) {
      w = whats[k]
      for (r = 1; r <= nr; r++) {
        x = xof(s, w, r); b = baseof(s, w, r)
        g[r] = x / b; d[r] = x - b
      }
      e = med(nr, g) - 1
      noise = quant(nr, g, 0.75) - quant(nr, g, 0.25)
      eff[s, w] = e; nz[s, w] = noise; dl[s, w] = med(nr, d)
      rel[s, w] = (nr >= minrounds && noise <= limit / 100) ? "reliable" : "unreliable"
    }
    margin = (eff[s, "ctrl"] < 0 ? -eff[s, "ctrl"] : eff[s, "ctrl"]) + nz[s, "ctrl"] / 2
    for (k = 1; k <= nw; k++) {
      w = whats[k]
      if (w == "ctrl") { verd[s, w] = "-"; continue }
      if (eff[s, w] - nz[s, w] / 2 > margin) verd[s, w] = "above"
      else if (eff[s, w] + nz[s, w] / 2 < margin) verd[s, w] = "below"
      else verd[s, w] = "near"
    }
  }
  if (what == "rows") {
    for (i = 1; i <= ns; i++)
      for (j = 1; j <= ncf; j++)
        print "S", shapes[i], cfgs[j], sprintf("%.3f", smed[shapes[i], cfgs[j]]),
          sprintf("%.3f", smin[shapes[i], cfgs[j]]), sprintf("%.3f", smax[shapes[i], cfgs[j]])
    for (i = 1; i <= ns; i++)
      for (k = 1; k <= nw; k++) {
        s = shapes[i]; w = whats[k]
        print "E", s, w, pct(eff[s, w]), pct(nz[s, w]), rel[s, w], verd[s, w],
          (w == "after" ? "decides" : "info"), sprintf("%.3f", dl[s, w])
      }
  } else if (what == "table") {
    printf "ns per force, median over %d rounds (min to max).\n\n", nr
    printf "| Config |"
    for (i = 1; i <= ns; i++) printf " shape %s |", shapes[i]
    printf "\n|---|"
    for (i = 1; i <= ns; i++) printf "---|"
    printf "\n"
    for (j = 1; j <= ncf; j++) {
      printf "| %s |", cfgs[j]
      for (i = 1; i <= ns; i++)
        printf " %.2f (%.2f to %.2f) |", smed[shapes[i], cfgs[j]], smin[shapes[i], cfgs[j]],
          smax[shapes[i], cfgs[j]]
      printf "\n"
    }
    printf "\nE (median paired ratio - 1), S (its IQR), against before (the *-on rows: against chez-pin's force-on). `after` decides.\n\n"
    printf "| Shape | What | E | S | Delta ns | Reliable | Verdict |\n|---|---|---|---|---|---|---|\n"
    for (i = 1; i <= ns; i++)
      for (k = 1; k <= nw; k++) {
        s = shapes[i]; w = whats[k]
        printf "| %s | %s | %s%% | %s%% | %.2f | %s | %s |\n", s, w, pct(eff[s, w]),
          pct(nz[s, w]), dl[s, w], rel[s, w], verd[s, w]
      }
  } else {
    fail("what must be rows or table")
  }
}
