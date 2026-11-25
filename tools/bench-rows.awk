# The medians of bench-suite.sh's B and R rows, tab separated.
# Use: awk -v kind=B -f bench-stats.awk -f bench-rows.awk SAMPLES
# kind=B: lines "wall user sys rss noop plan jn hc cabal probe", one per
# build. Prints
#   compile_s compile_cpu_s compile_rss_kb noop_s plan_s compile_jn_s
#   hc_s cabal_s probe_s
# noop, plan and jn are wall times, or - (not measured). hc, cabal and
# probe are the round's values (D190), or -. Each median is over the
# rounds' values: cabal_s is not compile_s - hc_s. If one sample is -,
# the median is -.
# kind=R: lines "wall init rss", one per counted run. Prints
#   run_s init_s run_minus_init_s rss_kb
# run_minus_init_s is per run: wall minus INIT, at most 0.5 s taken
# off (spec §1.1), never below 0. Then the median. The + 0 is for
# safety: it makes every value a number (gawk does that anyway).
NF == 0 { next }
{
  n++
  w[n] = $1 + 0
  if (kind == "B") {
    c[n] = $2 + $3
    m[n] = $4 + 0
    opt(1, $5)
    opt(2, $6)
    opt(3, $7)
    opt(4, $8)
    opt(5, $9)
    opt(6, $10)
  } else {
    i[n] = $2 + 0
    m[n] = $3 + 0
    d[n] = w[n] - (i[n] < 0.5 ? i[n] : 0.5)
    if (d[n] < 0) d[n] = 0
  }
}
# opt J V: sample n of the J-th optional column; V "-" marks it unmeasured.
function opt(j, v) {
  if (v == "-" || v == "") dash[j] = 1
  else o[j, n] = v + 0
}
# omed J: the median of the J-th optional column, or "-".
function omed(j,    a, k) {
  if (dash[j]) return "-"
  for (k = 1; k <= n; k++) a[k] = o[j, k]
  return sprintf("%.3f", med(a, n))
}
END {
  if (kind == "B")
    printf "%.3f\t%.3f\t%.0f\t%s\t%s\t%s\t%s\t%s\t%s\n", med(w, n), med(c, n), med(m, n),
      omed(1), omed(2), omed(3), omed(4), omed(5), omed(6)
  else
    printf "%.3f\t%.3f\t%.3f\t%.0f\n", med(w, n), med(i, n), med(d, n), med(m, n)
}
