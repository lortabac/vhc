# Per module times of boot-check (measure-all.sh). Input: the
# modules.tsv of each run (unit, module, bytes, lines, read ms, print
# ms, lint ms, diags, status). Per module: the median over the runs of
# each phase. Then: the median and the biggest of those over all
# modules (status ok or diag), and the row of GHC.Internal.Classes.
# P rows: phase  median_over_modules_ms  max_ms  max_module
$9 == "ok" || $9 == "diag" {
  k = $1 "/" $2
  if (!(k in seen)) { seen[k] = 1; mods[++nm] = k }
  n = ++cnt[k]
  v[k, 1, n] = $5; v[k, 2, n] = $6; v[k, 3, n] = $7
}
END {
  split("read print lint", ph, " ")
  for (p = 1; p <= 3; p++) {
    for (i = 1; i <= nm; i++) {
      k = mods[i]; n = cnt[k]
      for (j = 1; j <= n; j++) t[j] = v[k, p, j]
      m[i] = med(t, n)
      if (i == 1 || m[i] > best) { best = m[i]; bk = k }
      if (k ~ /\/GHC\.Internal\.Classes$/) cl = m[i]
    }
    printf "P\t%s\tmedian_module_ms %.2f\tmax_ms %.2f\tmax_module %s\tclasses_ms %.2f\n", ph[p], med(m, nm), best, bk, cl
  }
}
