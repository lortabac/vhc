# errno cost per foreign call (M3/S05.T03)

Not in the build, not in `make test` or `make ci`. It measures what
D245's `errno` handling adds to a C call of `foreign-call` (Note
[errno] in `vhc/runtime/ffi.sls`). Sandbox numbers: only for S11's
before/after under M4 (D117).

## Files

| File | What |
|---|---|
| `run.sh SCHEME` | the driver. `MICRO_CPU=N` pins it to a CPU (taskset) |
| `bench.ss` | the benchmark |
| `sandbox.tsv` | the one recorded run |

## Use

From the repo root, after `make build`:

    spikes/s05-errno/run.sh ~/.local/share/chez/10.4.1/bin/scheme > OUT.tsv

It calls C `abs` 10^7 times per round: one warm-up round, then 5
counted, a `(collect)` before each, timed by the monotonic clock,
`--optimize-level 2`. Rows give the median, min and max ns per call.

| Row | What |
|---|---|
| `raw` | `foreign-procedure-for`: a plain foreign procedure |
| `old` | `raw` behind a closure: a copy of the shape `foreign-call` had before errno, not the old code itself |
| `conv` | Chez's `__errno` convention alone (two values, no cache) |
| `vhc` | `foreign-call` now: write the cache, `__errno`, store it back |
| `vhc-old` | what `foreign-call` pays for errno: median of `vhc` minus median of `old` |
| `conv-raw` | what the `__errno` convention alone costs: median minus median |

## Result (2026-12-07)

AMD Ryzen AI 9 HX 370, Linux 7.2.13 (Fedora 43), Chez 10.4.1, any
CPU, load average 0.74.

| Row | ns/call |
|---|---|
| `raw` | 3.46 |
| `old` | 3.35 |
| `conv` | 4.03 |
| `vhc` | 6.37 |
| `vhc-old` | 3.03 |
| `conv-raw` | 0.56 |

So errno costs about 3 ns per call through `foreign-call`. `raw` is
slower than `old` although it does less, so differences of a few
tenths of a ns are noise; the convention's 0.56 ns is about at that
level. The rest is the write, the box and one more closure call.

The write is `($primitive 3 foreign-set!)`. The wrapper is eval'd at
the caller's optimize level (2 here), where plain `foreign-set!` is a
checked library call: with it, `vhc-old` was 13.51 ns (an earlier run
the same day, load 0.76).
