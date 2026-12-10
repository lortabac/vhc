# Spike S6: Chez compile time on generated code (S06.T03), M2 numbers (S06.T04)

How long Chez takes to compile VHC's generated Scheme, and what two
settings change: `cp0` (off, once, default) and `collect-trip-bytes`
(8 or 64 MiB). Also what `cp0` off costs at run time. Not in the
build, not in ci. `numbers.sh` gives the M2 numbers of the product
as it is: see "M2 numbers" at the end.

    BOOT_DIR=/abs/boot BENCH_CPU=0 timeout 1800 sh spikes/s6-compile/run.sh [--quick] SCHEME SCRATCH

- SCRATCH: absolute, outside the repo; we write only there.
- BOOT_DIR is read only: the 11 `.vcore` files of `ghc-internal`. A
  worktree has no `build/boot`: point BOOT_DIR at the main checkout's
  (`/abs/vhc/build/boot`).
- Needs `make build` in the checkout the script is in (a worktree's
  own `build/`): `bin/vhc-backend` and `build/obj` are used read
  only. The `runhs` group also needs `make plugin` there and GHC on
  PATH (or `GHC=`).
- `runhs` has its own `timeout 1800` inside: with the outer `timeout
  1800`, a slow runhs makes the outer one fire first (exit 124, part
  of the rows). Leave `runhs` out of `S6_GROUPS`, or give the outer
  timeout more.
- `BENCH_CPU` pins every timed process but `runhs`'s (run-check runs
  its own processes): `H cpu` does not hold for the `s6.backend.rc.*`
  rows.
- `--quick`: the 10 modules (no Classes), fewer configs, 1 run each.
  About 45 s once `rt-l2` is built.
- Full run: about 21 min (estimate: the full runs took 20 and 21 min
  before the scale group, which adds about 35 s), peak RSS 2.79 GiB
  (`backend`).
- `S6_GROUPS`: groups from `chez gen load pass rtd scale backend
  runhs kern`. `S6_RUNS`: in `run.sh`, fresh compile processes per
  config (merged: median, min, max); `numbers.sh` takes it as rounds
  (below).
- Units: memory in binary units (KiB, MiB, GiB). `/usr/bin/time`
  gives KiB (`-rss` rows); Chez gives bytes.

## Files

| file | what |
|---|---|
| `run.sh` | the groups: capture, sizes, identity, then chez, gen, load, pass, rtd, scale, backend, runhs, kern, then the derived rows |
| `lib.sh` | shared with T04's `numbers.sh`: the 11 and their short names, `s6_check_boot`, `s6_capture` (one `vhc-backend --timings` run; `--dump`, `--level N`, `--arg X` for more options such as `--iface-dir`; wipes OUT only if it is its own), `s6_wrapper`, the `build/obj` libdirs, `s6_timing_rows`, `s6_retag`, `s6_merge3` |
| `settings.ss` | sets `run-cp0` (`S6_CP0`) and `collect-trip-bytes` (`S6_TRIP`), then runs the script. Used through the wrapper |
| `passes.ss` | one compile with Chez's pass timing on |
| `prep.ss` | size rows of a dump; the `memo` and `hoist` `%rtd` variants; a slice of a module's defines |
| `gen-check.ss` | checks a compiled gen-program module against `module.expect` |
| `derive.ss` | sums over the 11, savings, growth, orientation, kernel geomeans, trip gain, scale ratio, step0 rows |
| `sandbox.tsv` | the sandbox run (see "Result") |
| `reference.tsv` | the human's reference run (pinned), see "Reference run" |
| `numbers.sh` | T04: the M2 numbers ("M2 numbers") |
| `load-each.ss` | T04: loads `.so` files in order, each timed |
| `core-read.ss` | T04: a module's Core read in stages, and a fasl round trip of the value |
| `numbers.tsv` | T04's sandbox run |
| `numbers-reference.tsv` | T04's reference run (pinned), see "M2 numbers", "Reference run" |
| `m3-expand.sh` | S07.T07: expand share and `%rtd` uses on the trunk store ("M3: expand on the trunk store") |
| `m3-expand.tsv` | T07's full run (the coordinator's) |

## Rows

Configs go last in a tag: `l2|l3`, `cp0off|cp0once|cp0def`,
`trip8|trip64`. `H config rtl2`: every `compile.ss` and `passes.ss`
run is against the level-2 runtime.

