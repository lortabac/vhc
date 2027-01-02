# Spike m4-micro: the micro benchmarks of the shipped runtime

M4/S07.T03a. Not in the build, not in ci. Plan:
`goals/m4/plans/s07-t03-plan.md` (vhc-dev). The coordinator's calls
are in `goals/m4/s07.md` (T03a), and the review fixes in
`plans/s07-t03a-fixes.md`. Results and decisions are in D314,
from the coordinator's full run and the human's reference run
(`spikes/m4-reference.sh`, step `micro`).

It runs on the objects of `make build` (`build/obj`, `build/gen`),
not on patched sources, and applies no patches. Internal variant
only: the trunk exes are internal, and `make build` makes no portable
objects (coordinator's call 5).

## Question

The numbers of `goals/m4/plans/s07-detail.md` §4, rows 4-10:

1. `force` (row 4): ns per force of master's `force-thunk` and `whnf`,
   next to chez-pin's `force-on` and `force-claim`, in the same
   process. Is master stably over `force-on` (Q4)? Against §8.2's
   7.8 ns.
2. `ffi` (rows 5, 6, 8):
   - `getpid` unsafe;
   - `'safe`: plain `__errno` between sched's hooks, as shipped;
   - `__collect_safe` with the same hooks (Q2's rule of D305: 10 ns
     or 2×);
   - a dynamic call;
   - the errno transfer: `abs-vhc` against `abs-old`, s05-errno's
     method.
3. `callback` (row 7): one round trip through `make-callback-entry`
   from C, in ns and bytes. Also the bytes retained after 10⁴ and 10⁵
   round trips: is there a leak?
4. `export` (row 9): one forkOS_entry-style fill (`maker-for`'s eval
   plus `lock-object`), three ways: cold, with a new signature, and
   cached (Q5).
5. `mask` (row 10, information): `mask_`, `bracket`, nested `mask_`,
   and a handler entered at 0, against S05's +12/+25 ns notes.
6. `event` (from T02's review, finding 1): what an armed far-off timer
   costs on Chez's event path, per event, and its share at group A's
   tick rate. `expiry` gives µs per expiry at a short quantum (row 2).

## Usage

```
sh spikes/m4-micro/run.sh --quick SCHEME R   # agents and reviewers: seconds
sh spikes/m4-micro/run.sh SCHEME R           # the coordinator: full sizes, load < 1
```

The reference run (step `micro`) is `spikes/m4-reference.sh`.

- Run it after `make build`, with `env -u CABAL_DIR`.
- SCHEME is the Chez binary. R is an absolute dir outside the repo.
- Everything is written under R:
  - `c/`: the C helper and `export.so`, the compiled export program;
  - `out/`: each process's rows, stderr, `/usr/bin/time` line and
    objfile check;
  - `m4.tsv`: all rows, also on stdout;
  - `table.md`.
- `--groups "force ffi"` runs a subset. `event` also runs `bare.ss`.
- Don't run `make` in the checkout while it runs: the guard fails the
  run.

The rounds are a multiple of the units per process, so the rotation
is even. They are even, so rounds 2k − 1 and 2k pair up (ABBA):

| Part | Processes | Units | Quick | Full |
|---|---|---|---|---|
| force | 1 | 9 | 18 rounds × 3·10⁵ | 108 × 5·10⁶ |
| ffi | 2 (calls: 8 units; dyn: 1 pair) | 8, 1 | 8 × 3·10⁵ | 48 × 10⁷ |
| callback | 1 | 1 | 4 × 3·10³ | 30 × 10⁵ |
| export | 1 per round | - | 2 rounds, K = 3 | 30 rounds, K = 20 |
| mask | 1 | 5 | 10 × 3·10⁵ | 30 × 10⁶ |
| event, bare | 2 | 3 pairs each | 6 × 10⁷ (call: 10⁶) | 360 × 10⁸ (call: 10⁷) |

Env:
- `BENCH_CPU` pins every Chez process.
- `CC` sets the C compiler (default cc).
- `M4_LOAD_WAIT` (s; full 1200, quick 0): wait for the 1-minute load
  to go under 1, then go on with an H row.
- `M4_TICKS_PER_MS` (default 250000; s4's range is 204k-315k).

Timeouts: 600 s per process (quick), 3600 s (full). Quick takes about
4 s. Full takes about 11 min pinned on the sandbox, plus the load
wait. Single groups pinned at full size: ffi-calls 2.8 s per round,
ffi-dyn 0.9, event 0.6, bare 0.6, force 0.36, callback 0.25, mask
0.17, an export process about 0.1 s.

Exit status:
- 0: ok.
- 1: a check failed:
  - a checksum;
  - a check after a run (below);
  - the hooks check;
  - a selected group that printed no rows;
  - rows.awk: a missing config or round, a time not above 0, an
    armed `call` run that is not 1000 ticks per call within 1%, or an
    armed loop run with no ticks.
- 2: one of:
  - setup: bad args, R in the repo, no `build/obj/vhc/runtime.so`, a
    config that is not internal, or a `.so` under `vhc/`;
  - the C build, or the export compile;
  - a timeout;
  - a library not loaded from `build/obj` or `build/gen` (for the
    export program, a stale object gives "a different compilation
    instance");
  - the guard.

These lines go to stderr and are not failures:
- `stop-and-ask (Q4)`: a `q4-A` or `q4-B` row is over. The line is
  followed by that row and its control row.
- `stop-and-ask (row 5)`: `q2` under.
- `note (Q5)`: export cold over 1 ms.
- `leak`: retained(10⁵) > retained(10⁴) + 64 KiB.
- `event: the loop CI leaves out the call median`: `event-bound`
  differs; the line gives the bound and both his.
- `copy differs`: the `plain+hooks` copy is more than 2 ns from the
  shipped `safe`. Information.

## Files

- `run.sh`: the driver (POSIX sh). It sources `../m2-bench/common.sh`
  (the R checks, the guard, the H rows) and runs the guard on every
  exit path (s11's `finish` trap).
- `bench.ss`: one process per group (`force`, `ffi-calls`, `ffi-dyn`,
  `callback`, `mask`, `event`).
- `export.ss`: the export part, a top-level program. run.sh compiles
  it into `R/c/export.so` (`compile-program`) and runs it with
  `--program`.
- `bare.ss`: the event part in plain Chez, no runtime loaded.
- `rows.awk`: the stats, the E and Q rows, and the table. From
  `spikes/s11-callbacks/rows.awk`.
- `m4.c`: the C helper (`m4_call1` and the `m4_slot` export slot). From
  `spikes/s11-callbacks/s11.c`. run.sh builds it into `R/c` with
  `cc -O2 -fPIC -shared -pthread`.
- `reference.tsv`, `sandbox.tsv`, `reference-table.md`,
  `sandbox-table.md`: the S07.T04 runs (D314, "Result").

## Rows (`R/m4.tsv`, tab separated)

The variant (always `internal`) comes after the tag.

- `H key value...`:
  - common.sh's: script, chez, date, commit, kernel, nproc,
    load-start, cpu, binary, rts-variant, quick;
  - plus cc, cpu-model, governor, size, groups, ticks-per-ms,
    load-bench, `objfile-check PROCESS N libs` and load-end.
  - The per-library `H objfile LIB PATH` rows are in
    `out/PROCESS.tsv`.
- `P tag wall_s cpu_s rss_kb`: one per process.
- `B variant group config shape round ns bytes gcs`: one timed run.
  ns and bytes are per op.
- `T variant group config shape round ticks expiries ops`: event and
  bare only. ticks: what an armed run used (read from the timer).
  expiries: how many an expiry run had.
- `C variant export what round value unit`: `cold` (ms), `new-sig`
  and `cached` (µs, the median of the K fills).
- `M variant what value unit`:
  - `retained-10^4`, `retained-10^5` (bytes);
  - `export-live-new-sig`, `export-live-cached` (bytes per fill, one
    row per export round);
  - from rows.awk: `bytes:GROUP:CONFIG:SHAPE` (the median bytes per
    op), and `ci-coverage:GROUP` (the CI's coverage and ranks, below).
- `S variant group config shape median min max`: over the rounds (ns
  per op; export in its own unit).
- `E variant group config shape base effect_% iqr_% delta_ns verdict`:
  paired against base. A verdict only where there is a control (force:
  `master-2`; ffi calls: `unsafe-2`), as in s11: margin = |E_ctrl| +
  iqr_ctrl/2, then above, below or near.
- `Q variant name delta q1 q3 lo hi ratio how verdict`:
  - delta: for `paired` (one process), the median of the pair means:
    the per-round values averaged over rounds 2k − 1 and 2k, ABBA's two
    orders, so the order bias cancels (the first job of a unit runs
    slower). For `abs`, the median of one config's own rounds. For
    `medians`, the difference of two medians (two processes).
  - q1, q3: quartiles of those values (pair means for `paired`).
  - lo, hi: an order-statistic CI of the median. Take the m sorted
    values and use ranks l and m + 1 − l, with l the largest rank
    whose coverage 1 − 2 P(Bin(m, ½) ≤ l − 1) is ≥ 95%. For 21
    values that is ranks 6 and 16 (97%). Unlike q3, hi shrinks with
    more rounds.

The Q rows:

| Name | Delta | Verdict |
|---|---|---|
| `ctrl-force-A`, `ctrl-force-B` | master-2 − master-1 (the noise) | - |
| `q4-A`, `q4-B` | master-1 − on, paired; ratio master-1/on; how gives c, the control's max(\|lo\|, \|hi\|) | over if lo > 0.4 ns + c in that shape, else within |
| `q4` | the shape with the bigger lo − c (how says which) | over if either shape is over |
| `whnf-B` | whnf − master-1, shape B | - |
| `on-claim-A`, `on-claim-B` | on − claim: the update list, chez-pin's 4.5 → 7.8 model | - |
| `abs-A`, `abs-B` | master-1's own median; ratio to 7.8 ns | above or within 7.8 (information) |
| `hooks` | safe − unsafe (unsafe: the geomean of unsafe-1 and unsafe-2) | - |
| `copy` | plain+hooks − safe (information) | differs if \|d\| > 2 ns, else same |
| `collect-safe` | cs+hooks − plain+hooks | - |
| `q2` | per round (safe − unsafe) + (cs+hooks − plain+hooks), so the copy's bias cancels; ratio (unsafe + that)/unsafe | under if < 10 ns and < 2×, else over |
| `vhc-old` | abs-vhc − abs-old (s05-errno's sandbox: 3.03) | - |
| `dyn` | dyn − dyn-unsafe, paired (one process); ratio | - |
| `callback` | the round trip's own median, ns; ratio to S11's 1280 ns | - |
| `leak` | retained(10⁵) − retained(10⁴), bytes | leak if > 65536, else ok |
| `q5` | export cold, ms (median over the processes) | over if > 1 ms, else under |
| `mask-SHAPE` | shape − base, paired | `info` (coordinator's call 3) |
| `ns-per-event-call` | per round t_armed − t_none, ns per explicit event: **the measure** | - |
| `ns-per-event-loop`, `-alloc` | per round (t_armed − t_none) × ops / events, events = ticks/1000: the cross-check | - |
| `pct-at-rate-SHAPE` | ns-per-event × tpm/1000 events per ms, as % of 1 ms. q1, q3, lo, hi are scaled the same way | - |
| `event-bound` | the D267 bound, %: max(hi of `pct-at-rate-call`, hi of `pct-at-rate-loop`); lo and hi columns hold those two his. Call and loop only: `alloc` is the cross-check, and its hi can be above the bound (see Result) | differs if the loop CI leaves out the call median (stderr line), else agrees |
| `us-per-expiry` | per round (t_expiry − t_armed) × ops / expiries, µs (loop shape); only rounds with an expiry (how: `paired:N`) | `no expiry` if none |
| `bare-ns-per-event-SHAPE` | as ns-per-event, in `bare.ss` | - |
| `runtime-vs-bare-SHAPE` | ns-per-event − bare-ns-per-event, medians | - |

For T03b's summary (`Q internal NAME ...`):
- force: `q4-A`, `q4-B`, `q4`, `ctrl-force-A`, `ctrl-force-B`, `abs-A`,
  `abs-B`;
- ffi: `q2`, `hooks`, `collect-safe`, `vhc-old`, `dyn`;
- callback: `callback`, `leak`;
- export: `q5`, plus `S internal export cold - median min max`;
- mask: `mask-mask`, `mask-bracket`, `mask-same`, `mask-handler`;
- event: `event-bound` (the bound), `ns-per-event-call`,
  `ns-per-event-loop`, `pct-at-rate-call`, `pct-at-rate-loop`,
  `us-per-expiry`, `runtime-vs-bare-call`.

## Method

Common to every group:
- One process per group. The export part has one process per round,
  so the cold eval is measured each time.
- The jobs come in units: a compared pair (event, bare, ffi-dyn), or
  one job. There is one untimed warm-up of each job, then the rounds.
  Each round runs every unit once, the unit order rotated by r − 1.
  Inside a unit the order is reversed in even rounds (ABBA), so armed
  and none always run next to each other.
- Before each timed run there is a prep, then the monotonic clock:
  - most groups: a `(collect)`;
  - ffi: a full collect (S11's prep), so `cs+hooks`' lock pairs are
    freed (peak RSS about 180 MB, against about 1 GB without it);
  - callback: the drain loop below.
  Bytes come from `(bytes-allocated)` + `(bytes-deallocated)` around
  the run.
- Runs are 10⁵ ops or more. Most last 10 ms or more; mask `base` and
  the quick sizes are shorter. Two clock reads add under 0.001 ns per
  op at full sizes. The loop is the same in every config. Decisions
  use paired per-round differences, never absolutes.
- Every run checks its checksum. A wrong one exits 1.
- Each process prints `H objfile LIB PATH` for every
  `(vhc runtime ...)` library it loaded. run.sh fails (exit 2) unless
  each path is under `build/obj` or `build/gen`.
  - A source newer than its object is not a Chez error: Chez loads the
    source and the path is `#f`.
  - No `--compile-imported-libraries`, so Chez writes nothing there.

The parts:

1. **force.**
   - The main thread. sched never switches in, so the timer is off;
     this is checked after each run.
   - The loops are eval'd libraries at level 2 that import
     `make-thunk1`, `thunk?` and the force, so cp0 inlines as it does
     for generated code.
   - Shapes, both from `spikes/s10-resume/bench.ss`: A is S01.T05's
     loop (a fresh `thunk1` through a box, generic `+`); B is
     chez-pin's `loop-update`.
   - Configs:
     - `master-1` and `master-2`: two loop libraries over the shipped
       `force-thunk`. They are the same code: the control.
     - `whnf`: shape B with a call of the imported `whnf`, as codegen
       emits.
     - `on` and `claim`: chez-pin's `force-on` and `force-claim`,
       verbatim from s10-resume's `pin-lib`, itself a copy of
       `spikes/chez-pin/micro.ss`.
   - Checks: the last thunk is evaluated. For the shipped configs the
     update list is also empty (pin-lib keeps its own head).
   - Q4: the coordinator's call 1, as the review rounds refine it:
     over if the CI lo of master-1 − on is > 0.4 ns plus the control's
     max(|lo|, |hi|), in either shape. The control's CI, not its
     spread, sets the margin, so more rounds make the rule sharper:
     108 rounds for that, not to tame A's per-round spread (about
     ±0.5 ns), which rounds don't shrink.
2. **ffi.**
   - A forked green thread at the default quantum, as in S11:
     `safe-call-enter!` needs a current thread.
   - Process `calls`:
     - `unsafe-1`, `unsafe-2` (`foreign-call "getpid" '() 'int32`;
       the same code, the control);
     - `safe`: the shipped `'safe`;
     - `plain+hooks` and `cs+hooks`: a bench copy of ffi's
       `errno-call-body` with its own errno box. One is a plain
       `__errno` call, the other `__collect_safe __errno`. Both sit
       behind the same `foreign-call` wrapper and hook indirection as
       the shipped call;
     - `abs-unsafe` and `abs-vhc` (the same code), and `abs-old`
       (s05-errno's closure shape).
   - Process `dyn`: `foreign-call-dynamic` on `getpid`'s address,
     paired (ABBA) with an unsafe call in the same process.
   - Checks: the sums, and thread status 0 after each run. Once,
     untimed, the shipped `safe` call runs between counting hooks
     (`set-safe-call-hooks!`): one enter, one leave.
   - On the sandbox the copy runs 1-2 ns under the shipped `safe` (the
     review could not explain it). So q2 adds the copy's
     `cs+hooks − plain+hooks` to the shipped `safe − unsafe`, which
     cancels that bias. The ns never include the deferred cost of the
     lock pairs; only the bytes row shows them.
3. **callback.**
   - A forked thread.
   - The entry is `make-callback-entry "io int64 > int64" (lambda (x
     s) x)`. The outer call is `foreign-call "m4_call1" '(addr int64)
     'int64 'safe`, the shipped mixed case.
   - Checks: the sum, `incall-depth` 0, `callback-entry-count`
     unchanged.
   - Retained, by S11's method: m round trips, live bytes, m round
     trips, live bytes.
     - Live bytes means: full collect and drain the dead threads until
       the guardian gives none, then do all that a second time, then
       read the heap size.
     - One pass is not enough: what the drained threads held is freed
       only in the next pass. With one pass, the quick run read
       −190 KB for 10⁴, and a one-sided version +6.4 MB for 10⁵.
   - The leak rule (coordinator's call 4): retained(10⁵) >
     retained(10⁴) + 64 KiB, on stderr only.
4. **export.**
   - A compiled top-level program (`export.ss`), run with `--program`,
     on the main thread. So `cold` is the first eval in its process:
     one `register-foreign-export! "m4_slot" "m4_export" "io addr >
     void" f`, timed in ms.
   - This is what a compiled VHC program pays at its first
     forkOS_entry fill, when no foreign-call maker has been eval'd
     before it. In a real program other makers may come first, so
     the first compile is more often warm.
   - Under `--script` it read 0.28 ms; the review's probe gave about
     0.66 ms for a compiled program; here 0.55-1.0 ms.
   - Then K fills with K fresh signatures (one maker eval each,
     `new-sig`), and K fills with the cold one's signature (no eval,
     just the callable and `lock-object`: `cached`), in µs.
   - Checks: no pending export, and the slot (cleared before each
     fill) is set.
   - Live bytes per fill come from two full collects on each side.
     The entries are locked and never freed, by design.
   - ConcHello in h10 covers the end-to-end budget (coordinator's
     call 6).
5. **mask.**
   - The main thread, the shipped `(vhc runtime control)`.
   - The shapes of `spikes/s10-cont/bench.ss` mask mode (`mask`,
     `bracket`, `same`, `handler`), plus `base`: the same loop calling
     `(lambda (io) (io 0))` through a vector cell.
   - Checks: the sum, no handler frame and mask 0 after.
   - shape − base is the whole cost of the shape. S05's notes were
     before/after deltas, so this is an upper bound against them,
     information only (coordinator's call 3; verdict `info`).
6. **event.**
   - A forked thread. `(set-scheduler-quantum! 10^15)` and a yield, so
     sched arms a slice of about 2·10¹⁴ ticks. A tool has no `-K`
     (stack-limit 0), so this is s4's `off`.
   - Configs:
     - `armed`: the timer as sched left it;
     - `none`: `(set-timer 0)` saves the ticks left, the loop runs,
       and `(set-timer saved)` restores them;
     - `expiry` (loop shape only): a slice of 0.1 ms, so a run has
       hundreds of expiries, then the far-off slice again. The loop
       unit runs armed, expiry, none, so expiry sits next to armed.
   - Shapes:
     - `call`: a loop of explicit `(#%$event)` calls, so each op is
       one event and the delta is the body of Chez's `event`
       (library.ss): the `something-pending` chain and
       `restart-timer`. Armed, `restart-timer` takes 1000 ticks off
       the slice per call (checked within 1%). None, it only resets
       the event counter. Its checksum is not a check (the T check
       is). Tight: about 1.3 ns, CI ±0.03.
     - `loop` (a tight fx loop, 1 tick per iteration) and `alloc` (one
       pair per iteration): the path a real program takes, one
       natural event per 1000 ticks (the trap check and the event
       detour). Noisier per round, but at 360 rounds the pair-averaged
       CI is about ±1 ns. The review's full run: loop 4.3 ns (CI
       3.5-5.3) against call 1.3, in plain Chez too (4.6). So a
       natural tick costs 3-5 ns more per event than an explicit
       call, and the call row alone is not a bound.
   - Checks: the armed slice is > 10¹² ticks; no expiry in armed or
     none; after a none run `(set-timer 0)` gives 0 (nothing re-armed
     it); the sum. In rows.awk: the armed ticks of each shape.
   - `bare.ss` runs the same pairs with no runtime: `set-timer 2^50`
     against 0, with a handler that counts fires (must stay 0).
   - `none` never ships (`timer-wanted?` is always #t). It is option
     B's cost model.
   - For D267: the coordinator's call 2 as the fixes amend it. D314
     adds the event cost to s4's on − off, with `event-bound` (the
     larger hi of call and loop; 0.13% in the review's full run) as
     the bound. stderr says so when the loop CI leaves out the call
     median.

Cross-check for D314: S01's `arm − base` was −0.08% on the reference
and +1.15% on the sandbox (D270). It should be about pct-at-rate plus
the re-arms: one per N/10 ≈ 400k ticks at 0.3-1.9 µs, about
0.02-0.1%. Both are inside S01's noise.

## Limits

- Quick mode says nothing. Only the `call` event rows are stable even
  there.
- `us-per-expiry` runs at a 0.1 ms quantum, not the default 20 ms. It
  is the cost per expiry (slice-expired!, the clock reads, the rate
  sample, the re-arm), not the per-ms share at the default quantum.
- `cs+hooks` and `plain+hooks` are bench copies, not shipped code (the
  `copy` row; q2 cancels the bias).
- The duplicate configs (`master-1`/`master-2`, `unsafe-1`/`unsafe-2`,
  `abs-unsafe`/`abs-vhc`) are the same code on purpose: one is the
  other's control.
- No portable variant (coordinator's call 5).
- Sandbox numbers are only good for before/after in the same sandbox
  (D117).

## Quick run (sandbox, not a result)

`run.sh --quick` on f7d785b plus this spike (2026-12-31, load 0.2,
unpinned): exit 0 in 3.6 s, 10 processes, every library from
`build/obj`/`build/gen`. Q rows (pair means), rounded:
- force: q4-A +0.67 (lo 0.31, control c 0.63) and q4-B −0.28:
  within. master-1 8.4 ns (A and B). on − claim +2.4 and +2.7.
- ffi: hooks +9.1; collect-safe +31.0; q2 +41.1 ns, ratio 2.01:
  over. copy −2.6 (differs, on stderr: information); vhc-old +3.3;
  dyn +1.4 (16 bytes per call).
- callback: 948 ns; leak −1064 bytes: ok.
- export: cold 0.57 ms (under).
- mask: +16.3 (mask), +55.0 (bracket), +32.8 (same), +45.4 ns
  (handler).
- event: ns-per-event-call 1.29 ns (CI 1.26 to 1.35); event-bound
  0.26% (call hi 0.034%, loop hi 0.26%: quick noise), agrees.
  us-per-expiry 3.1 µs over 3 pairs.

rows.awk on the review's full event run (`s07/t03a-review2/Rev`, in
the old loop order) gives the values of the reviewer's pair-averaged
estimator exactly: call 1.284 (1.256-1.302), loop 4.278
(3.478-5.264), bare loop 4.610, us-per-expiry 0.049 (−0.024-0.286);
event-bound 0.132%, differs.

The negative checks, each on a scratch copy of the tree (reverted).
Each one fails as it should:
- exit 1:
  - a wrong checksum (force; ffi cs+hooks);
  - a re-arm inside a `none` run (loop; call);
  - the hooks check;
  - a fire in `bare.ss`;
  - a selected group that printed no rows.
- exit 2:
  - a source newer than its object: every dependent library `#f`, or
    for the export program "a different compilation instance";
  - an export.ss that does not compile;
  - a file written under the repo (the guard);
  - a 1 s timeout;
  - a `.so` under `vhc/`;
  - an unknown group, a relative R, or an R in the repo.

rows.awk on hand-made rows:
- exit 1 for each of: a missing round, a time of 0, an armed call run
  with 500 ticks per call;
- computed as expected: Q4 (lo 0.6) within with control c 0.3 and
  with a control that shifts only in its hi (c 0.5, where the old q1
  rule said over), but over with c 0, with its stderr lines;
  event-bound differs (call 0.2 ns, loop 200 ns) with its stderr
  line; q2 = 8 under, with its line; leak; ns-per-event,
  pct-at-rate, us-per-expiry.

## Result

Data: `reference.tsv` and `sandbox.tsv` (the run's `m4.tsv`), with
`reference-table.md` and `sandbox-table.md`. Commit 7b7a29d
(94d5df2 after the rebase onto master, the same code), full mode,
pinned (`BENCH_CPU=0`), internal variant, from
`spikes/m4-reference.sh` (step `micro`). Reference (sandbox):

- **force (Q4).** Master against `force-on`, paired: A +0.62 ns (CI
  0.43 to 0.76; sandbox +0.20), B -0.10 ns (-0.07). The limit in A
  is S10's 0.4 ns plus the control's 0.0785 = 0.4785 ns; the lower CI
  end, 0.434, is under it: `within`, close. Medians: master 8.67 (8.19) ns in A and 8.86 (8.58)
  in B; `force-on` 7.96 (8.01) and 8.81 (8.65); `force-claim` 5.42 (5.48)
  and 6.06 (6.09).
- **ffi.** `getpid` unsafe 41.2 (41.7) ns. The shipped safe call
  (`hooks`) +7.7 (+7.1). `__collect_safe` alone +33.9 (+33.6) over that.
  `__collect_safe` + hooks +41.7 (+40.6) ns, 2.01x (1.97x): over both
  10 ns and 2x, 16 bytes per call. Dynamic call +2.41 (+2.59) ns over
  an unsafe one (the `dyn` Q row), 16 bytes per call. errno transfer
  `abs-vhc` 6.85 (6.76) ns, `abs-old` 3.39 (3.37).
- **callback.** 1.30 (1.31) µs, 1778 bytes allocated per round trip.
  retained(10^5) - retained(10^4) = -1408 bytes: no leak.
- **export.** The fill, cold: 0.562 (0.561) ms; new signature 281 (278) µs;
  cached 0.62 µs.
- **mask** (shape minus the empty base, information). `mask_` 18.1
  (18.3) ns, `bracket` 59.0 (58.6), nested `mask_` 35.2 (35.5),
  handler entered at 0 46.0 (46.4).
- **event.** One Chez event with a far-off timer set, against none:
  1.31 (1.23) ns, which is 0.033% at 250k ticks/ms. Bound (the larger
  upper end of the call and loop estimates) 0.090% (0.163%; the
  sandbox's loop CI leaves out the call median: `differs`). The
  bound leaves out `alloc`: 0.106% (0.091%), upper end 0.145%
  (0.123%), above the bound on the reference.
- **expiry.** 0.45 (0.70) us per expiry at a 0.1 ms quantum (CI of the
  median 0.14 to 0.95 us; the quartiles cross 0).

D267's parts with s4-timer: 0.924% + 0.090% = 1.014% (sandbox
0.157%), under 2%. With `alloc`'s upper end: at most about 1.07%.

## Decision

- Q4: within. The absolute 8.7 and 8.9 ns replace the 7.8 ns of spec
  §8.2 (D314).
- Q2's rule: over, so D305 (b) stands (plain safe calls, M12 flips to
  `__collect_safe`).
- A bare expiry with a shallow stack costs about 0.45 µs. D270's
  49 µs is not this. On prolog and veritas `on`'s cost is the `-K`
  check's share (about +1.5 to +2%; s4-timer README). No cheaper
  clock.
- Export 0.56 ms, under 1 ms: a note for S08, no change.
- The mask rows are the whole cost of each shape. S05's +12 and +25 ns
  were before/after deltas, so they are not comparable; against S05's
  "after" figures (about 18 and 60 ns) nothing changed.
- The callback and the dynamic call: information (no leak; a dynamic
  call needs no cache by address).
