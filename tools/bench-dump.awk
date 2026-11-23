# step0's TL rows from GHC's -ddump-timings files (bench/README.md,
# "Step 0").
# Use: awk -v g=GROUP -v p=PROG -v i=ROUND -f bench-dump.awk LIST
# LIST has lines "unit<TAB>file<TAB>path", one per dump file. Prints,
# tab separated, per dump line:
#   TL g p i unit file label alloc ms
# A dump line is "<label>: alloc=N time=T" (Utils/Error.hs). The label
# loses its last " [..]" (the module or file), except " [expr]" and
# " [source]": they tell nested passes from top-level ones.
# A bad line or a file it can't read: a message and exit 1.
BEGIN { FS = "\t"; OFS = "\t" }
NF != 3 { bad(FILENAME, FNR, $0) }
{
  path = $3
  n = 0
  while ((st = (getline line < path)) > 0) {
    n++
    if (index(line, "\t") || !match(line, /: alloc=-?[0-9]+ time=[0-9]+\.[0-9]+$/) ||
        RSTART == 1)
      bad(path, n, line)
    label = substr(line, 1, RSTART - 1)
    split(substr(line, RSTART + 8), v, / time=/)
    if (match(label, / \[[^]]*\]$/) && substr(label, RSTART) != " [expr]" &&
        substr(label, RSTART) != " [source]")
      label = substr(label, 1, RSTART - 1)
    print "TL", g, p, i, $1, $2, label, v[1], v[2]
  }
  if (st < 0) {
    print "bench-dump: " path ": cannot read" > "/dev/stderr"
    exit 1
  }
  close(path)
}

function bad(f, n, l) {
  print "bench-dump: " f ":" n ": bad line: " l > "/dev/stderr"
  exit 1
}