| row | spec | what |
|---|---|---|
| `s6.capture-proc-wall`, `-proc-cpu`, `-rss` | §9.1 | the `--dump-scheme` capture of the 11 |
| `s6.size.M.{vcore,dump,so}` (bytes), `.{forms,pairs,rtd-uses,rtd-distinct}` (count) | §14 items 10, 22, 38 | module sizes; `forms`: defines; `pairs`: cons cells of the read dump |
| `s6.check.M.so-identical` | — | `compile.ss` on the dump gives `vhc-backend`'s bytes (1/0) |
| `s6.chez.M.CFG` and `-cpu -alloc -gc -gc-count -peak -retained -so -proc-wall -proc-cpu -rss` | §2.1 H3, §9.1 | `compile-to-port` of a dump; median of 3 processes |
| `s6.chez.gen-N.l3.CP0.TRIP` (same suffixes) | D182 | `gen-program.ss 0 N`, N = 300 / 3000 / 30000 (30000: trip8 only) |
| `s6.chez.the11.CFG` (`-cpu -alloc -so`: sums; `-peak`: max) | §9.1 | the 11 together |
| `s6.chez.the11.saving.l3.CP0.TRIP`, `s6.chez.gen-30000.saving.…` (%) | §1.2 | compile CPU saved against cp0def; min/max: worst/best |
| `s6.orient.gen.growth-300-3000.CFG`, `growth-3000-30000.CFG` (x) | stop rule 3 | growth of one big library form |
| `s6.scale.M.{prefix-1000,prefix-2000,prefix-4000,all,suffix-4000}.l3.cp0def.trip8` (chez suffixes) | stop rule 3, §14 item 39 | pieces of one module (Classes; Types in `--quick`) |
| `s6.scale.M.suffix-ratio.l3.cp0def.trip8-cpu`, `-alloc` (x) | stop rule 3 | suffix alone / (all − prefix-4000): 1 if the cost adds up per define |
| `s6.load.{the11,M}.LV.CP0-load`, `-load-alloc`, `-retained`, `-rss` | §1.2 | load (and module init) of the trip8 objects, in compile order |
| `s6.pass.NAME.PASS.l3.CP0` and `-gc -bytes`; `.chunks.` | §9.1 | Chez pass CPU: expand, cpvalid, cp0, cptypes, cpletrec, cpcheck, cpcommonize, pfasl, back (cpnanopass, register allocation), remainder, total |
| `s6.rtd.M.{base,memo,hoist}.l3.cp0def.trip8` (chez suffixes), `s6.check.M.rtd-V-identical` | §14 item 38 | `%rtd` cached or hoisted |
| `s6.backend.the11.PHASE.CP0.TRIP`, `.total.…-rss`, `s6.backend.M.chez.…` | §9.1 | `vhc-backend --timings` through the settings wrapper; one process for all modules, so the memory row is the process's |
| `s6.backend.the11.trip64-gain.cp0def`, `-rss` (%) | §9.1 | trip64 against trip8 in the driver |
| `s6.check.runhs.ok.cp0off`, `s6.backend.rc.M.chez.cp0off`, `s6.backend.rc.peak-rss.cp0off` (MiB) | §1.2 | `tools/run-check.ss` with `cp0` off: programs ok of 12, chez CPU per module, peak RSS |
| `s6.kern.ORIGTAG` with `.CP0` added (before an rt part: `….whnf.cp0off.rtl2`), and suffixes | §1.2 | S2 and S3 baselines compiled at each `cp0`, timed by their own `bench.ss` |
| `s6.kern.{s2,s3}.geomean-slowdown.CP0` (x), `.bytes-total.CP0` | §1.2 | run-time cost of `cp0` off / once |
| `s6.orient.M.{ms-per-mb-core,ms-per-kpair,ms-per-kform}.l3.cp0def.trip8` | H3 | modules of 20 ms or more |
| `s6.orient.step0.codegen-module.{n,median,p90,max,total}`, `.codegen-prime.total` (s) | H3, D189 | GHC's Code generation per module (PM, no `.dyn`), and Code generation' |

Negative tests:

| case | exit |
|---|---|
| CString with `cp0` off has the product's bytes | 1 if so (`H identity-negative ok`) |
| `gen-check` with a wrong expected value | 1 |
| `compile.ss --check` with a wrong value, `cp0` off | 1 |
| S2 `bench.ss` with `M2_WRONG=1` on the `cp0`-off object | 1 (`H kern-negative ok`) |
| no `BOOT_DIR`, or a relative one | 2 (`H boot-negative ok`) |
| `S6_CP0=bad` in `settings.ss` | 2 (by hand) |
| `runhs`: CString not the `cp0`-off bytes (wrapper not applied) | 2 |

## Method

- **Capture.** One `vhc-backend compile --level 3 --dump-scheme
  --timings` of the 11, from the repo root. A module's dump comes
  before its `timing` lines, so awk splits stdout into
  `cap/dump/SHORT.ss` (dots become `-`). 12.2 s wall, 2.24 GiB RSS
  (`s6.capture-*`), 52 MiB of dumps (`s6.size.*.dump`; Classes 44
  MiB). The dump's printing is in the driver timer.
- **Read back.** `read` of the Classes dump: 243 ms CPU, 98 MiB peak
  (step-1 probe, one run by hand, not a row). Under the 3 s line, so
  no fasl, and m2-bench's `compile.ss` is unchanged.
- **Identity.** Each dump, compiled by `compile.ss` (l3, `cp0`
  default, trip 8) against `build/obj` (the runtime `vhc-backend`
  used), gives `vhc-backend`'s `.so` byte for byte
  (`s6.check.M.so-identical` = 1 for all 11). So `read` loses
  nothing. The check can fail: CString with `cp0` off differs. T04:
  load the product objects with libdirs `.::build/obj:build/gen`;
  against `rt-l2` they fail ("different compilation instance").
- **Compile.** `compile.ss compile`, one fresh process per run, 3
  runs, median, min and max. Decisions use `-cpu`.
