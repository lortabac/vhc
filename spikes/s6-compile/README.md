# Spike S6: Chez compile time on generated code (S06.T03)

How long Chez takes to compile VHC's generated Scheme, and what two
settings change: `cp0` (off, once, default) and `collect-trip-bytes`
(8 or 64 MiB). Also what `cp0` off costs at run time. Not in the
build, not in ci.

    BOOT_DIR=/abs/boot BENCH_CPU=0 timeout 1800 sh spikes/s6-compile/run.sh [--quick] SCHEME SCRATCH

- SCRATCH: absolute, outside the repo; we write only there.
- BOOT_DIR is read only: the 11 `.vcore` files of `ghc-internal`.
- Needs `make build`: `bin/vhc-backend` and `build/obj` are used read
  only. The `runhs` group also needs GHC and `build/plugin`.
- `--quick`: the 10 modules (no Classes), fewer configs, 1 run each.
  About 45 s once `rt-l2` is built.
- Full run: about 21 min (estimate: the full runs took 20 and 21 min
  before the scale group, which adds about 35 s), peak RSS 2.79 GiB
  (`backend`).
- `S6_GROUPS`: groups from `chez gen load pass rtd scale backend
  runhs kern`. `S6_RUNS`: processes per config.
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
| `s6.kern.ORIGTAG.CP0` and suffixes | §1.2 | S2 and S3 baselines compiled at each `cp0`, timed by their own `bench.ss` |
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
  (`--quick`: / 30, 2 rounds). S2's `S2Calls` baseline predates
  T01d/T01e (S2's `regen.sh` drift); S3's `regen.sh` matches.
- **`%rtd`.** `memo`: the transformer caches `make-con-rtd` by uid.
  `hoist`: one `let-syntax` identifier macro per distinct uid. Both
  keep a quoted rtd in the code; their `.so` is base's, byte for byte
  (else exit 1).
- Sandbox numbers, relative only (D117). Modules under 20 ms are
  noise. Gaps inside the min/max ranges decide nothing.

## Result (sandbox)

`sandbox.tsv` (`H merged` says which rows come from where):
- full run 2 (2026-12-01, load 1.3–1.6, `H date` etc.): capture,
  sizes, identity, pass, kern;
- a chez-only re-run, round by round (`H chez-rerun.*`, load
  0.9–2.3): `s6.chez.<module>`;
- re-runs after all groups went round by round: load (`H
  rerun3a.*`, load 1.4–2.9), gen and runhs (`H rerun3b.*`, load
  1.8–2.6), scale (`H rerun3c.*`, load 1.6–1.7), rtd and backend (`H
  rerun3d.*`, load 1.1–1.5). rerun3a's guard tripped on an edit of
  `docs/spec.md` while it ran; its rows are not affected. rerun3b's
  rtd and backend rows are not used: its backend round 2 started at
  load 3.2.
- Derived rows recomputed by `derive.ss` from the merged rows.

Run 1 (load 2.7) is in the text where it differs.

**Chez phase alone** (l3, `cp0` default, trip 8, `-cpu`):

| module | ms | range | peak heap | `.so` |
|---|---|---|---|---|
| Classes | 3185 | 3149–3232 | 479 MiB | 11.0 MiB |
| Types | 1761 | 1748–1811 | 257 MiB | 13.6 MiB |
| Tuple | 287 | 284–288 | 90 MiB | 2.5 MiB |
| the other 8 | 1–10 each | | | |
| the 11 | 5260 | 5208–5368 | 479 MiB (max) | 27.3 MiB |

- Level 2: the 11 take 8400 ms (1.60×).
- In `vhc-backend` (`s6.backend.*.cp0def.trip8`): chez phase 5319 ms
  (Classes 3287) of a 9194 ms total (read 2912, lower 557, codegen
  374), RSS 2.47 GiB.
- Passes, Classes (with timing): back 56%, cp0 + cptypes 13%, expand
  7%, pfasl 7%, remainder 16%.

**cp0** (`-cpu`, l3, trip 8):

| | the 11 | saving | Classes | Types | Tuple | Classes peak |
|---|---|---|---|---|---|---|
| default | 5260 | — | 3185 | 1761 | 287 | 479 MiB |
| once | 5121 | 2.6% (0.7–6.2) | 3107 | 1704 | 284 | 483 MiB |
| off | 6796 | −29% (−53 to −25) | 4722 | 1758 | 296 | 738 MiB |

- The −29% is all Classes (+48%). On the other 10 `cp0` off costs
  the same: Types 1758 against 1761, Tuple 296 against 287 (the 8
  small ones are noise). In the `--quick` run of the 10 it even saved
  5% (one run).
- Why Classes is slower without cp0: more allocation and GC, mostly
  in the passes after cp0. Allocation 6.3 → 9.4 GiB (`-alloc`), GC
  1033 → 2170 ms (`-gc`) of the 1537 ms more; in the pass rows,
  `back` allocates 4.5 → 8.8 GiB and its GC goes 635 → 1156 ms, and
  `remainder`'s GC 90 → 732 ms. The `.so` is only 16% bigger.
- At trip 64: once 3.6%, off −22%. once's ranges are disjoint from
  the default's in the sandbox, but the gain is not reproducible (run
  1, trip 64: −2.2%).
- gen-30000 (one library form): off saves 18% (one slow run: worst
  −16%), once 27%; run 2: 23%, 25%. Only there does skipping cp0
  help.
