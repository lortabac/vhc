# Shared awk functions of the bench suite (use: awk -f bench-stats.awk -f X).
# med(a, n): median of a[1..n] (sorts a in place; the mean of the two
# middle values when n is even; 0 when n is 0).
function med(a, n,    i, j, t) {
  for (i = 2; i <= n; i++) {
    t = a[i]
    for (j = i - 1; j >= 1 && a[j] > t; j--) a[j + 1] = a[j]
    a[j + 1] = t
  }
  if (n == 0) return 0
  return (n % 2) ? a[(n + 1) / 2] : (a[n / 2] + a[n / 2 + 1]) / 2
}
