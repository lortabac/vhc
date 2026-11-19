# Shared awk functions for the T03 scripts (use: awk -f median.awk -f X).
# med(a, n): median of a[1..n] (sorts a in place; the mean of the two
# middle values when n is even).
function med(a, n,    i, j, t) {
  for (i = 2; i <= n; i++) {
    t = a[i]
    for (j = i - 1; j >= 1 && a[j] > t; j--) a[j + 1] = a[j]
    a[j + 1] = t
  }
  if (n == 0) return 0
  return (n % 2) ? a[(n + 1) / 2] : (a[n / 2] + a[n / 2 + 1]) / 2
}
# max(a, n): the biggest of a[1..n].
function max(a, n,    i, m) {
  m = a[1]
  for (i = 2; i <= n; i++) if (a[i] > m) m = a[i]
  return m
}
