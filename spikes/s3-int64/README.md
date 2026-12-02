# Spike S3: exact 64-bit Int#/Word#, Float# flsingle (S06.T02)

What exact 64-bit `Int#`/`Word#` (§8.3: Chez fixnums are 61 bits, a
value at or above 2^60 is a bignum) and `Float#`'s `flsingle` after
each op cost, against plain fixnum and `Double#` code. Spec §8.3, §13
S3, D222. Not part of `make ci`.

    timeout 900 sh spikes/s3-int64/run.sh [--quick] SCHEME SCRATCH
    timeout 900 sh spikes/s3-int64/regen.sh SCHEME SCRATCH

SCRATCH must be absolute and outside the repo. `--quick` (sizes max
256 (n/30), 2 rounds) takes about 15 s, measured from an empty
SCRATCH (14 s: every run builds the 4 variant roots again), the full
run about 4 min 30 s on the sandbox (an estimate: the
fast, op and float groups took 3 min 48 s, slow about 40 s; each group alone
is shorter). `S3_GROUPS` picks the groups to time (`fast slow op
float`); roots, probes, compiles and the cp0 check run every time.

`sandbox.tsv` is merged from two full runs (`H merged`): the fast, op
and float rows from the fix-round run (`S3_GROUPS="fast op float"`),
the slow rows (`s3.slow.*`, `s3.run.slow.*`) from the first T02 run,
whose H rows are kept as `H run1.*`. The slow kernels and their
variants did not change between the two.

## Files

