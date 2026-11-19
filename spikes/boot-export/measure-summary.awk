# Medians for measure-all.sh. Input: its rows (tab separated).
# E: run step wall rss   X, N: run wall user sys rss
# C: run status wall user sys rss   T: run bytes lines read print lint
$1 == "E" { k = $3; ne[k]++; ew[k, ne[k]] = $4; er[k, ne[k]] = $5; if (!(k in seen)) { seen[k] = 1; ord[++no] = k } }
$1 == "X" { nx++; xw[nx] = $3; xu[nx] = $4 + $5; xr[nx] = $6 }
$1 == "N" { nn++; nw[nn] = $3; nu[nn] = $4 + $5; nr[nn] = $6 }
$1 == "C" { nc++; cw[nc] = $4; cu[nc] = $5 + $6; cr[nc] = $7 }
$1 == "T" { nt++; tb[nt] = $3; tl[nt] = $4; trd[nt] = $5; tp[nt] = $6; tli[nt] = $7 }
END {
  for (i = 1; i <= no; i++) {
    k = ord[i]; n = ne[k]
    for (j = 1; j <= n; j++) { a[j] = ew[k, j]; b[j] = er[k, j] }
    printf "ME\t%s\t%d\t%.2f\t%d\n", k, n, med(a, n), med(b, n)
  }
  if (nx > 0) printf "MX\texport\t%d\t%.2f\t%.2f\t%d\n", nx, med(xw, nx), med(xu, nx), med(xr, nx)
  if (nn > 0) printf "MX\tnoop\t%d\t%.2f\t%.2f\t%d\n", nn, med(nw, nn), med(nu, nn), med(nr, nn)
  if (nc > 0) printf "MC\tcheck\t%d\twall_s %.2f\tcpu_s %.2f\trss_kb %d\n", nc, med(cw, nc), med(cu, nc), med(cr, nc)
  if (nt > 0) {
    by = med(tb, nt); l = med(tl, nt); rd = med(trd, nt); p = med(tp, nt); li = med(tli, nt)
    printf "MT\tbytes %d\tlines %d\tread_ms %.1f\tprint_ms %.1f\tlint_ms %.1f\n", by, l, rd, p, li
    if (by > 0 && l > 0)
      printf "MT\tms_per_MB read %.2f print %.2f lint %.2f read+print %.2f all %.2f\n", \
        rd / (by / 1e6), p / (by / 1e6), li / (by / 1e6), (rd + p) / (by / 1e6), (rd + p + li) / (by / 1e6)
    if (l > 0)
      printf "MT\tms_per_1000_lines read %.2f print %.2f lint %.2f all %.2f\n", \
        rd / (l / 1000), p / (l / 1000), li / (l / 1000), (rd + p + li) / (l / 1000)
  }
}
