# The medians of bench-suite.sh's B and R rows, tab separated.
# Use: awk -v kind=B -f bench-stats.awk -f bench-rows.awk SAMPLES
# kind=B: lines "wall user sys rss", one per build. Prints
#   compile_s compile_cpu_s compile_rss_kb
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
  } else {
    i[n] = $2 + 0
    m[n] = $3 + 0
    d[n] = w[n] - (i[n] < 0.5 ? i[n] : 0.5)
    if (d[n] < 0) d[n] = 0
  }
}
END {
  if (kind == "B")
    printf "%.3f\t%.3f\t%.0f\n", med(w, n), med(c, n), med(m, n)
  else
    printf "%.3f\t%.3f\t%.3f\t%.0f\n", med(w, n), med(i, n), med(d, n), med(m, n)
}
