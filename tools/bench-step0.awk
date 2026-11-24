# step0's phase table (bench/README.md, "Step 0").
# Use: awk -v table=tools/bench-phases.tsv [-v tsv=OUT] -f bench-stats.awk
#        -f bench-step0.awk GROUP.tsv...
# Reads step0's I, TB, TL and TT rows. Each TL label and TT role gets
# its phase from the table. Prints Markdown per group; with tsv, writes
# the I rows and the PB, PP, PT, PU, PM, PL and PN rows there.
# Rows are tab separated, with a fixed field count: I 5, TB 8, TL 9,
# TT 9. Anything else is a bad row (so an I value can't hold a tab).
# Any error (a bad table line, a bad row, an unknown label or role, a
# silent label) is a message on stderr, and exit 1 with nothing printed.
# Uncovered = TB CPU (user+sys) - top-level labels - TT CPU, per round.
# Each cell is the median over the rounds. In: TL in ms, TB and TT in
# s. Out: s with 3 decimals, % with 1. A % of a 0 CPU is "-".
# Run with LC_ALL=C.UTF-8 (numbers use a dot).
BEGIN {
  FS = "\t"
  nph = split("Parse|Rename+typecheck|Desugar|Simplifier|Other Core passes|" \
              "Code generation|Link|Other (driver)", PH, "|")
  for (j = 1; j <= nph; j++) isph[PH[j]] = 1
  PH[nph + 1] = "Uncovered"
  if (table == "") { print "bench-step0: no table (-v table=...)" > "/dev/stderr"; err = 1 }
  else load()
  # A bad table: no rows read, so only its errors show.
  if (err) exit 1
}

function tbad(n, msg) {
  printf "bench-step0: %s:%d: %s\n", table, n, msg > "/dev/stderr"
  err = 1
}

