# Medians and ratios for run.sh. Input: the R rows (tab separated).
$1 == "R" {
  k = $2 SUBSEP $3
  if (!(k in cnt)) { order[++no] = k }
  q = ++cnt[k]
  wall[k, q] = $5; cpu[k, q] = $8; rss[k, q] = $9
}
END {
  for (i = 1; i <= no; i++) {
    k = order[i]; n = cnt[k]
    for (j = 1; j <= n; j++) { w[j] = wall[k, j]; c[j] = cpu[k, j]; s[j] = rss[k, j] }
    mw[k] = med(w, n); mc[k] = med(c, n); ms = med(s, n)
    split(k, p, SUBSEP)
    printf "M\t%s\t%s\t%d\t%.2f\t%.2f\t%d\n", p[1], p[2], n, mw[k], mc[k], ms
    names[p[1]] = 1
  }
  for (nm in names) {
    a = nm SUBSEP "with"; b = nm SUBSEP "without"
    if ((a in mw) && (b in mw) && mw[b] > 0 && mc[b] > 0)
      printf "D\t%s\t%.3f\t%.3f\n", nm, mw[a] / mw[b], mc[a] / mc[b]
  }
}
