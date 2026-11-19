# Core size: one pass over the .vcore files (core-size.sh). It writes
# the per-file rows to SCRATCH/files.tsv, and sorts them for the top 10
# with the shell. Variable scratch: the temp dir.
# Per line: bytes (length + 1, the newline), kind (the head symbol), and
# the bytes of the '(e "U" "M" "' prefixes (the line without them).
function flush(   p) {
  if (file == "") return
  printf "%s\t%s\t%d\t%d\n", unit, mod, fb, fl > (scratch "/files.tsv")
  files[unit]++
}
FNR == 1 {
  flush()
  file = FILENAME
  n = split(FILENAME, p, "/")
  unit = p[n - 1]
  mod = p[n]
  sub(/\.vcore$/, "", mod)
  fb = 0; fl = 0
  if (!(unit in uk)) { uk[unit] = 1; units[++nu] = unit }
}
{
  len = length($0) + 1
  fb += len; fl++
  if (match($0, /^\([^ )]+/)) kind = substr($0, 2, RLENGTH - 1); else kind = "?"
  ub[unit] += len; ul[unit]++
  kb[unit, kind] += len; kl[unit, kind]++
  if (!((unit, kind) in kseen)) { kseen[unit, kind] = 1; klist[unit, ++knum[unit]] = kind }
  if (!(kind in allk)) { allk[kind] = 1; alist[++na] = kind }
  akb[kind] += len; akl[kind]++
  # The prefixes: delete them from a copy and count the difference.
  t = $0
  nm = gsub(/\(e "[^"]*" "[^"]*" "/, "", t)
  if (nm > 0) {
    pb[unit] += length($0) - length(t)
    pn[unit] += nm
  }
  if (len > maxlen) {
    maxlen = len; maxu = unit; maxm = mod; maxk = kind; maxs = substr($0, 1, 120)
  }
}
END {
  flush()
  close(scratch "/files.tsv")
  # Errors per unit, from the shell.
  while ((getline line < (scratch "/errors.tsv")) > 0) {
    split(line, q, "\t"); errs[q[1]] = q[2]
  }
  for (i = 1; i <= nu; i++) {
    u = units[i]
    tb += ub[u]; tl += ul[u]; tf += files[u]; tp += pb[u]; tn += pn[u]; te += errs[u]
    printf "U\t%s\t%d\t%d\t%d\t%d\n", u, files[u], errs[u], ub[u], ul[u]
  }
  printf "U\tall\t%d\t%d\t%d\t%d\n", tf, te, tb, tl
  for (i = 1; i <= nu; i++) {
    u = units[i]
    for (j = 1; j <= knum[u]; j++) {
      k = klist[u, j]
      printf "K\t%s\t%s\t%d\t%d\t%.1f\n", u, k, kl[u, k], kb[u, k], 100 * kb[u, k] / ub[u]
    }
  }
  for (j = 1; j <= na; j++) {
    k = alist[j]
    printf "K\tall\t%s\t%d\t%d\t%.1f\n", k, akl[k], akb[k], 100 * akb[k] / tb
  }
  for (i = 1; i <= nu; i++) {
    u = units[i]
    if (ub[u] > 0) printf "N\t%s\t%d\t%d\t%.1f\n", u, pn[u], pb[u], 100 * pb[u] / ub[u]
  }
  printf "N\tall\t%d\t%d\t%.1f\n", tn, tp, 100 * tp / tb
  printf "B\t%s\t%s\t%s\t%d\t%s\n", maxu, maxm, maxk, maxlen, maxs
  # The top 10 modules, sorted by the shell, with the share of all.
  cmd = "sort -t '\t' -k3,3nr " scratch "/files.tsv | head -n 10"
  while ((cmd | getline line) > 0) {
    split(line, q, "\t")
    printf "F\t%s\t%s\t%d\t%d\t%.1f\n", q[1], q[2], q[3], q[4], 100 * q[3] / tb
  }
  close(cmd)
}
