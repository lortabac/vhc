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
| `numbers.sh` | T04: the M2 numbers ("M2 numbers") |
| `load-each.ss` | T04: loads `.so` files in order, each timed |
| `core-read.ss` | T04: a module's Core read in stages, and a fasl round trip of the value |
| `numbers.tsv` | T04's sandbox run |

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
- **`%rtd`:** a follow-up task (T03c in the T03 plan, never added to
  the stage) only if ≥ 10% of Classes' `-cpu` (disjoint). Under 1%:
  **carried, §14 item 38**.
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

To do by the human on an idle machine (load < 1), in the worktree
after `make build` and `make plugin`:

    BOOT_DIR=/abs/vhc/build/boot BENCH_CPU=0 timeout 3600 sh spikes/s6-compile/run.sh $SCHEME <scratch> > reference.tsv

[After the human's reference run: `reference.tsv`.]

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
- Sandbox numbers, relative only (D117).

### Result (sandbox)

`numbers.tsv`: 2026-12-01, load 0.8–1.4 at the round starts. The total
for the 11 over four runs of the same measure: 9.19 s (D223's backend
group), 9.27 and 9.87 s (two earlier T04 runs, not committed; the
9.87 s one at load 1.7–1.8, every phase 3–10% slower), 9.16 s here.
So 9.2–9.9 s; the spread is likely the machine. Within a run the
ranges are tight (Classes total 6547–6596 ms here).

**Phases**, CPU ms, one process for the 11:

| module | read | lower | codegen | chez | iface | total | own RSS |
|---|---|---|---|---|---|---|---|
| Classes | 2701 | 300 | 297 | 3238 | 18 | 6552 | 2.03 GiB |
| Types | 148 | 220 | 60 | 1743 | 8 | 2171 | 281 MiB |
| Tuple | 39 | 48 | 14 | 288 | 5 | 395 | 108 MiB |
| the other 8 | ≤ 1.2 each | | | ≤ 11 each | | ≤ 14 each | 47–51 MiB |
| the 11 | 2920 (32%) | 566 (6%) | 372 (4%) | 5284 (58%) | 34 | 9164 | 2.47 GiB (one process) |

- driver: 2 ms for the 11.
- Classes is 72% of the total and 93% of the read.
- Alone, Classes takes 2.03 GiB RSS, 82% of the one process's 2.47
  GiB. Chez's compile of Classes alone (T03, `compile.ss` on the
  dump) takes 474 MiB RSS (`s6.chez.Classes.l3.cp0def.trip8-rss`). So
  the read, not Chez's compile, sets Classes' memory. The small
  modules take about 50 MiB each: the process's base.

**Sizes and load:**

| module | `.vcore` | `.so` | `.vbi` | load | load retained |
|---|---|---|---|---|---|
| Classes | 99.6 MiB | 11.0 MiB | 41.7 KiB | 57 ms | 15.3 MiB |
| Types | 6.6 MiB | 13.6 MiB | 50.5 KiB | 81 ms | 13.1 MiB |
| Tuple | 1.9 MiB | 2.5 MiB | 17.0 KiB | 15 ms | 2.5 MiB |
| the 11 | 108.4 MiB | 27.3 MiB | 118 KiB | 155 ms | 30.7 MiB |

The other 8 load in under 0.4 ms each. The load process: 76 MiB RSS.

**Classes' read**, split (CPU ms):

| step | ms | share | allocated | GC |
|---|---|---|---|---|
| bytes | 80 | 3% | 201 MiB | 64 ms |
| hash | 425 | 16% | 0 | 0 |
| decode | 838 | 32% | 1.17 GiB | 567 ms |
| parse | 1266 | 49% | 684 MiB | 454 ms |
| sum | 2610 | | | |
| `read-core` | 2589 | | 2.03 GiB | 1072 ms |

- The value read is 275 MiB (`compute-size`).
- 41% of the read is GC (1072 of 2589 ms).

**Fasl round trip** of that value (§14 item 10):

| | write | read, same process | read, fresh process | file |
|---|---|---|---|---|
| compressed (lz4) | 7090 ms | 435 ms | 475 ms | 1.2 MiB |
| not compressed | 7052 ms | 432 ms | 476 ms | 70.9 MiB |

- Equal after the round trip, in the same process and in a fresh one
  (`m2.check.fasl.Classes.{equal,fresh-equal}.*` = 1).
- In a fresh process, 60% of the read is one collection (286 of 475
  ms, `-gc-count` 1).
- Write: 2.7× a `read-core`, 1.47 GiB of `maximum-memory-bytes`. Why it
  is that slow is not measured (fasl-write walks the graph for
  sharing: a guess).
- Compressed, the file is 81× smaller than the `.vcore` and reads as
  fast. The value repeats a lot (§14 item 22).

**A cache of read Core** (option A), from those rows:

| case | ms | against `read-core` (2589) |
|---|---|---|
| hit, keyed by the `.vcore`'s hash (bytes + hash + read) | 981 | 2.6× faster |
| hit, with a free key (not measured) | 475 | 5.4× faster |
| miss (`read-core` + write) | 9680 | 3.7× slower |

### Decides

Nothing now. The human's call (2026-11-26) was option A: no Core
format change in M2, the read measured here (S06). At M3, with
`base`'s full compile, decide B or C (a per-file name table, shared
types) and whether to build the fasl cache. §14 items 10 and 22 stay
open until then. D224 records the numbers.

### Reference run

To do by the human on an idle machine, after `make build`:

    BOOT_DIR=/abs/vhc/build/boot BENCH_CPU=0 timeout 900 sh spikes/s6-compile/numbers.sh $SCHEME <scratch> > numbers-reference.tsv

[After the human's reference run: `numbers-reference.tsv`.]