- In the driver: chez 6593 ms with off against 5319; Types and Tuple
  the same, Classes 4545 against 3287. Codegen (626 against 374 ms)
  and lower (659 against 557) also take more with off, though cp0
  is not in them: likely GC timing. So `s6.backend.the11.total.cp0off`
  (10,676 ms) overstates the Chez part.
- `.so` of the 11: 29.3 MiB off against 27.3.

**cp0 at run time:**
- S2 kernels geomean 3.09× slower with off (run 1: 3.08×), bytes per
  iteration summed 1617 → 3073. S3: 1.76× (run 1: 1.77×), 2088 →
  16,516 bytes. Once: 1.00× for both.
- Examples (ns): K20 dispatch eqchain 3.36 → 18.79 (0 → 80 bytes);
  `whnf` on a value 0.97 → 2.69; knights 122 → 306; Mandelbrot
  (`Double#`) 4.0 → 14.6.
- Load of the 11 (l3): 174 ms off against 166; retained 84 against
  56 MiB; process RSS 116 against 87 MiB.
- `tests/run/hs` with `cp0` off: 12 of 12 ok, peak RSS 2143 MiB.
  Generated code does not depend on cp0 for its meaning.

**Trip** (`vhc-backend`, `cp0` default):
- trip 64: total 9358 ms against 9194: 1.8% worse (0.2–3.0% over the
  ranges; run 2, back to back: 1.8%). RSS 2.79 GiB against 2.47
  (+13%).
- One noisier run (rerun3b, load up to 3.2) gave trip 64 1.1% better
  with overlapping ranges: no stable gain either way.
- Chez alone: the 11 take 5257 ms at trip 64 against 5260.

**Scaling:**
- Over a module the cost adds up per define. Classes' defines after
  the first 4000, compiled alone: 1425 ms; the whole module minus its
  first 4000 defines: 3203 − 1798 = 1405 ms. Ratio 1.01 (0.98–1.07)
  in CPU, 1.00 in allocation (`s6.scale.Classes.suffix-ratio`).
- Prefixes of 1000, 2000, 4000 and all defines: 315, 642, 1798, 3203
  ms (allocation 0.61, 1.24, 3.42, 6.31 GiB). Later defines are
  bigger in object code and cost more per pair of dump. From a
  review probe, not rows: about 250 ms per MB of `.so` in each slice,
  and 0.53, 0.63, 2.15, 2.62 ms per 1000 pairs for defines 0–1000,
  1000–2000, 2000–4000, 4000–8179.
- Per 1000 pairs of dump: Types 5.5 ms, Tuple 4.8, Classes 1.45. Per
  1000 defines: Tuple 98, Types 121, Classes 389 ms. The modules have
  different shapes, so these say little about scaling; the slices
  above do.
- Inside one form the cost grows faster than its size: gen modules
  take 18–30× per 10× functions at `cp0` default and once; 3000 →
  30000 is 27.9× at default (run 2: 26.9×), 35.6× with `cp0` off.

**`%rtd`** (Classes: 92,970 uses, 87 distinct):
- Classes: base 3208 ms, memo 3199 (ranges overlap), hoist 3179
  (−0.9%, disjoint).
- Types: base 1732, memo 1724, hoist 1734 (all overlap). Run 2 had
  Types hoist −1.8% with disjoint ranges: not reproducible.
- All far under the 10% line.

**Orientation** (H3 is gated at M5, D188 (7)): GHC's Code generation
per module of group B: median 28 ms, p90 145 ms, max 1.15 s (734
modules); Code generation' 53.4 s. No common input, so no ratio.

## Decides

Thresholds are the coordinator's calls (2026-12-01).

- **Trip:** 64 MiB if the driver total at trip 64 is ≤ 0.97× trip 8
  (disjoint ranges) and RSS grows ≤ 5%. Result: 1.8% worse, +13%
  RSS. **Keep Chez's default.** §9.1 says so; D39 is amended.
- **cp0 at -O0:** off if it saves ≥ 25% (disjoint) and the programs
  pass; else once if it saves ≥ 15% at ≤ 1.1× run time; else keep.
  Result: off −29% (all Classes; the other 10 the same), once 3% (not
  reproducible). **cp0 runs at every level.** §1.2 says so. Off or
  once would have collided with §1.2 (-O0 as M's reference); that
  does not arise.
- **H3's fallback** "skip cp0" stays in §2.1, with a note: no gain on
  the 11 (Classes +48%, the other 10 neutral), 18–23% on one big
  library form. Coordinator's call: H3 is gated at M5, nothing about
  it is decided now, so no stop-and-ask.
- **T03b:** not triggered (neither rule fires).
- **`%rtd`:** T03c only if ≥ 10% of Classes' `-cpu` (disjoint). Under
  1%: **carried, §14 item 38**.
- **Stop rule 2** (both savings under 10%): does not fire (gen-30000:
  18–23%). Coordinator's call: not a stop. Skipping cp0 is neutral on
  10 modules, worse on Classes, better on one big form.
- **Stop rule 3** (gen 3000 → 30000 over 15×): 27.9×. Coordinator's
  call: not a stop. Over a module the cost adds up per define (scale
  rows); gen-program's module is one `library` form, and codegen
  emits one chunk per define. A single huge Haskell binding is one
  form: §14 item 39.
- **Level 2 vs 3:** 1.60× compile, the debug mode's cost. Decides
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

[After the human's reference run: `reference.tsv`.]