# load: reads the table. kind[n], tph[n] and tnest[n] per line n;
# ex[label], sil[label], rl[role] give n; pre[1..npre] the prefixes.
function load(    line, st, n, f, nf, k, hdr) {
  while ((st = (getline line < table)) > 0) {
    n++
    if (line ~ /^#/ || line == "") continue
    if (!hdr) {
      hdr = 1
      if (line != "match\tlabel\tphase\tnested\tsource")
        tbad(n, "bad header, want: match label phase nested source")
      continue
    }
    nf = split(line, f, "\t")
    if (nf != 5) { tbad(n, "want 5 fields, got " nf); continue }
    if (f[1] !~ /^(exact|prefix|role|silent)$/) { tbad(n, "bad match \"" f[1] "\""); continue }
    if (f[2] == "") { tbad(n, "empty label"); continue }
    if (f[1] == "silent") {
      if (f[3] != "-" || f[4] != "-") { tbad(n, "a silent label has phase and nested -"); continue }
    } else if (!(f[3] in isph)) { tbad(n, "bad phase \"" f[3] "\""); continue }
    else if (f[4] != "yes" && f[4] != "no") { tbad(n, "bad nested \"" f[4] "\""); continue }
    else if (f[1] == "role" && f[4] != "no") { tbad(n, "a role is never nested"); continue }
    if (f[5] == "") { tbad(n, "empty source"); continue }
    k = (f[1] == "role" ? "r" : "l") SUBSEP f[2]
    if (k in tline) { tbad(n, "\"" f[2] "\" again (line " tline[k] ")"); continue }
    tline[k] = n
    kind[n] = f[1]; tph[n] = f[3]; tnest[n] = f[4]
    if (f[1] == "exact") ex[f[2]] = n
    else if (f[1] == "silent") sil[f[2]] = n
    else if (f[1] == "role") rl[f[2]] = n
    else { pre[++npre] = f[2]; pren[npre] = n }
  }
  if (st < 0) tbad(0, "cannot read")
  else if (!hdr) tbad(n, "no header")
  close(table)
}

# find LABEL: its table line, exact first, then prefix; 0 if none.
function find(label,    k) {
  if (label in ex) return ex[label]
  if (label in sil) return sil[label]
  for (k = 1; k <= npre; k++)
    if (substr(label, 1, length(pre[k])) == pre[k]) return pren[k]
  return 0
}

function rbad(msg) {
  printf "bench-step0: %s:%d: %s\n", FILENAME, FNR, msg > "/dev/stderr"
  err = 1
}
function isnum(v) { return v ~ /^[0-9]+(\.[0-9]+)?$/ }
function isint(v) { return v ~ /^-?[0-9]+$/ }

# round G P I: is there a TB row for it? Else an error.
function round(g, p, i) {
  if ((g, p, i) in cpu) return 1
  rbad($1 " row of round " i " of " g "/" p " with no TB row before it")
  return 0
}

/^[ \t]*$/ { next }
$1 == "I" && NF == 5 { il[$2, ++nil[$2]] = $0; info[$2, $3, $4] = $5; next }
$1 == "TB" && NF == 8 {
  g = $2; p = $3; i = $4
  if (i !~ /^[1-9][0-9]*$/ || !isnum($5) || !isnum($6) || !isnum($7)) { rbad("bad number"); next }
  if ((g, p, i) in cpu) { rbad("a second TB row for round " i " of " g "/" p); next }
  if (!(g in gk)) { gk[g] = 1; gname[++ng] = g }
  if (!((g, p) in pk)) { pk[g, p] = 1; pname[g, ++np[g]] = p }
  rd[g, p, ++nr[g, p]] = i
  cpu[g, p, i] = ($6 + $7) * 1000
  wall[g, p, i] = $5 * 1000
  next
}
$1 == "TL" && NF == 9 {
  g = $2; p = $3; i = $4; u = $5; f = $6; l = $7
  if (!isint($8) || !isnum($9)) { rbad("bad number"); next }
  if (!round(g, p, i)) next
  n = find(l)
  if (n == 0) {
    if (!(l in unk))
      rbad("unknown label \"" l "\" (" g "/" p ", unit " u ", file " f "): add it to " table)
    unk[l] = 1
    next
  }
  if (kind[n] == "silent") {
    rbad("label \"" l "\" is \"never printed\" in " table ":" n)
    next
  }
  ms = $9 + 0
  if (tnest[n] == "yes") {
    if (!((g, l) in nk)) { nk[g, l] = 1; nlab[g, ++nn[g]] = l; nph_of[g, l] = tph[n] }
    if (!((g, p, l) in npk)) { npk[g, p, l] = 1; npc[g, l]++; pnl[g, p, ++npn[g, p]] = l }
    nest[g, p, l, i] += ms
    next
  }
  ph[g, p, i, tph[n]] += ms
  top[g, p, i] += ms
  if (!((g, p, l) in lk)) { lk[g, p, l] = 1; plab[g, p, ++nlp[g, p]] = l; lph[l] = tph[n] }
  lab[g, p, l, i] += ms
  if (!((g, p, u) in uk)) { uk[g, p, u] = 1; uname[g, p, ++nu[g, p]] = u }
  un[g, p, u, i, tph[n]] += ms
  us[g, p, u, i] += ms
  if (!((g, p, u, f) in mk)) {
    mk[g, p, u, f] = 1; mu[g, p, ++nm[g, p]] = u; mf[g, p, nm[g, p]] = f
  }
  mo[g, p, u, f, tph[n], i] += ms
  next
}
$1 == "TT" && NF == 9 {
  g = $2; p = $3; i = $4
  if (!isint($6) || !isnum($7) || !isnum($8) || !isnum($9)) { rbad("bad number"); next }
  if (!round(g, p, i)) next
  if (!($5 in rl)) {
    if (!($5 in unkr))
      rbad("unknown role \"" $5 "\" (" g "/" p "): add it to " table)
    unkr[$5] = 1
    next
  }
  ms = ($8 + $9) * 1000
  ph[g, p, i, tph[rl[$5]]] += ms
  tool[g, p, i] += ms
  if (!((g, p, $5) in rk)) { rk[g, p, $5] = 1; rname[g, p, ++nro[g, p]] = $5 }
  ro[g, p, $5, i] += ms
  next
}
{ rbad("bad row: " $1 " with " NF " fields") }

# f3 MS: MS in s, 3 decimals; f1 V: a %, 1 decimal, or "-". No "-0".
function f3(v,    s) {
  s = sprintf("%.3f", v / 1000)
  return s ~ /^-0\.0*$/ ? substr(s, 2) : s
}
function f1(v,    s) {
  if (v == "-") return v
  s = sprintf("%.1f", v)
  return s ~ /^-0\.0*$/ ? substr(s, 2) : s
}

# prog G P: per program, mms[g, p, j] (ms) and mpc[g, p, j] (%) for
# the phases and Uncovered (j = nph + 1), mcpu and mwall: medians over
# the rounds. A round with no row for a phase has 0 there. The % is
# per round, of that round's CPU; rounds with 0 CPU are left out.
function prog(g, p,    n, k, i, j, c, v, a, b, nb, w) {
  n = nr[g, p]
  for (k = 1; k <= n; k++) {
    i = rd[g, p, k]
    c = cpu[g, p, i]
    v = c - top[g, p, i] - tool[g, p, i]
    if (v < -(20 + 0.01 * c))
      printf "bench-step0: %s/%s: round %s: uncovered %s s: labels and tools over" \
        " the build's CPU (a nested label marked no?)\n", g, p, i, f3(v) > "/dev/stderr"
    a[k] = c; w[k] = wall[g, p, i]
  }
  mcpu[g, p] = med(a, n); mwall[g, p] = med(w, n)
  for (j = 1; j <= nph + 1; j++) {
    nb = 0
    for (k = 1; k <= n; k++) {
      i = rd[g, p, k]
      c = cpu[g, p, i]
      v = j <= nph ? ph[g, p, i, PH[j]] + 0 : c - top[g, p, i] - tool[g, p, i]
      a[k] = v
      if (c > 0) b[++nb] = 100 * v / c
    }
    mms[g, p, j] = med(a, n)
    mpc[g, p, j] = nb ? med(b, nb) : "-"
  }
}

# unit G P U: umms[j] and umpc[j] (the % of the unit's labels, per
# round), and the return value, the median of the unit's label sum.
function unit(g, p, u,    n, k, i, j, a, b, nb, s) {
  n = nr[g, p]
  for (k = 1; k <= n; k++) a[k] = us[g, p, u, rd[g, p, k]] + 0
  s = med(a, n)
  for (j = 1; j <= nph; j++) {
    nb = 0
    for (k = 1; k <= n; k++) {
      i = rd[g, p, k]
      a[k] = un[g, p, u, i, PH[j]] + 0
      if (us[g, p, u, i] > 0) b[++nb] = 100 * a[k] / us[g, p, u, i]
    }
    umms[j] = med(a, n)
    umpc[j] = nb ? med(b, nb) : "-"
  }
  return s
}

# rmed G P X: the median over the rounds of X[g, p, <key>, i], with
# key the global K (one string with SUBSEPs).
function rmed(g, p, x,    n, k, a) {
  n = nr[g, p]
  for (k = 1; k <= n; k++) a[k] = x[g, p, K, rd[g, p, k]] + 0
  return med(a, n)
}

# head FIRST N: a table head, FIRST (N columns), then the phases and
# Uncovered.
function head(first, n,    j, s, d) {
  s = "| " first; d = ""
  for (j = 1; j <= n; j++) d = d "|---"
  for (j = 1; j <= nph + 1; j++) { s = s " | " PH[j]; d = d "|---" }
  print s " |"
  print d "|"
}

function group(g,    j, k, p, n, s, sc, sw, rmin, rmax, cnt, sum, t, u, x, rr) {
  rmin = rmax = 0
  for (k = 1; k <= np[g]; k++) {
    p = pname[g, k]
    prog(g, p)
    n = nr[g, p]
    if (rmin == 0 || n < rmin) rmin = n
    if (n > rmax) rmax = n
    sc += mcpu[g, p]; sw += mwall[g, p]
  }
  rr = (rmin == rmax ? rmin : rmin "-" rmax) (rmax == 1 ? " round" : " rounds")
  p = pname[g, 1]
  printf "### Step 0, group %s\n\n", g
  printf "GHC %s, hc_opts `%s`, %s, %d program%s.\n\n", info[g, p, "hc_version"],
    info[g, p, "hc_opts"], rr, np[g], np[g] == 1 ? "" : "s"
  print "% of the build's CPU:\n"
  head("Program | CPU s | Wall s", 3)
  for (k = 1; k <= np[g]; k++) {
    p = pname[g, k]
    s = "| " p " | " f3(mcpu[g, p]) " | " f3(mwall[g, p])
    for (j = 1; j <= nph + 1; j++) s = s " | " f1(mpc[g, p, j])
    print s " |"
  }
  s = "| all, time-weighted | " f3(sc) " | " f3(sw)
  t = "| all, mean of programs | " f3(sc / np[g]) " | " f3(sw / np[g])
  for (j = 1; j <= nph + 1; j++) {
    sum = cnt = x = 0
    for (k = 1; k <= np[g]; k++) {
      p = pname[g, k]
      x += mms[g, p, j]
      if (mpc[g, p, j] != "-") { sum += mpc[g, p, j]; cnt++ }
    }
    s = s " | " f1(sc > 0 ? 100 * x / sc : "-")
    t = t " | " f1(cnt ? sum / cnt : "-")
  }
  print s " |"
  print t " |\n"
  print "Seconds:\n"
  head("Program | CPU s | Wall s", 3)
  for (k = 1; k <= np[g]; k++) {
    p = pname[g, k]
    s = "| " p " | " f3(mcpu[g, p]) " | " f3(mwall[g, p])
    for (j = 1; j <= nph + 1; j++) s = s " | " f3(mms[g, p, j])
    print s " |"
  }
  s = "| all (sum) | " f3(sc) " | " f3(sw)
  for (j = 1; j <= nph + 1; j++) {
    x = 0
    for (k = 1; k <= np[g]; k++) x += mms[g, pname[g, k], j]
    s = s " | " f3(x)
  }
  print s " |\n"
  # Units: only those that are not -.
  t = ""
  for (k = 1; k <= np[g]; k++) {
    p = pname[g, k]
    for (n = 1; n <= nu[g, p]; n++) {
      u = uname[g, p, n]
      if (u == "-") continue
      s = "| " p " | " u " | " f3(unit(g, p, u))
      for (j = 1; j <= nph; j++) s = s " | " f1(umpc[j])
      t = t s " |\n"
    }
  }
  if (t != "") {
    print "Units, % of the unit's labels:\n"
    s = "| Program | Unit | Labels s"; x = "|---|---|---"
    for (j = 1; j <= nph; j++) { s = s " | " PH[j]; x = x "|---" }
    print s " |"
    print x "|"
    print t
  }
  if (nn[g] > 0) {
    print "Nested labels (in the rows above, not summed):\n"
    print "| Label | Phase | Programs | s | % of CPU |"
    print "|---|---|---|---|---|"
    for (n = 1; n <= nn[g]; n++) {
      u = nlab[g, n]
      x = 0
      K = u
      for (k = 1; k <= np[g]; k++) {
        p = pname[g, k]
        if ((g, p, u) in npk) x += rmed(g, p, nest)
      }
      printf "| %s | %s | %d | %s | %s |\n", u, nph_of[g, u], npc[g, u], f3(x),
        f1(sc > 0 ? 100 * x / sc : "-")
    }
    print ""
  }
  printf "Medians per cell over %s, so a row need not add up to 100%%.\n\n", rr
  if (tsv != "") rows(g)
}

# rows G: the TSV rows of group G.
function rows(g,    k, n, j, p, u, f, x, a, i, m) {
  for (k = 1; k <= nil[g]; k++) print il[g, k] > tsv
  for (k = 1; k <= np[g]; k++) {
    p = pname[g, k]
    printf "PB\t%s\t%s\t%d\t%s\t%s\n", g, p, nr[g, p], f3(mcpu[g, p]), f3(mwall[g, p]) > tsv
    for (j = 1; j <= nph + 1; j++)
      printf "PP\t%s\t%s\t%s\t%s\t%s\n", g, p, PH[j], f3(mms[g, p, j]), f1(mpc[g, p, j]) > tsv
    # Per tool role: the median over the rounds of its CPU (a round
    # with no call has 0). Role other is mostly cabal's, D190 (6).
    for (n = 1; n <= nro[g, p]; n++) {
      K = rname[g, p, n]
      printf "PT\t%s\t%s\t%s\t%s\n", g, p, K, f3(rmed(g, p, ro)) > tsv
    }
    for (n = 1; n <= nu[g, p]; n++) {
      u = uname[g, p, n]
      unit(g, p, u)
      for (j = 1; j <= nph; j++)
        printf "PU\t%s\t%s\t%s\t%s\t%s\t%s\n", g, p, u, PH[j], f3(umms[j]), f1(umpc[j]) > tsv
    }
    # Per module: phases with 0 in every round are left out.
    for (n = 1; n <= nm[g, p]; n++) {
      u = mu[g, p, n]; f = mf[g, p, n]
      for (j = 1; j <= nph; j++) {
        K = u SUBSEP f SUBSEP PH[j]
        x = 0
        for (m = 1; m <= nr[g, p]; m++) x += mo[g, p, K, rd[g, p, m]]
        if (x != 0)
          printf "PM\t%s\t%s\t%s\t%s\t%s\t%s\n", g, p, u, f, PH[j], f3(rmed(g, p, mo)) > tsv
      }
    }
    # Per top-level label, summed over the units.
    for (n = 1; n <= nlp[g, p]; n++) {
      K = plab[g, p, n]
      printf "PL\t%s\t%s\t%s\t%s\t%s\n", g, p, K, lph[K], f3(rmed(g, p, lab)) > tsv
    }
    for (n = 1; n <= npn[g, p]; n++) {
      K = pnl[g, p, n]
      printf "PN\t%s\t%s\t%s\t%s\t%s\n", g, p, K, nph_of[g, K], f3(rmed(g, p, nest)) > tsv
    }
  }
}

END {
  if (!err && ng == 0) {
    print "bench-step0: no TB rows" > "/dev/stderr"
    err = 1
  }
  if (err) exit 1
  for (k = 1; k <= ng; k++) group(gname[k])
}