| file | what |
|---|---|
| `run.sh` | builds the roots, probes inlining, compiles, checks cp0's output, times; TSV on stdout |
| `regen.sh` | rebuilds kernels, baselines and variants from today's tools and diffs them |
| `bench.ss` | the driver: one process per (group, variant, root) |
| `model.ss` | inputs, and every loop in plain Scheme: exact 64-bit model, 61-bit (fx) model, float models, slow-share counts, self-test |
| `probe-flsingle.ss` | `flsingle` in plain Chez code: an unboxed Mandelbrot chain and a flvector map (the T02 review's probe, as rows) |
| `kernels/src/*.ss`, `kernels/src/s3/decls.sls` | the Core sources (a small language that builds Core, in `decls.sls`) |
| `kernels/*.vcore`, `kernels/order` | the Core, built by `tools/vcore-build.ss` |
| `baseline/*.ss` | `vhc-backend compile --level 3 --dump-scheme` of each kernel |
| `variants/edit.ss`, `variants/*.fx.ss`, `variants/S3Fast.fx-*.ss`, `variants/S3Float.noflsingle.ss` | the fx, breakdown and noflsingle variants, made from the baselines |
| `variants/rt-edit.ss`, `variants/rt/primops-int{,.tlv,.nowrap}.sls` | the edited `primops-int.sls` of the guarded, guarded-tlv and nowrap roots, made from the runtime's |
| `rt-variant.sh`, `build-rt.ss` | build a runtime copy in scratch with a `cp0-score-limit` (mirrors m2-bench's `runtime-obj.sh`, which is untouched) |
| `probe-inline.ss` | which int primops Chez inlines, on a file-compiled root |
| `edge-test.ss` | the inlined Int# `+ -` of a root on edge values, against the 64-bit wrap |
| `sandbox.tsv` | the sandbox numbers (above) |
| `reference.tsv` | the human's reference run (pinned), see "Reference run" |

## Rows

Tags follow S2 (`s3.GROUP.KERNEL.INPUT.VARIANT`, metrics as
`-suffix`). Time rows are ns per iteration; every one has `-bytes`
(bytes allocated per iteration), `-gc` and `-gc-count`. `base` rows
also have `-slowshare` (ratio) and `-ops` (int ops per iteration),
from the model. Each process has `s3.run.GROUP.VARIANT.RT-proc-wall`,
`-proc-cpu` and `-rss`; each compile `s3.compile.MOD.VAR.RT-so` and
`-retained`. RT is the root's name with no `-` (the metric
separator): `rtl2`, `rtl3`, `rtguarded`, `rtscore`, `rttlv`,
`rtnowrap`.

| rows | spec | what |
|---|---|---|
| `s3.fast.knights.{seq,rand}.*` | §8.3 | `bench/a/knights` step on a tile: `divInt#`/`modInt#` (GHC 9.14's branchless bodies, `Classes.hs` l.644/757), 8 moves, 4 bounds tests each, `tileIndex`, `notElem` on a 10-element `[Int]` |
| `s3.fast.knights-arith.{seq,rand}.*` | §8.3 | the same with no `notElem`: each move on the board adds its `tileIndex`. Only int ops: an upper bound of what int ops cost in a loop |
| `s3.fast.knights-w.{seq,rand}.*` | §8.3 | knights in `Word#` (`quotWord#`, `minusWord#` wraps at the edge) |
| `s3.fast.tj-lookup.{seq,rand,wide}.*` | §8.3 | `treejoin`'s `lookupT` on a 4096-key tree; `wide`: keys over the full 64-bit range (no `fx` row) |
| `s3.fast.tj-insert.rand.*` | §8.3 | `insertT`, 256 keys per round into `Empty`, then a walk (per insert) |
| `s3.slow.mix64.{ctr,chain}.*` | §8.3 | VGen's `rnd s i` summed; `z <- mix64 z` |
| `s3.slow.fnv.{small,neg}.*` | §8.3 | VGen's `fnvI` over Ints in [0, 1000) / [-1000, 0) |
| `s3.slow.swar.{ascii,utf8,low}.*` | §8.3 | text-2.1.3 `cbits/measure_off.c` `measure_off_naive` l.67–90, per 64-bit word; `low`: bytes < 0x10, so the words are fixnums |
| `s3.op.OP.{fix,big}.*` | §8.3 | one primop per step: a = element, r = a OP b, acc += r & 1023. OP: times, plus, minus, quot, rem, ishl, ishra, ishrl (Int#), shl-w, shrl-w, times-w, plus-w, minus-w, not-w (Word#). `fix`: a in [1024, 2^20); `big`: \|a\| in [2^61, 2^62) (Int#), a ≥ 2^63 (Word#) |
| `s3.op.load{,-w}.{fix,big}.{base,fx}` | | the same loop with no op: the floor |
| `s3.float.mandel-f.{flsingle,noflsingle}.{rtl2,rtl3}`, `s3.float.mandel-d.base.*` | §8.3 | Mandelbrot, 1024 × 512 pixels, up to 32 steps, per z step |
| `s3.float.probe-mandel.{flsingle,double}`, `s3.float.probe-map.{flsingle,double}` | §8.3 | `probe-flsingle.ss`: the same Mandelbrot in one Chez procedure (unboxed flonums, a latency chain), per step; `out = a * b + c` over 4096-element flvectors (throughput), per element. Level 3, no runtime |
| `H guarded-score`, `H nowrap-score`, `H inline.ROOT.{calls,guarded-calls}` | | the probe (below) |

Variants (int groups):

| variant | root | rows | what |
|---|---|---|---|
| `base` | `rt-l2` | all | today's codegen and runtime |
| `fx` | `rt-l2` | all but big inputs | every int primop call as an explicit `#3%` fx form (`fx+/wraparound`, `fxquotient`, `(if (fx< a b) 1 0)`, two 32-bit loads for a word, …), literals wrapped to 61 bits: plain fixnum code, the lower bound. On the slow kernels it computes another (61-bit) function, checked against its own model |
| `fx-arith`, `fx-cmp`, `fx-div`, `fx-load`, `fx-logic` | `rt-l2` | knights-arith | the breakdown: only one class of primops gets its fx form (`edit.ss`'s `classes`: `+ - *`; compares; quot/rem; loads; logic, shifts and conversions) |
| `base-l3` | `rt-l3` | knights-arith | today's code against the level-3 runtime |
| `guarded` | `rt-guarded` | fast, slow, op | today's baseline against a runtime whose `primops-int.sls` has `fixnum?`-guarded bodies with an out-of-line slow path (below), built at `cp0-score-limit` 40 |
| `nowrap` | `rt-nowrap` | fast, op plus/minus | Int# `+ -` as `(if (and (fixnum? a) (fixnum? b)) (+ a b) OLD)`, OLD being today's body: a fixnum plus a fixnum is always in 64 bits, so no wrap test. Everything else today's. Built at score 40 |
| `base-score` | `rt-score` | fast, slow | today's runtime at score 40: the control for the raised limit |
| `guarded-tlv` | `rt-tlv` | op | `guarded` with `top-level-value` for the slow path |

Inputs: 4096-word arrays (`model.ss`, a splitmix64 stream), read at
`i & 4095`. `seq` is regular (tile `i mod 64`, key `i`), `rand`
random.

## Method

- The m2-bench harness (T00): 3 copies of each loop, 1 warm-up and 5
  rounds, `(collect)` before each, median [min, max] over the 15 runs.
  Generated code at level 3, cp0 default (`H config`); the runtime at
  level 2 except `base-l3` and the `rtl3` float rows. The probes:
  median [min, max] of 7 calls after a warm-up.
- Results are checked against `model.ss` on every timed run (exit 1).
  The model is plain Scheme on exact integers: the exact model for
  every variant but `fx`; the 61-bit model for `fx`; `flsingle` after
  each op for `Float#`. On the fast kernels the two models agree; on
  the slow ones they differ, so a wrong variant fails. Each kernel's
  result depends on the data order (knights sums per tile, the tree
  walk xors leaf values with their path), so a wrong branch changes
  it. `M2_WRONG=1` exits 1 (run.sh checks). The probe's Mandelbrot
  step counts are checked against the model too. Self-test:
  `mix64(0x9e3779b97f4a7c15) = 0xE220A8397B1DCDAF`, FNV-1a of "a" =
  `0xAF63DC4C8601EC8C`.
- The timed rows never make a fixnum + fixnum leave the fixnum range,
  so they can't catch a wrong `+ -` body (nowrap's fast branch). So
  `edge-test.ss` checks the inlined `prim:+^`/`prim:-^` of every int
  root on edge values (the fixnum bounds and one past them, ±2^62,
  the Int# bounds) against the 64-bit wrap; exit 1 on a mismatch
  (`H edge-test ok`). A deliberately wrong body (`fx+/wraparound`)
  fails it.
- Slow share: in the exact model every int op (arith, logic, shifts,
  compares, `word2Int#`, `int64ToWord64#`; not loads and the identity
  conversions) counts; it is "slow" when an arg or the raw result
  (before the wrap) is not a fixnum. Exact and deterministic.
- cp0 check (run.sh): `expand/optimize` of each int module against
  its root, in `SCRATCH/opt/`. No `prim:` name is left in the fx
  files, and none of the guarded ops is a call in the guarded files
  (`H opt-check ok`). regen.sh writes the same for base and fx
  against the build.
- Sizes: `H n-*` rows. A timed call takes 50–200 ms on knights,
  treejoin, mix64 and the big op rows; 8–40 ms on fnv, SWAR, the
  Float# loop and the fixnum op rows; 3–9 ms on the fx rows (the
  slow fx rows run 10× the steps of base). The short ones are less
  stable: their ranges say so.
- `--check` of compile.ss is not used: the loops need an array, and
  every bench run checks every loop anyway.
- Gaps under 0.5 ns decide nothing (T01). The stage rule for a
  runtime change: ≥ 10% on a realistic kernel, disjoint ranges.

## Inlining (the guarded and nowrap variants)

`probe-inline.ss` expands a call of each export of
`(vhc runtime primops-int)` at level 2 and 3 against a file-compiled
root (rt-primops.ss's `inlined?`). Rows `H inline.*`.

- Today (`inline.base.calls`): quot, rem, quotRem (Int and Word) and
  `uncheckedIShiftL#`/`uncheckedIShiftRL#` are calls. quot and rem
  stay calls at any score (also 100, a dev probe): they call
  `raise-div-zero` from another library. A call to a procedure of the
  same or another library stops Chez's cross-library inlining.
- The guarded bodies reach the slow path through a fixed symbol,
  `((#%$top-level-value '%vhc-rt:quotInt^) a b)`, set by the library's
  last forms with `#%$set-top-level-value!`. That survives file
  compilation and inlining (the `via-top-level` probe lines). The
  `%` keeps the names clear of Haskell names in the top-level
  environment.
- Both need a raised `cp0-score-limit` for the runtime build. Guarded:
  at 20 the new quot, rem and shift bodies don't inline
  (`inline.guarded-s20`; `+ - *` and Word `+ - *` do), at 30 the left
  shifts and `IShiftRL` don't,
  at 40 all do (`H guarded-score 40`). Nowrap: `+ -` inline only at
  40 (`inline.nowrap-s*`, `H nowrap-score 40`).
- At score 40 today's runtime also inlines the shifts
  (`inline.score.calls`); `base-score` rows show no change beyond
  noise.
- `top-level-value` (documented) works too, but costs 7–9 ns and 16
  bytes more per slow-path call than `#%$top-level-value` (the
  `guarded-tlv` big rows). A dev probe showed `top-level-value` on
  the interaction environment allocates about 8 bytes per call even
  outside this code.
- The wrap of `+ - *` goes out of line as a call on the raw result
  (`%vhc-rt:wrap-int`). A first try called the whole slow op and
  computed big products twice: 1.7× base on mix64 (quick run, not
  kept).

## Result (`reference.tsv`)

The numbers are from `reference.tsv`: the human's run on an idle,
pinned machine (2026-12-01, commit d0bd179, load 0.62 at the start,
cpu 0, nproc 24; see "Reference run"). It is one run of all four
groups. The sandbox runs (`sandbox.tsv`, plus three runs kept in
scratch: run 1, run 2, run 3) are quoted where they differ. ns per
iteration, median [min–max]; bytes per iteration.

### Fast path

| kernel | base | fx | base / fx (sandbox runs) | guarded | nowrap | base-score | bytes (base) |
|---|---|---|---|---|---|---|---|
| knights.seq | 117.19 [116.05–130.69] | 100.63 [99.45–102.18] | 1.16 (1.15, 1.17, 1.25, 1.14) | 113.03 [109.89–119.24] | 114.33 [108.89–116.14] | 116.86 | 0 |
| knights.rand | 120.55 [119.27–122.71] | 114.24 [113.43–116.35] | 1.06 (1.11, 1.16, 1.20, 1.13) | 112.47 [109.87–114.96] | 119.63 [115.85–121.02] | 120.27 | 0 |
| knights-arith.seq | 25.29 [25.18–25.52] | 10.72 [10.36–10.95] | 2.36 (2.44, 2.43, 2.42, 2.46) | 24.85 [24.70–25.02] | 22.41 [22.22–22.66] | 25.39 | 0 |
| knights-arith.rand | 30.61 [30.39–30.75] | 15.12 [15.02–15.20] | 2.02 (2.04, 2.02, 2.05, 2.06) | 30.67 [30.50–30.76] | 28.01 [27.87–28.69] | 30.78 | 0 |
| knights-w.seq | 127.04 [125.23–138.07] | 109.82 [107.83–112.73] | 1.16 (1.28, 1.03, 1.24, 1.31; review 1.05) | 132.51 [130.22–134.08] | 129.08 [127.33–130.83] | 128.12 | 8.0 |
| knights-w.rand | 135.15 [133.22–139.03] | 109.58 [105.67–112.58] | 1.23 (1.21, 0.72, 1.26, 1.33; review 1.07) | 135.80 [134.50–137.75] | 132.32 [130.50–134.09] | 136.56 | 7.9 |
| tj-lookup.seq | 35.71 [34.20–43.95] | 36.86 [36.07–38.24] | 0.97 (0.94) | 37.81 [36.42–41.24] | 39.02 [38.28–40.33] | 37.03 | 0 |
| tj-lookup.rand | 54.07 [53.02–56.74] | 54.06 [53.55–56.34] | 1.00 (1.03, 1.03, 1.02, 0.99) | 56.76 [55.92–61.45] | 58.12 [56.83–58.98] | 55.00 | 0 |
| tj-lookup.wide | 119.07 [118.46–121.58] | — | (2.20× rand; sandbox 2.18×, 2.12×, 2.15×) | 125.51 [122.26–129.47] | 121.17 [118.18–123.07] | 119.83 | 14.2 |
| tj-insert.rand | 65.29 [64.92–65.70] | 54.20 [53.84–54.94] | 1.20 (1.21, 1.16, 1.17, 1.21) | 61.81 [61.26–68.68] | 58.42 [58.12–59.01] | 65.39 | 320.7 |

Slow share is 0 on all of them but knights-w (0.007, the edge wrap)
and tj-lookup.wide (0.743). Int ops per step: knights 139,
knights-arith 91, knights-w 129, tj-lookup 20, tj-insert 22.

**The knights-arith breakdown** (one class as fx at a time; gross
ns):

| kernel | base | fx-arith | fx-cmp | fx-div | fx-load | fx-logic | base-l3 | fx |
|---|---|---|---|---|---|---|---|---|
| knights-arith.seq | 25.29 | 15.21 [15.14–15.34] | 22.84 [22.74–23.23] | 23.59 [23.48–23.86] | 24.58 [24.46–25.13] | 25.26 | 24.67 [24.49–24.79] | 10.72 |
| knights-arith.rand | 30.61 | 20.90 [20.11–21.04] | 28.47 [28.26–30.08] | 28.18 [28.03–28.38] | 29.93 [29.64–30.53] | 30.70 | 30.01 [29.72–30.13] | 15.12 |

On rand, of the 15.5 ns gap to fx: `+ - *` 9.7 ns, quot/rem 2.4,
compares 2.1, loads 0.7, logic 0. The parts add up to 14.9 ns, a
bit under the gap (sandbox: 15.9 gap, parts 16.2). The level-3
runtime saves 0.6 ns (sandbox 0.8). Sandbox run 3 agreed within 0.5
ns.

- Exact Int costs −3 to +20% over plain fx on knights and treejoin (the
  plan's line, 1.25×, is not crossed on `rand`), and 2.0–2.4× on
  knights-arith, a loop of int ops only: an upper bound for real
  code.
- Most of that gap is the generic `+ - *` (type tests, overflow
  branch, and today's `fixnum?` test of the result). `fx` is a fair
  lower bound: the checked loads it drops are about 6% of the gap.
- `nowrap` closes part of it: knights-arith −11% (seq) and −8.5%
  (rand), tj-insert −10.5%, all with disjoint ranges (sandbox: −12%,
  −8%, −10%; run 3: −12%, −9%, −11%); knights −1 to −2%, overlapping.
  Lookups: +9% (seq, overlapping) and +7.5% (rand, disjoint); the
  sandbox had +2 to +5%, overlapping.
  Against the score-40 control `base-score` (same root setting, so
  only the body differs): knights-arith −11.7% / −9.0%, tj-insert
  −10.7%, lookup.rand +5.7% (overlapping), lookup.seq +5.4%
  (disjoint). Sandbox: −12.6% / −8.6%, tj-insert −7.8% (run 3:
  −11.4% / −9.1%, −10.2%).
- knights-w's base/fx ratio is unstable over six runs (0.72–1.33,
  the review's and the reference run's 1.16 / 1.23 included): it
  says nothing.
- Keys over the full 64-bit range make lookups 2.2× slower than
  fixnum keys and allocate 14 bytes per lookup: the key loads give
  bignums (`load.big`: 16 bytes).
- tj-insert's 320 bytes per insert are the tree's nodes (same in
  fx).

### Slow path

| kernel | base | fx | guarded | base-score | base / fx | bytes (base) | slow share |
|---|---|---|---|---|---|---|---|
| mix64.ctr | 163.10 [161.53–168.28] | 1.27 | 164.83 [162.65–166.39] | 160.54 | 128 | 255.0 | 0.704 |
| mix64.chain | 103.47 [102.04–104.75] | 2.93 | 102.50 [101.88–103.32] | 96.55 | 35 | 139.0 | 0.847 |
| fnv.small | 31.00 [30.85–34.13] | 0.96 | 31.02 [30.80–31.23] | 31.26 | 32 | 62.0 | 0.323 |
| fnv.neg | 42.67 [42.31–43.77] | 0.96 | 42.00 [41.76–42.41] | 42.60 | 44 | 78.0 | 0.500 |
| swar.ascii | 75.79 [74.21–78.69] | 1.44 | 74.46 [73.78–75.80] | 75.35 | 53 | 128.0 | 0.500 |
| swar.utf8 | 80.41 [79.62–83.32] | 1.44 | 76.60 [76.00–77.29] | 79.71 | 56 | 130.5 | 0.461 |
| swar.low | 75.27 [74.26–79.27] | 1.44 | 72.38 [72.02–72.77] | 77.58 | 52 | 96.4 | 0.459 |

fx bytes are 0 on all. `fx` computes a 61-bit function here: a
lower bound of the time, not the same result.

- Hash mixing, FNV and SWAR code run 30–130× plain fixnum code and
  allocate 60–255 bytes per step. Every 8-byte ASCII word is ≥ 2^61
  (`swar.ascii`), and `not#` of any word is a bignum, so the SWAR
  loop is just as slow on fixnum words (`swar.low`).
- `guarded` ≈ `base` (−5% to +1%; swar.utf8 −4.7% and swar.low
  −3.8% have disjoint ranges, the others overlap. Sandbox run 2 had
  swar.low −10%, not seen again: unstable).
- The SWAR row prices Haskell code written that way. `text`'s and
  `bytestring`'s loops are C (`cbits`, D61) unless built with
  `pure-haskell`, whose `Data/Text/Internal/Measure.hs` and
  `IsAscii.hs` go byte by byte.

### Per op

Gross ns per step, the loop floor included (`load.fix`: base 2.50, fx
0.89; `load-w.fix`: 4.04, 0.93; `load.big` 13.66 and 16 bytes,
`load-w.big` 10.86 and 16 bytes).

| op | fix base | fix guarded | fix nowrap | fix fx | big base | big guarded | big guarded-tlv | big bytes (base, tlv) |
|---|---|---|---|---|---|---|---|---|
| times | 2.76 | 2.83 | — | 1.06 | 59.51 | 59.02 | 68.41 | 109, 125 |
| plus | 2.69 | 2.75 | 2.50 | 0.87 | 53.41 | 53.77 | 61.63 | 80, 96 |
| minus | 2.70 | 2.74 | 2.49 | 0.87 | 52.93 | 52.60 | 62.17 | 80, 96 |
| quot | 4.67 | 3.79 | — | 1.41 | 16.36 | 16.57 | 24.75 | 16, 32 |
| rem | 4.40 | 3.86 | — | 1.46 | 17.20 | 17.45 | 26.05 | 16, 32 |
| ishl | 4.53 | 3.35 | — | 1.07 | 55.15 | 55.42 | 66.49 | 109, 125 |
| ishra | 3.80 | 3.05 | — | 1.02 | 14.14 | 14.60 | 23.51 | 16, 32 |
| ishrl | 11.58 | 3.11 | — | 1.06 | 24.02 | 24.14 | 33.44 | 32, 48 |
| shl-w | 11.70 | 4.71 | — | 1.02 | 26.14 | 26.16 | 35.49 | 63, 79 |
| shrl-w | 5.52 | 4.44 | — | 1.04 | 11.12 | 11.41 | 20.32 | 16, 32 |
| times-w | 4.45 | 4.35 | — | 1.00 | 30.76 | 29.64 | 38.52 | 63, 79 |
| plus-w | 4.27 | 4.16 | — | 0.92 | 29.45 | 29.07 | 38.47 | 48, 64 |
| minus-w | 4.26 | 4.18 | — | 0.92 | 29.21 | 28.42 | 37.32 | 48, 64 |
| not-w | 19.91 | 19.33 | — | 0.94 | 22.11 | 21.93 | 22.29 | 30, 30 |

nowrap big: plus 53.71, minus 54.25 (as base). Sandbox run 1 agreed
within 0.55 ns on the fix rows and 2.5 ns on the big ones.

- `guarded` gains on quot, rem and the shifts (0.5–8.5 ns), not on
  `+ - *` (Chez's own inline `+ - *` already has a fixnum path).
  `IShiftRL#` and Word `ShiftL#` gain most: today they go through a
  bignum mask.
- `nowrap` saves 0.2 ns per `+`/`-` alone: under the 0.5 ns line,
  but it adds up in a loop of many adds (knights-arith above).
- Most of the fix rows' gap to fx is the floor itself (2.50 vs
  0.89 ns: the checked load, the generic fold). Over the floor,
  guarded quot and rem cost 1.3–1.4 ns, fx 0.5–0.6.
- `not#` of a word always allocates (2^64 − 1 − a), 16 bytes, 20 ns.

### Float#

| kernel | rtl2 | rtl3 | bytes (rtl2, rtl3) |
|---|---|---|---|
| mandel-f.flsingle | 7.31 [7.30–7.36] | 7.29 | 37.1, 37.1 |
| mandel-f.noflsingle | 3.97 [3.93–4.00] | 3.69 | 37.1, 34.6 |
| mandel-d.base | 3.95 [3.92–3.98] | 3.72 | 37.1, 34.6 |

Sandbox run 1: 7.57 / 4.06 / 4.08 (rtl2), 7.59 / 3.84 / 3.81 (rtl3).

| probe | flsingle | double | ratio |
|---|---|---|---|
| probe-mandel (unboxed latency chain) | 7.30 [7.24–7.33] | 2.49 [2.46–2.51] | 2.93 |
| probe-map (throughput) | 0.72 [0.72–0.84] | 0.69 [0.69–0.74] | 1.05 |

probe-mandel allocates 5.1 / 2.6 bytes per step (the per-pixel
calls), probe-map 0. Sandbox run 3: 7.35 / 2.49, 0.733 / 0.700. The T02
review's own probe gave 13.1 / 4.1 (3.2×) and 1.60 / 1.48 (1.08×).

- `flsingle` after each op costs 1.0–3.0×: 1.84× (rtl2) and 1.98×
  (rtl3) on the VHC Mandelbrot (sandbox: 1.86–1.89×), where flonum
  boxing at each call (37 bytes per step) dilutes it; 2.93× on an
  unboxed latency chain; 1.05× when the work is throughput-bound. Better
  unboxing later would move VHC
  code toward the chain's number. Float# allocates the same as
  Double#.
- Chez's `flsingle` is `cvtsd2ss` + `cvtss2sd` (the review's assembly
  probe), with only the flonum tag tests added at level 2. It has to
  run after every op for GHC-exact results: rounding only at compares
  or stores can flip `zr2 + zi2 > 4`, and even `2.0 * zr` can
  overflow in binary32 and come back into range in double.
- A level-3 runtime gains 6% on Double#, 0% on Float# with
  `flsingle` and 7% without it (sandbox: 7–9% on Double#, 0–4% on
  Float#).

### Code size

`.so` bytes (`-so` rows): S3Fast base 112312, guarded 83186, nowrap
120725, fx 38309; S3Op 103501 / 84090 / 106984 / 43138. The guarded
bodies are smaller than today's inline wraps; nowrap's `+ -` are
bigger (IN's body is kept for non-fixnum args).

## Decides

Exact Int (§8.3): **kept.** The plan's stop-and-ask line (knights or
treejoin on `rand`, best §8.3 variant ≥ 1.25× fx) was not crossed:
knights.rand 1.06× (sandbox runs 1.11–1.20×), tj-lookup 0.97–1.00×
(sandbox 0.99–1.03×), tj-insert 1.20× (sandbox 1.16–1.21×).
knights-arith (2.0–2.4×) is an upper bound for int-only code,
reported, not a trigger (coordinator's call). §8.3 now has the
measured sentence (D222 (1), (2)).

Runtime bodies, by the stage rule (≥ 10% on a realistic kernel,
disjoint ranges):

- `guarded`: not met. knights −3.5% (seq, overlapping) and −6.7%
  (rand, disjoint); tj-lookup (up to +6%), tj-insert (−5%), mix64,
  fnv and SWAR within ±6% (run 2's swar.low −10% is the synthetic
  input and unstable; the reference run has −3.8%). The Word#
  knights is up to 9% slower, not reproducible (+1% to +9% over
  four sandbox runs, +4.3% and +0.5% in the reference run, ranges
  mostly overlapping). Per-op gains are real (quot 4.67 → 3.79,
  `IShiftRL#` 11.6 → 3.1), but knights has 2 quot/rem in 139 ops.
- `nowrap`: a mixed result, not an S06 task. Reference run:
  tj-insert −10.5% against base and −10.7% against the score-40
  control (disjoint ranges; sandbox −9.8% / −7.8%, run 3 −10.8% /
  −10.2%); knights-arith −8.5 to −11% (the upper-bound kernel);
  knights −1 to −2%; but lookups get slower: +9.3% (seq,
  overlapping), +7.5% (rand, disjoint), +5.4% / +5.7% against the
  score-40 control (sandbox +2 to +5%). It also needs the raised
  score, and it changes the Int contract (wrap semantics). Item 36
  stays open for M3 with these numbers; `nowrap` first.
- Both are kept open as §14 item 36. Costs, for whoever picks it up:
  - `cp0-score-limit` 40 for the runtime build changes what else
    Chez inlines (today's shifts, at least; whnf/apply not
    checked). The S2 numbers would need a re-run.
  - The guarded slow path through a fixed symbol is a new runtime
    contract: a name no unit id can make (`%vhc-rt:`), set when the
    library is invoked (the inlined code calls `$invoke-library`, so
    it is), and visible wherever M3's executables run.
  - `#%$top-level-value` / `#%$set-top-level-value!` are Chez
    internals and need `#!chezscheme` in the `.sls`. The documented
    `top-level-value` costs 7–9 ns and 16 bytes more per slow call.
  - `nowrap` needs none of that: only the score.

`flsingle` (§8.3): **kept, the human's call (2026-12-01).** The
measured cost crossed the plan's line (1.5×), so it was put to the
human with the range 1.1–3.2× (the review's probes; this spike's
rows give 1.05–2.93×, 1.84–1.98× on the VHC kernel; sandbox
1.02–2.96×, 1.86–1.89×). The human kept
`flsingle` after every op: Float# stays GHC-exact and the cost is
accepted (D222 (4); §8.3's Float# note has the sentence).

Other checks:

- Hashed Int keys: tj-lookup.wide is 2.2× rand (line: 3×): not
  fired. But it allocates 14 bytes per lookup.
- Large ratios on hash and SWAR code (30–130×, 60–255 bytes) are
  expected ("correct but slow"), so reported, not a stop. §8.3's
  "only hashing and bit-twiddling code meets them" holds for these
  kernels; the SWAR numbers are for Haskell SWAR code (text's is C).

Carried: a cheaper slow path and Word64 loads that allocate (§14
item 37); the runtime's level leaking into generated code (`#2%`
checks in inlined bodies; a level-3 runtime gains 6% on Double#
(sandbox 7–9%), 0.6 ns on knights-arith), with S2's §14 item 33.

## Reference run

The reference run is in `reference.tsv` (2026-12-01, commit d0bd179,
pinned to cpu 0, idle machine, load 0.62 at the start). Command
(`$R` is an absolute dir outside the repo: the guard fails a run if a
repo file is newer than its start):

    BENCH_CPU=0 timeout 900 sh spikes/s3-int64/run.sh $SCHEME $R/s3 > $R/s3.tsv
    cp $R/s3.tsv spikes/s3-int64/reference.tsv

Ratios between variants agree with `sandbox.tsv`, apart from the
nowrap lookups and tj-insert (see "Decides") and small shifts.