- **Round by round.** The chez, gen, load, rtd, scale and backend
  groups run run 1 of every config, then run 2, then run 3 (`H
  GROUP-round-load.N`: the load at each round's start). Not `kern`
  (one bench process per config, with its own rounds inside) nor
  `pass` (one process per config). In the first two full runs each config's 3 runs
  were back to back, and both runs had a slow spell over the 3
  processes of one config: run 2 over Classes at `l3.cp0def.trip8`
  (4926 [3792–5522] ms against 3190 at trip64), run 1 over Types and
  Classes at the same config. Same allocation, GC count and peak;
  more user CPU in both mutator and GC: the machine, not the work.
  Both spells hit the third config of the group: a power or thermal
  limit is possible; the cause is not known. Now a spell hits one run
  of several configs, and the median drops it (e.g. the chez re-run:
  Types `l3.cp0off.trip8` max 2745 against a median of 1758).
- **Chunks.** `compile-to-port` compiles each top-level form
  separately, and the defines of the dump's top-level `let-syntax`
  body are top-level forms: about 2 chunks per define
  (`s6.pass.M.chunks` and `s6.size.M.forms`: Types 29,098 chunks for
  14,554 defines, Classes 16,360 for 8,179, Tuple 5,724 for 2,925). A
  gen-program module is one `library` form: 3 chunks.
- **Scale.** `prep.ss slice` cuts Classes into its first 1000, 2000,
  4000 and all 8,179 defines, and the defines after the first 4000
  alone. If the cost adds up per define, the suffix alone costs what
  the whole module costs more than its first 4000 defines.
- **Pass timing.** `#%$enable-pass-timing`. Chez 10.4.1 times the
  cpnanopass and register allocator passes too: `back` sums them.
  Timing costs 1.2× to 1.9× a plain compile (`total` against the
  chez row: Classes 3960 / 3185 ms = 1.24×, Types 1.72×, Tuple
  1.88×), so pass rows are shares.
- **cp0.** `run-cp0`: default `(cp0 (cp0 x))` (cp0 and cptypes
  twice); once `(cp0 x)`; off `x` (no cptypes either).
- **Trip.** Chez's default is 8 MiB (`H trip-default-bytes 8388608`):
  the axis is 8 / 64 MiB.
- **Settings in the driver.** A wrapper (`s6_wrapper`, in
  SCRATCH/bin) runs every `--script` through `settings.ss`.
  `write-object!` sets `optimize-level` only, so the global `run-cp0`
  and trip hold. No product change.
- **runhs.** `tools/run-check.ss` on the real scheme, with `SCHEME` =
  the wrapper and `S6_CP0=off`: the 11 and the 6 programs at -O0 and
  -O1 are compiled with `cp0` off. That is more than a rule keyed on
  -O0 would cover.
- **Kernels.** S2's committed baselines (dispatch eqchain, force
  base, calls base) and S3's (fast, slow, op, float base), compiled
  at each `cp0` with their `--check`, always fresh. S2: N = 10^7
  (10^6 with `cp0` off), 5 rounds. S3: its full sizes, 5 rounds
  (`--quick`: max 256 (n/30), 2 rounds). S2's `S2Calls` baseline predates
  T01d/T01e (S2's `regen.sh` drift); S3's `regen.sh` matches.
- **`%rtd`.** `memo`: the transformer caches `make-con-rtd` by uid.
  `hoist`: one `let-syntax` identifier macro per distinct uid. Both
  keep a quoted rtd in the code; their `.so` is base's, byte for byte
  (else exit 1).
- Results are from the reference run, relative only (D117). Modules
  under 20 ms are noise. Gaps inside the min/max ranges decide nothing.

## Result (`reference.tsv`)

The numbers are from `reference.tsv`: the human's run on a pinned
machine (2026-12-01, commit d0bd179, cpu 0; see "Reference run").
One full run, all groups. Load was higher than for S2 and S3 (0.6):
1.4 at the start and 1.4–2.0 at the round starts (backend group
2.0), so the backend total (9.47 s) is probably a bit high against
the numbers run's 8.94 s (load 1.4–1.6). `sandbox.tsv` is the first
run (merged from several runs, `H merged`); where the two differ in a
way that matters the text says "sandbox". Most medians moved under 3%.

**Chez phase alone** (l3, `cp0` default, trip 8, `-cpu`):

| module | ms | range | peak heap | `.so` |
|---|---|---|---|---|
| Classes | 3158 | 3152–3161 | 479 MiB | 11.0 MiB |
| Types | 1730 | 1727–1750 | 257 MiB | 13.6 MiB |
| Tuple | 287 | 286–294 | 90 MiB | 2.5 MiB |
| the other 8 | 1–11 each | | | |
| the 11 | 5204 | 5193–5235 | 479 MiB (max) | 27.3 MiB |

- Level 2: the 11 take 8201 ms (1.58×).
- In `vhc-backend` (`s6.backend.*.cp0def.trip8`): chez phase 5417 ms
  (Classes 3270) of a 9474 ms total (read 2973, lower 574, codegen
  384), RSS 2.47 GiB. (The backend group ran at load 2.0.)
- Passes, Classes (with timing): back 56%, cp0 + cptypes 12%, expand
  7%, pfasl 7%, remainder 16%.

**cp0** (`-cpu`, l3, trip 8):

| | the 11 | saving | Classes | Types | Tuple | Classes peak |
|---|---|---|---|---|---|---|
| default | 5204 | — | 3158 | 1730 | 287 | 479 MiB |
| once | 5024 | 3.5% (2.4–5.1) | 3028 | 1688 | 281 | 483 MiB |
| off | 6701 | −29% (−30 to −28) | 4652 | 1732 | 295 | 738 MiB |

- The −29% is all Classes (+47%). On the other 10 `cp0` off costs
  the same: Types 1732 against 1730, Tuple 295 against 287 (the 8
  small ones are noise). In the `--quick` run of the 10 it even saved
  5% (one run).
- Why Classes is slower without cp0: more allocation and GC, mostly
  in the passes after cp0. Allocation 6.3 → 9.4 GiB (`-alloc`), GC
  1016 → 2135 ms (`-gc`) of the 1494 ms more; in the pass rows,
  `back` allocates 4.5 → 8.8 GiB and its GC goes 643 → 1152 ms, and
  `remainder`'s GC 107 → 717 ms. The `.so` is only 16% bigger.
- At trip 64: once 3.6%, off −23%. once's ranges are disjoint from
  the default's, but the gain is small and not reproducible in the
  sandbox (run 1, trip 64: −2.2%).
- gen-30000 (one library form): off saves 25% (24–31), once 25%
  (24–29). Sandbox: off 18% (one slow run: worst −16%), once 27%;
  run 2: 23%, 25%. Only there does skipping cp0 help.
- In the driver: chez 6599 ms with off against 5417; Types and Tuple
  the same, Classes 4513 against 3270. Codegen (640 against 384 ms)
  and lower (650 against 574) also take more with off, though cp0
  is not in them: likely GC timing. So `s6.backend.the11.total.cp0off`
  (10,874 ms) overstates the Chez part.
- `.so` of the 11: 29.3 MiB off against 27.3.

**cp0 at run time:**
- S2 kernels geomean 3.12× slower with off (sandbox 3.09×, run 1:
  3.08×), bytes per iteration summed 1617 → 3073. S3: 1.78×
  (sandbox 1.76×, run 1: 1.77×), 2088 → 16,516 bytes. Once: 1.00×
  for both.
- Examples (ns): K20 dispatch eqchain 3.32 → 18.57 (0 → 80 bytes);
  `whnf` on a value 0.97 → 2.71; knights 122 → 329; Mandelbrot
  (`Double#`) 4.0 → 14.8.
- Load of the 11 (l3): 175 ms off against 164; retained 86 against
  56 MiB; process RSS 117 against 87 MiB.
- `tests/run/hs` with `cp0` off: 12 of 12 ok, peak RSS 2147 MiB.
  Generated code does not depend on cp0 for its meaning.

**Trip** (`vhc-backend`, `cp0` default):
- trip 64 (sandbox): total 9358 ms against 9194: 1.8% worse (0.2–3.0%
  over the ranges; run 2, back to back: 1.8%). RSS 2.79 GiB against
  2.47 (+13%).
- Reference run: total 9476 ms against 9474 (0.0%, from 6.7% worse
  to 4.7% better over the ranges: overlapping, no difference). RSS 2.79
  GiB
  against 2.47 (+13%). The Chez default stays.
- One noisier sandbox run (rerun3b, load up to 3.2) gave trip 64 1.1%
  better with overlapping ranges: no stable gain either way.
- Chez alone: the 11 take 5210 ms at trip 64 against 5204 (sandbox
  5257 against 5260).

**Scaling:**
- Over a module the cost adds up per define. Classes' defines after
  the first 4000, compiled alone: 1444 ms; the whole module minus its
  first 4000 defines: 3214 − 1832 = 1382 ms. Ratio 1.04 (0.89–1.27;
  a wide range, from the whole-module run's) in CPU, 1.00 in
  allocation (`s6.scale.Classes.suffix-ratio`). Sandbox: 1.01
  (0.98–1.07).
- Prefixes of 1000, 2000, 4000 and all defines: 331, 684, 1832, 3214
  ms (allocation 0.61, 1.24, 3.42, 6.31 GiB). Later defines are
  bigger in object code and cost more per pair of dump. From a
  review probe, not rows: about 250 ms per MB of `.so` in each slice,
  and 0.53, 0.63, 2.15, 2.62 ms per 1000 pairs for defines 0–1000,
  1000–2000, 2000–4000, 4000–8179.
- Per 1000 pairs of dump: Types 5.4 ms, Tuple 4.8, Classes 1.44. Per
  1000 defines: Tuple 98, Types 119, Classes 386 ms. The modules have
  different shapes, so these say little about scaling; the slices
  above do.
- Inside one form the cost grows faster than its size: gen modules
  take 23–28× per 10× functions at `cp0` default and once (sandbox
  18–30×); 3000 → 30000 is 28.2× at default (sandbox 27.9×, run 2:
  26.9×), 33.0× with `cp0` off (sandbox 35.6×).

**`%rtd`** (Classes: 92,970 uses, 87 distinct):
- Classes: base 3165 ms, memo 3162, hoist 3277 (all overlap; hoist
  is 3.5% slower, with a wide range 3130–3346). Sandbox: base 3208,
  memo 3199 (overlap), hoist 3179 (−0.9%, disjoint).
- Types: base 1741, memo 1729, hoist 1741 (all overlap). Run 2 had
  Types hoist −1.8% with disjoint ranges: not reproducible.
- No gain anywhere, far under the 10% line.

**Orientation** (H3 is gated at M5, D188 (7)): GHC's Code generation
per module of group B: median 28 ms, p90 145 ms, max 1.15 s (734
modules); Code generation' 53.4 s. No common input, so no ratio.

## Decides

Thresholds are the coordinator's calls (2026-12-01).

- **Trip:** 64 MiB if the driver total at trip 64 is ≤ 0.97× trip 8
  (disjoint ranges) and RSS grows ≤ 5%. Result: 0.0% (from 6.7% worse to
  4.7% better,
  overlapping, no difference; sandbox 1.8% worse), +13% RSS.
  **Keep Chez's default.** §9.1 says so; D39 is amended.
- **cp0 at -O0:** off if it saves ≥ 25% (disjoint) and the programs
  pass; else once if it saves ≥ 15% at ≤ 1.1× run time; else keep.
  Result: off −29% (all Classes; the other 10 the same), once 3.5%
  (not reproducible in the sandbox). **cp0 runs at every level.** §1.2
  says so. Off or
  once would have collided with §1.2 (-O0 as M's reference); that
  does not arise.
- **H3's fallback** "skip cp0" stays in §2.1, with a note: no gain on
  the 11 (Classes +47%, the other 10 neutral), 25% on one big
  library form (sandbox 18–23%). Coordinator's call: H3 is gated at M5,
  nothing about
  it is decided now, so no stop-and-ask.
- **T03b:** not triggered (neither rule fires).
- **`%rtd`:** a follow-up task (T03c in the T03 plan, never added to
  the stage) only if ≥ 10% of Classes' `-cpu` (disjoint). Under 1%:
  **carried, §14 item 38**.
- **Stop rule 2** (both savings under 10%): does not fire (gen-30000:
  25%; sandbox 18–23%). Coordinator's call: not a stop. Skipping cp0 is
  neutral on
  10 modules, worse on Classes, better on one big form.
- **Stop rule 3** (gen 3000 → 30000 over 15×): 28.2×. Coordinator's
  call: not a stop. Over a module the cost adds up per define (scale
  rows); gen-program's module is one `library` form, and codegen
  emits one chunk per define. A single huge Haskell binding is one
  form: §14 item 39.
- **Level 2 vs 3:** 1.58× compile, the debug mode's cost. Decides
  nothing.

## Known limits

- gen-program's module is a plain `library` (no records, no `%rtd`):
  D182 continuity, not the shape of generated code.
- Inside one form, cost grows faster than size (gen). A single huge
  Haskell binding (a big derived instance, a big literal table) is
  one form and would pay that: §14 item 39.
- Pass timing costs 1.2× to 1.9×: pass rows are shares.
- S2's `S2Calls` baseline predates T01d/T01e.
- `s6_capture` wipes OUT only if OUT is empty or has its
  `.s6-capture` mark: a SCRATCH from before that mark (before this
  task's fix round) makes `run.sh` exit 2. Use a new SCRATCH.
- The full run is about 21 min.
- The guard also watches the repo and the main checkout's `build/`
  and `vhc/`: any edit there during a run trips it (exit 2, rows
  still printed).

## Reference run

The reference run is in `reference.tsv` (2026-12-01, commit d0bd179,
pinned to cpu 0). Command (`$R` is an absolute dir outside the repo:
the guard fails a run if a repo file is newer than its start; `$B` is
the main checkout's `build/boot`). `make build` and `make plugin` must
be done in the checkout `run.sh` runs from (it needs
`build/.toolchain` there), as well as in the one that makes `$B`:

    BOOT_DIR=$B BENCH_CPU=0 timeout 3600 sh spikes/s6-compile/run.sh $SCHEME $R/s6 > $R/s6.tsv
    cp $R/s6.tsv spikes/s6-compile/reference.tsv

## M2 numbers (S06.T04)

What the product does on the 11 today: `vhc-backend`'s phases, memory,
sizes, load time, and Classes' Core read with a fasl round trip (§14
items 10 and 22). No settings changed, no product change.

    BOOT_DIR=/abs/boot BENCH_CPU=0 timeout 900 sh spikes/s6-compile/numbers.sh [--quick] SCHEME SCRATCH

- Same rules as `run.sh` (SCRATCH, BOOT_DIR, `make build`, guard).
- Full run: 3 rounds, about 3.5 min (`H wall`), peak RSS 2.47 GiB
  (the one-process run). `--quick`: the 10, 1 round, Tuple as the read
  probe, about 7 s.
- `S6_RUNS`: rounds. A round runs every measure once (the 11 in one
  process, each module alone, the load, the read and fasl probes);
  the rounds are merged. Not processes per config, as in `run.sh`.

### Rows

| row | spec | what |
|---|---|---|
| `m2.PHASE.M`, PHASE in `read lower codegen chez iface driver` | §4, §9.1 | `vhc-backend compile --timings` of the 11 in one process, as run-check does: CPU ms |
| `m2.PHASE.the11` | §4 | the `timing-total` lines (they also count the span that reads the headers) |
| `m2.total.M`, `m2.total.the11` and `-proc-wall`, `-proc-cpu`, `-rss` | §4 | sum of the phases; the process |
| `m2.rss.M` (KiB), `m2.own.total.M` and `-proc-wall`, `-proc-cpu` | §4 | M alone in its own `vhc-backend` process, `--iface-dir` = the earlier modules' outputs, in compile order |
| `m2.check.M.own-identical` | — | the own run's `.so` = the one run's (1/0) |
| `m2.size.{so,vbi,vcore}.M`, `.the11` | §14 items 10, 22 | file sizes (bytes) |
| `m2.load.M`, `.the11` and `-cpu`, `-alloc`, `-retained`; `m2.load.the11-proc-*`, `-rss` | §4 | load of the one run's objects, in compile order, against `build/obj` |
| `m2.read.Classes.{bytes,hash,decode,parse,all}` and `-wall`, `-alloc`, `-gc`, `-gc-count`, `-peak`; `.all-size` | §14 items 10, 22 | `read-core`'s steps, timed one by one; `all` is `read-core` in one call |
| `m2.fasl.Classes.{write,read}.{cmpon,cmpoff}` (same suffixes), `.read.CMP-size`, `.size.CMP` | §14 item 10 | `fasl-write` of the value to a file, `fasl-read` back, same process; `fasl-compressed` on (`H fasl-compress`: lz4) or off |
| `m2.fasl.Classes.fresh-read.CMP` (same suffixes), `m2.fasl.Classes.fresh.CMP.process-*` | §14 item 10 | a fresh process reads the fasl file first, then runs `read-core` and compares |
| `m2.fasl.Classes.{hit-hash,hit-key,miss}.CMP` (ms), `.{speedup-hash,speedup-key}.CMP` (x) | §14 item 10 | derived from the medians: a cache keyed by the `.vcore`'s hash (bytes + hash + fresh read), a cache with a free key (fresh read only; such a key is not measured), a miss (`read-core` + write) |
| `m2.check.fasl.Classes.{equal,fresh-equal}.CMP`, `m2.check.deep-equal.negative` | — | the round trips give an equal tree; the walk sees a one-char change |
| `m2.read.Classes.process-proc-*`, `-rss` | — | the `core-read.ss` process |

Every time row has memory rows: the phase rows point to `m2.rss.M`
(own process) and `m2.total.the11-rss`; the others have `-alloc`,
`-gc`, `-peak` or `-retained`, and a process row; the derived cache
rows point to the rows they sum.

Negative tests:

| case | result |
|---|---|
| the equality walk on two parses of CString's text, one with a letter changed near the end | must say "differ", else exit 1 (`m2.check.deep-equal.negative`) |
| an own run's `.so` not the one run's | exit 1 |
| no `BOOT_DIR` | exit 2 (by hand) |

### Method

- **Rounds.** Each round runs, in turn: the 11 in one process, each
  module in its own process, the load, the read and fasl probe, then
  the two fresh fasl reads. 3 rounds, then median, min and max per
  row. One heavy process at a time. `H round-load.N`: the load at
  each round's start.
- **One run.** `s6_capture` (lib.sh): `vhc-backend compile --level 3
  --timings --out OBJ` and the 11 `.vcore` files, as run-check does
  (level 3 is the default).
- **Own run.** One `vhc-backend` per module, in the one run's compile
  order, with `--iface-dir` set to a dir holding the earlier modules'
  `.so` and `.vbi`. It gives the same `.so` bytes as the one run.
- **Read split.** The read timer covers the bytes, the hash, the
  UTF-8 decode and the parse in one phase (Note [Timer clock] in
  `vhc/backend/timing.sls`). `core-read.ss` calls the same four
  functions `read-core` calls (`read-file->bytevector`, `fnv1a-64`,
  `bytevector->string/strict`, `read-core-text`), each timed after a
  full collect, against the product objects (bin/launch.ss's
  libdirs; it exits 2 if a library came from source). Then
  `read-core` in one call. No product change.
- **Fasl.** In the probe's process: `fasl-write` of `read-core`'s
  value to a file, then `fasl-read`. Then, per file, a fresh process
  reads it first (nothing else in the heap), then runs `read-core` and
  compares. The value is YCHR records with nongenerative rtds, so the
  record types read back are the same (eq), in both cases.
  `core-read.ss` checks the trees are equal with its own walk (pairs,
  vectors, strings, bytevectors, records field by field; the rest
  `eqv?`, so an object it can't walk counts as a difference).
- **Cache rows.** Option A, as the human chose it (goal-draft gap
  12), keys the cache by the `.vcore`'s hash: a hit still reads the
  bytes and hashes them. `hit-hash` adds those two medians to the fresh
  read. `hit-key` is the fresh read alone, for a key that costs
  nothing (mtime, say): such a key is not measured.
- **Load.** `load-each.ss`: `load-runtime!`, then each `.so` after a
  full collect. `-retained` uses `bytes-allocated`, not
  `current-memory-bytes` as `compile.ss load` does (that one counts
  whole segments and gave the same number for unrelated loads).
- **Memory.** Compare RSS with RSS. Chez's `maximum-memory-bytes`
  (the `-peak` rows) can be above the process's RSS (the read's
  decode step: 2.46 GiB of it, in a process of 2.31 GiB RSS), so the
  `-peak` rows only compare steps with each other.
- Results are from the reference run, relative only (D117).

### Result (`numbers-reference.tsv`)

The numbers are from `numbers-reference.tsv`: the human's run on a
pinned machine (2026-12-02, commit d0bd179, cpu 0, load 1.4–1.6 at
the round starts; see "Reference run"). The total for the 11 is 8.94 s
(CPU, in one process; 9.03 s for the whole process). The sandbox runs
of the same measure gave 9.2–9.9 s: 9.19 s (D223's backend group),
9.27 and 9.87 s (two earlier T04 runs, not committed; the 9.87 s one
at load 1.7–1.8, every phase 3–10% slower), 9.16 s in `numbers.tsv`.
The reference run is a bit under that range (2–3% under the sandbox
`numbers.tsv`, which it mostly follows); the spread is likely the
machine. Within a run the ranges are tight (Classes total 6338–6377
ms here).

**Phases**, CPU ms, one process for the 11:

| module | read | lower | codegen | chez | iface | total | own RSS |
|---|---|---|---|---|---|---|---|
| Classes | 2591 | 283 | 280 | 3177 | 15 | 6353 | 2.03 GiB |
| Types | 143 | 209 | 57 | 1716 | 8 | 2133 | 281 MiB |
| Tuple | 38 | 46 | 14 | 290 | 5 | 390 | 109 MiB |
| the other 8 | ≤ 1.1 each | | | ≤ 11 each | | ≤ 14 each | 47–51 MiB |
| the 11 | 2778 (31%) | 550 (6%) | 356 (4%) | 5210 (58%) | 30 | 8945 | 2.49 GiB (one process) |

- driver: 2 ms for the 11.
- Classes is 71% of the total and 93% of the read.
- Alone, Classes takes 2.03 GiB RSS, 81% of the one process's 2.49
  GiB. Chez's compile of Classes alone (T03, `compile.ss` on the
  dump) takes 475 MiB RSS (`s6.chez.Classes.l3.cp0def.trip8-rss`). So
  the read, not Chez's compile, sets Classes' memory. The small
  modules take about 50 MiB each: the process's base.

**Sizes and load:**

| module | `.vcore` | `.so` | `.vbi` | load | load retained |
|---|---|---|---|---|---|
| Classes | 99.6 MiB | 11.0 MiB | 41.7 KiB | 56 ms | 15.3 MiB |
| Types | 6.6 MiB | 13.6 MiB | 50.5 KiB | 80 ms | 13.1 MiB |
| Tuple | 1.9 MiB | 2.5 MiB | 17.0 KiB | 15 ms | 2.5 MiB |
| the 11 | 108.4 MiB | 27.3 MiB | 118 KiB | 153 ms | 30.7 MiB |

The other 8 load in under 0.4 ms each. The load process: 76 MiB RSS.

**Classes' read**, split (CPU ms):

| step | ms | share | allocated | GC |
|---|---|---|---|---|
| bytes | 79 | 3% | 201 MiB | 63 ms |
| hash | 416 | 16% | 0 | 0 |
| decode | 798 | 32% | 1.17 GiB | 541 ms |
| parse | 1239 | 49% | 684 MiB | 448 ms |
| sum | 2533 | | | |
| `read-core` | 2523 | | 2.03 GiB | 1050 ms |

- The value read is 275 MiB (`compute-size`).
- 42% of the read is GC (1050 of 2523 ms).

**Fasl round trip** of that value (§14 item 10):

| | write | read, same process | read, fresh process | file |
|---|---|---|---|---|
| compressed (lz4) | 6323 ms | 426 ms | 464 ms | 1.2 MiB |
| not compressed | 6323 ms | 422 ms | 464 ms | 70.9 MiB |

- Equal after the round trip, in the same process and in a fresh one
  (`m2.check.fasl.Classes.{equal,fresh-equal}.*` = 1).
- In a fresh process, 60% of the read is one collection (279 of 464
  ms, `-gc-count` 1).
- Write: 2.5× a `read-core`, 1.47 GiB of `maximum-memory-bytes`. Why it
  is that slow is not measured (fasl-write walks the graph for
  sharing: a guess).
- Compressed, the file is 81× smaller than the `.vcore` and reads as
  fast. The value repeats a lot (§14 item 22).

**A cache of read Core** (option A), from those rows:

| case | ms | against `read-core` (2523) |
|---|---|---|
| hit, keyed by the `.vcore`'s hash (bytes + hash + read) | 959 | 2.6× faster |
| hit, with a free key (not measured) | 464 | 5.4× faster |
| miss (`read-core` + write) | 8847 | 3.5× slower |

### Decides

Nothing now. The human's call (2026-11-26) was option A: no Core
format change in M2, the read measured here (S06). At M3, with
`base`'s full compile, decide B or C (a per-file name table, shared
types) and whether to build the fasl cache. §14 items 10 and 22 stay
open until then. D224 records the numbers.

### Reference run

The reference run is in `numbers-reference.tsv` (2026-12-02, commit
d0bd179, pinned to cpu 0). Command (`$R` and `$B` as in "Reference
run" above):

    BOOT_DIR=$B BENCH_CPU=0 timeout 900 sh spikes/s6-compile/numbers.sh $SCHEME $R/num > $R/numbers.tsv
    cp $R/numbers.tsv spikes/s6-compile/numbers-reference.tsv

## M3: expand on the trunk store (S07.T07)

How much of Chez's compile is `expand`, on the heaviest modules of
the trunk store, and how many `(%rtd …)` uses they have (§14 item 38,
D223, D259). No product change.

    BOOT_DIR=/abs/boot TRUNK_OBJ=/abs/trunk-obj BENCH_CPU=0 T07_RUNS=3 timeout 900 sh spikes/s6-compile/m3-expand.sh [--quick] SCHEME SCRATCH

- Same rules as `run.sh` (SCRATCH, `make build`, guard). `BOOT_DIR`:
  the boot store (read only); it has `core/ghc-internal` and
  `core/base-4.22.0.0-2cc2`. `TRUNK_OBJ`: the trunk objects (read
  only), for `--iface-dir`: a module's imports need their `.vbi`.
  A worktree has no `build/boot`: use the main checkout's.
- Modules (full): `ghc-internal` Classes, TH.Syntax, Types, TH.Lift,
  Data.Data, and `base` GHC.RTS.Flags, Data.Complex. `--quick`:
  TH.Lift and GHC.RTS.Flags, 1 run, about 15 s. Classes' capture
  peaks at about 2.5 GB.
- `T07_RUNS`: `passes.ss` processes per module (default 3, `--quick`
  1), one round at a time, merged (median, min, max).

### Method

1. Per module, one `vhc-backend compile --level 3 --dump-scheme
   --timings --iface-dir TRUNK_OBJ` run: the dump (the stdout minus
   the timing lines) and the backend's `chez` phase.
2. `prep.ss sizes` on the dump: `%rtd` uses and distinct uids.
3. `passes.ss --level 3 --cp0 default` on the dump, against the repo's
   `build/obj`: Chez's pass timing (`#%$enable-pass-timing`). One
   fresh process per module and round.
4. Expand share = median `expand` / median `total` of those runs.

Pass timing made the M2 compiles 1.2× to 1.9× slower (Method, above).
Here it looks like about 1×: the timed total is close to the untimed
`vhc-backend` `chez` phase (M3 full run, `m3-expand.tsv`: Classes 3980
timed against 3961 ms untimed, Types 2950 against 3007). To not lean on that, each module
gets both shares: expand / timed total, and expand / the untimed
backend `chez` row (`s6.m3.backend.SHORT.chez`, which also includes
the vfasl conversion since D257, so it can only make the share
smaller). The ceiling is the highest of both.

### Rows

Tags have no dot in SHORT (`Classes`, `TH-Syntax`, `Types`,
`TH-Lift`, `Data-Data`, `base-RTS-Flags`, `base-Complex`).

| tag | what |
|---|---|
| `s6.m3.size.SHORT.{forms,rtd-uses,rtd-distinct}` | defines; `%rtd` uses; distinct uids |
| `s6.m3.backend.SHORT.chez` | `vhc-backend`'s `chez` phase, CPU ms |
| `s6.m3.pass.SHORT.{expand,total}.l3` | Chez pass CPU ms, pass timing on |
| `s6.m3.expand-share.SHORT` | expand / timed total, % |
| `s6.m3.expand-share-untimed.SHORT` | expand / backend `chez` row (no pass timing), % |
| `s6.m3.expand-share.set` | sum of expand / sum of total, % |
| `s6.m3.cache-ceiling.max` | the highest of both shares: the most caching by uid can save |

### Result

Full run (the coordinator's, pinned, `m3-expand.tsv`):

| module | expand ms | total ms | expand share | `%rtd` uses / distinct |
|---|---|---|---|---|
| Classes | 277.9 | 3979.8 | 6.98% (7.02% untimed) | 92,970 / 87 |
| TH.Syntax | 104.3 | 2787.5 | 3.74% (3.37%) | 10,267 / 223 |
| Types | 99.7 | 2949.6 | 3.38% (3.31%) | 7,420 / 16 |
| TH.Lift | 54.6 | 2132.8 | 2.56% (2.62%) | 1,288 / 210 |
| Data.Data | 24.3 | 965.2 | 2.52% (2.61%) | 729 / 36 |
| base GHC.RTS.Flags | 12.7 | 419.0 | 3.03% (3.38%) | 3,067 / 35 |
| base Data.Complex | 9.7 | 394.4 | 2.46% (2.65%) | 614 / 28 |

Medians of 3 runs (2026-12-10, load 1.0, a fresh trunk build); the share
in brackets is over the untimed backend `chez` row. The set share is
4.28%. Classes' 92,970 / 87 is the same as at M2.

### Decides

Caching the rtd by uid gives the same `.so` (D223), so it can save at
most part of expand. The highest expand share is 7.02% (Classes, untimed; `cache-ceiling.max`),
under the 10% bar: not tried. Whole trunk build
(`build/trunk-build/modules.tsv`): `chez` is 30.6 s of the 42.1 s
module phases (73%; `ghc-internal` 27.3 s), of the `modules.tsv` of the
trunk build of 2026-12-10 (the sum of the phases, not of the CPU of the
whole build; D252 has `chez` at about 65% of the build's CPU). So
expand is about 2 to 5% of the module phases, 1.6 to 4.6% of the build's
CPU on the D252 figure. Carried to M5 (§14 item 38, D259): look again if a
module's expand share passes 10%. Stop if Classes' `%rtd` counts are
not 92,970 / 87: caching would then be a codegen change.
