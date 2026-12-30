# Spike S11: callbacks and green threads, safe calls, the costs

M4/S06.T01. Not in the build, not in ci. Spec §13 S11; D62, D77,
D115, D245; result D305. Plan: `goals/m4/plans/s06-t01-plan.md`
(vhc-dev). Runs on today's runtime (50f3028): two export patches,
nothing else changed.

## Question

1. Do callbacks work as GHC's non-threaded RTS does them, on today's
   runtime, in both prims variants? The cases:
   - a qsort comparator at `-C0`;
   - a thread forked in a callback;
   - nested levels that block on MVars;
   - two callers whose callbacks end in the wrong order, and the
     sweep of D289 (5);
   - a callback thread that blocks on an MVar;
   - `exit` from level 2, and a tool reset while a callback is
     blocked;
   - `prompt#`/`control0#` across the C frame, `call/cc`, `-K`;
   - the timer at the callable's entry;
   - the resurrection of a blocked callback thread;
   - `errno`.
2. The Chez facts: does Chez check only returns into stale foreign
   contexts (so jumping to another thread from inside a callable is
   free)? What does `__disable_interrupts` do at the return? Does
   `deactivate-thread` (`__collect_safe`) leave `errno` alone? What
   does a callable's continuation hold?
3. What do safe calls cost with one capability (`__collect_safe` and
   the two hooks), a dynamic call, one callback round trip? Q2: is
   `__collect_safe` + hooks over 10 ns or 2× an unsafe `getpid`?

## Usage

```
sh spikes/s11-callbacks/run.sh --quick SCHEME R   # agents and reviewers: seconds
sh spikes/s11-callbacks/run.sh SCHEME R           # the coordinator: full sizes, load < 1
```

SCHEME is the Chez binary, R an absolute dir outside the repo. Run
with `env -u CABAL_DIR`. Everything is written under R: the generated
`config.sls`/`platform.sls` per variant (`v/`), `noobj/` (an object
dir that must stay empty), `c/` (the C helper), `out/` (each
process's rows, stderr, `/usr/bin/time` line), `s11.tsv` (all rows,
also on stdout), `table.md` (the cost tables). It needs cc (as
`tools/native-lib.sh`); `CC` overrides it.

| Step | Quick | Full |
|---|---|---|
| Cases: 2 variants × {fixed, plain-outer, no-disable, strong-hold, no-park, exit, os-thread, os-thread-plain} | qsort 64, sweep every 7th offset, errno 10⁴ | qsort 1000, every offset, errno 10⁵ |
| Wait for load < 1 before the bench (`S11_LOAD_WAIT`) | 0 s | up to 1200 s |
| Bench (case 10), per variant, one process per group | 3 rounds; 10⁵ calls, 10³ per callback config | 15 rounds; 10⁷, 10⁵ |

Env: `BENCH_CPU` (pins every Chez process), `S11_LOAD_WAIT`, `CC`.
Timeouts: 600 s per cases process, 60 s for os-thread*, 3600 s per
bench process.

Exit status:
- 0: ok.
- 1: a check failed. That is a K row FAIL in fixed or plain-outer; a
  fixed run without its 99 rows (`FIXED_K_ROWS`); a negative mode
  that did not fail its key rows, or failed elsewhere; exit mode not
  as expected; the foreign OS thread not refused in os-thread; a
  patch that did not hit once; an object file; a bad bench.
- 2: anything else (setup, the C build, a timeout, the guard).

Q2 over its threshold prints a line on stderr. That is not a failure:
the human answered Q2 (Decision). The no-new-files guard
(`spikes/m2-bench/common.sh`) runs on every exit.

## Files

| File | What |
|---|---|
| `run.sh` | The driver: the steps, the checks, the rows |
| `load.ss` | s10-cont's loader, unchanged |
| `patches.ss` | `(patch-set MODE HERE)`: ffi exports `errno-cell` and `get-errno-address`, sched exports `finish-thread!`, then `callback.ss` with the mode |
| `callback.ss` | `(s11 callback)`: the safe-call wrapper and its hooks (the T02 draft), the callable maker, the incall stack, the park rule, the reset (the T03a draft) |
| `cases.ss` | Cases 1-9, 5a (exit mode), the foreign OS thread (os-thread modes). `cases.ss MODE ROOT HERE LIB SIZE` |
| `bench.ss` | Case 10: B and M rows. `bench.ss ROOT HERE LIB GROUP ROUNDS N NCB` |
| `rows.awk` | B rows to S, E and Q rows and `table.md` (s10's method) |
| `s11.c` | The C helper: `s11_call1`, `s11_call_n`, `s11_sp`, `s11_errno_at_entry`, `s11_set_errno`, `s11_errno_around`, `s11_call_in_pthread`. A callback gets `(x, frame)`: `frame` is the helper's own frame address |

No `ghc/` dir. The GHC behaviour the rows compare with is taken from
GHC 9.14.1's sources, not run natively: the park order and a finished
thread's state (`rts/Schedule.c` 1340-1360, `threadStatus#` 16 in
`rts/PrimOps.cmm` 1126), the C finalizer rule (`rts/RtsAPI.c`).

## Rows (`R/s11.tsv`, tab separated)

- `H key value…`: the run (commit, Chez, cc, CPU model, governor,
  load at start, bench and end), and per process (in `out/`): the
  settings, each patch's hit count (must be 1), each `(vhc runtime
  …)` library's object file (must be `#f`).
- `K variant mode case name ok|FAIL values…`: one check of a case.
  Every case also has `clean`, `no-errors`, `interrupts-on`,
  `incalls-empty` and `order-violations`.
- `N variant mode ok|FAIL|info detail`: the verdict of one cases run.
- `B variant config round ns gcs gc_ms`: one timed run: ns per call,
  the collections in it and their ms.
- `S variant config median min max gcs_max gc_ms_max`, `E variant
  config base effect_% noise_% reliable verdict delta_ns`, `Q variant
  name delta_ns ratio how verdict`: `rows.awk`. `how` is `paired`
  (one process, per-round values) or `medians` (two processes).
- `M variant what value unit`: memory (bytes allocated per call, the
  lock pairs, retained bytes, the freed callable).
- `P tag wall_s cpu_s rss_kb`: one process.

## Method

- **Loading.** s10-cont's: ffi and sched are read from
  `vhc/runtime/`, get their export patches and are evaluated before
  anything imports them, then `callback.ss`. The rest of the runtime
  compiles from source in memory. libdirs
  `ROOT::R/noobj:R/v/VARIANT/build/gen`, `--libexts .sls`, level 2, no
  inspector information. One runtime and one mode per process. The C
  helper is built by `run.sh` into `R/c/` and loaded with
  `load-shared-object`.
- **The safe-call wrapper** (T02's draft). Built by `eval` per
  signature, as ffi's errno wrapper: `(before)`, the errno write, the
  `__errno` call, the errno store, `(after)`. The call is
  `__collect_safe` in fixed, plain in plain-outer.
  - `before`: one window; status 10, blocked on `'foreign`.
  - `after`: one window; status 0, not blocked, then
    `deliver-pending!` at count 1 if something is pending at mask 0
    (GHC's `resumeThread`).
- **The callable maker.** `eval` per signature of
  `(foreign-callable __collect_safe __disable_interrupts …)`, the code
  object locked; `free-callback!` unlocks it.
- **The incall stack** (T03a's draft). One record per level, top
  first: `kc`, the caller (strong), the callback thread (a weak pair;
  strong in strong-hold), a parked result, the C frame, whether the
  caller was at status 0. The callable's body, at count 1:
  1. the checks: on the runtime's OS thread (os-thread modes, first),
     count exactly 1, a current thread. Else it gives C the marker
     -7777 and runs nothing (`refused`);
  2. the order check: the new C frame must be below the top record's
     (`order-violations`);
  3. `call/1cc` for `kc`; the caller to status 10 if it was 0 (an
     unsafe call, C4); `switch-out!`; push; `spawn-thread!` (the back
     of the queue, mask 0) of the callback thread; `run-next!`.
- **The callback thread's end.** It computes `(whnf (apply-fn f a…
  0))`. Then, in one window:
  - its record is the top: the thread finishes and the record pops.
    If the new top has a parked result, a returner thread is queued
    for it. The caller goes back to status 0 if it was unsafe. Its
    cont becomes "note the live state, then `(kc r)`", and it is
    switched in. `kc` runs at count 1; the callable's wrapper brings
    it to 0 before C.
  - not the top: park. The result goes into the record and the
    thread finishes (status 16, its throwers woken, as GHC's finished
    thread). When the record is the top again, a returner thread
    (queued at the back) does the return. If a new level came first,
    the returner parks again (`reparks`).
- **The reset.** `reset-incalls!` empties the stack, after
  `reset-haskell-state!` (T03a puts it in `reset-scheduler!`).
- **The negatives.** Each may fail only in its own cases.
  - no-disable: callables without `__disable_interrupts`; the body
    disables itself first (the best without the convention). Key
    rows `7:yield-before-bookkeeping` (a yield at the entry) and
    `7:timer-at-entry` (the timer armed n ticks ahead of the call,
    n = 1..60).
  - strong-hold: the record holds the callback thread strongly. Key
    row `8:resurrected`.
  - no-park: a callback thread that ends out of order returns at
    once. Key rows `3:return-order` and `3:sweep-no-stale`; cases 3
    and 7.
- **The sweep** (cases 3d and 7): two callers at `-C0` burn `off`
  ticks, then call back; `off` over 0..999 (quick: every 7th). 3d's
  callback burns 2000 ticks, 7's is a leaf. A `sweep-parks` row
  fails if a sweep never parks.
- **`-K`** (case 6, internal only): the walk of a 10⁵-deep recursion
  in a callback under a 3 × 10⁵-deep caller, against a plain thread;
  and a real StackOverflow in a callback thread (limit 20000 words: a
  1000-deep callback under a 3 × 10⁴-deep caller, more words than the
  limit, gets none; a 10⁵-deep one gets it; only StackOverflow
  counts).
- **The bench.** One process per group, fixed. Every config runs in
  one forked green thread at the default quantum (the timer armed, no
  other runnable thread); main blocks on an MVar. One untimed warm-up
  of each config, then the rounds, the order rotated per round, the
  monotonic clock; the collections in each run are counted. Before
  each timed run: a full collection, a drain of the thread guardian,
  a full collection. The drain is what gc's step does in a program;
  a tool has none. Without it each dead callback thread stays queued
  in the guardian (about 260 bytes), the live heap grows 26 MB per
  10⁵ round trips, and every collection gets slower: an earlier full
  run's cb-incall rows (1.5-2.7 µs, 485 MB RSS) came from that.
  - The `calls` group, one process (its rounds pair up): `getpid`
    `unsafe-1` and `unsafe-2` (two `foreign-call`s, the control
    pair), `plain+hooks`, `safe` (`__collect_safe __errno`, no
    hooks), `safe+hooks`, `dyn-cached` (an eqv table by address);
    `abs-unsafe`, s05-errno's `abs-old` and `abs-vhc`.
  - Alone, each in its own process (what one leaves behind changes
    the next): `dyn-percall` (the foreign procedure made per call
    from the address), `dyn-safe+hooks`, `abs-safe+hooks`; the
    callbacks, one round trip = one `s11_call1` and one callback:
    `cb-raw-safe`, `cb-raw-plain` and `cb-raw-mixed` (a Chez callable,
    no green threads; `__collect_safe` on both sides, on neither, on
    the callable only: what Q2 (b) gives), `cb-raw-n` (`s11_call_n`:
    the callable alone), `cb-incall` and `cb-incall-plain` (the
    prototype, the outer call safe or plain + hooks).
  - `rows.awk`: S (median, min, max), E (calls group: the paired
    per-round effect against the base, its IQR, the margin from
    `unsafe-2/unsafe-1`), Q (plan §5; `outer` is `cb-raw-safe -
    cb-raw-mixed`). `q2` is `over` if `safe+hooks - unsafe` > 10 ns or
    the ratio > 2.
  - The `memory` group: bytes allocated per call
    (`bytes-deallocated` + `bytes-allocated`, so collections don't
    spoil it); the lock pairs (the heap's growth after N safe calls,
    after a minor collection and after a full one); live bytes after
    10⁴ and 10⁵ round trips (full collections and a drain of the
    thread guardian, as gc's step; a warm-up of as many round trips
    first); whether a freed callable's code is collected.

## Limits

- Scheme lambdas stand in for Haskell functions; no `runIO` around
  them (T03a).
- No `createAdjustor`, no stable pointer, no codegen: the callables
  are made from Scheme.
- No throwTo to a status-10 thread: `raise-in!` on one is a Chez
  error today (T02 owns it).
- No C2: `main` finishing during a callback is not tried.
- The tool reset is tested as main resetting after a bounded wait,
  while a callback thread is blocked. A Chez error in a callback
  thread goes to `base-exception-handler`, never to a tool's `guard`,
  and its caller then stays at status 10 with its level on the stack.
  T03a's reset must assume that (and `runIO`'s top handler must end
  the level).
- With a plain outer call (Q2 (b)), a callable entered on a foreign
  OS thread runs Chez's `Sactivate_thread` before our check, and that
  makes a thread object (`c/thread.c`). With main still active in C,
  a collection requested then can deadlock the rendezvous.
  os-thread-plain passed by timing only: its row is information.
  With one capability such a callback is an error anyway.
- The leaf sweep in no-disable is information only: it never hit the
  wrapper's check (quick or full). `7:timer-at-entry` does.

## Differences from GHC

- A parked callback thread is finished at once (as GHC's, status 16,
  its throwers woken, a kill is a no-op); a returner thread does its
  return later. The returner is an ordinary thread at mask 0, shown
  by `listThreads`: killed before it runs, it loses the result and
  the caller hangs at status 10. T03a needs an internal trigger (a
  sched work item, or an uninterruptible unlisted thread). GHC re-queues the finished thread again and again
  until its incall is the top (`scheduleHandleThreadFinished`), so
  its `scheduleDetectDeadlock` never runs meanwhile; ours parks off
  every queue, so the deadlock step can run.
- In a tool, a reset while a callback is blocked leaves the C frames
  and their `CCHAIN` entries (the jmpbufs and the locked code
  objects): about 320 bytes of C stack per level, unless the reset
  escapes through `with-exit-proc`.
- The C side's `errno` after a callback is undefined in both.

## Quick run (sandbox, not a result)

`sh run.sh --quick` after the review fixes, AMD Ryzen AI 9 HX 370, 24
CPUs, load about 0.3, no pinning: exit 0.

- fixed and plain-outer: every K row ok, both variants (99 rows each).
- no-disable: 4 FAIL rows, all in case 7: `yield-before-bookkeeping`
  (B died), `timer-at-entry` (6 of 60 n: an order violation, then
  "attempt to return to stale foreign context"), `no-errors`,
  `order-violations`. The leaf sweep: 0 violations, 0 stale.
- strong-hold: 2 FAIL rows, in case 8: `resurrected` (the payload
  came from the give-up, not the step), `no-give-up`.
- no-park: 15 FAIL rows, in cases 3 and 7: no park (the two
  `sweep-parks` rows too), return order (A) only, stale returns.
- exit: status 3, rows flushed, no stale context. os-thread: refused.
  os-thread-plain: refused, no hang (information).
- Case values (internal, fixed): qsort 64 elements, 304 comparisons,
  304 threads, all from the back of the queue, 304 switched inside;
  a parked thread has status 16; the sweeps park 143 times in 143
  runs; 50 nested levels give 51; 5c 320 bytes of C stack per
  abandoned level, 5d 0; 6 `kc`'s chain holds the caller's frames
  (10013 words under a 10⁴-deep caller), the callback thread's own
  chain is 1 segment; K-walk 92130 against 94825 words; K-overflow:
  none at 1000 deep, caught at 10⁵; 9 errno 0 of 10⁴ wrong.

Bench from the previous quick run (before the round-2 fixes: no
guardian drain), internal, ns per call, median of 3 rounds:

| Config | ns |
|---|---|
| unsafe-1 / unsafe-2 | 43.94 / 42.08 |
| plain+hooks | 49.90 |
| safe / safe+hooks | 67.97 / 79.35 |
| dyn-percall / dyn-cached / dyn-safe+hooks | 42.50 / 45.30 / 86.73 |
| abs-unsafe / abs-safe+hooks | 6.62 / 45.99 |
| abs-old / abs-vhc | 3.51 / 6.55 |
| cb-raw-safe / cb-raw-plain / cb-raw-mixed | 147.17 / 76.50 / 83.20 |
| cb-raw-n | 111.22 |
| cb-incall / cb-incall-plain | 801.98 / 730.49 |

| Q | internal | portable |
|---|---|---|
| hooks | +6.86 ns | +6.46 ns |
| collect-safe | +29.80 ns | +30.27 ns |
| safe+hooks/unsafe | +36.47 ns, 1.850 | +36.90 ns, 1.888 |
| abs-safe+hooks/abs-unsafe | +39.37 ns, 6.95 | +38.81 ns, 6.96 |
| incall | +655 ns | +840 ns |
| outer | +64 ns | +69 ns |
| incall-outer | +71 ns | +140 ns |
| dyn | -2.80 ns | -2.99 ns |
| vhc-old | 3.05 ns | 2.61 ns |

Memory (both variants): 0 bytes per call for the unsafe and plain
configs; 16 with `__collect_safe`; 48 per dynamic call made per call;
80 per safe raw round trip, 48 plain or mixed; a prototype round trip
about 1.2 KB. The lock pairs: after a minor collection the heap has
grown 16 bytes per safe call, 0 per plain call; a full collection
gives it back. Retained after 10⁴ and 10⁵ round trips: 0 bytes. A
freed callable is collected.

## Result

The full run (full3, after the round-2 fixes): 15 rounds of 10⁷
calls, 10⁵ per callback config, all 1000 offsets, `BENCH_CPU=0`, load
0.98 at the bench; sandbox numbers. Exit 0.

Cases, both variants:
- fixed and plain-outer: every K row ok (99 each).
- no-disable: 4 FAIL rows, in case 7: `yield-before-bookkeeping`,
  `timer-at-entry` (6 of 60 n: an order violation, then "attempt to
  return to stale foreign context"), `no-errors`,
  `order-violations`. The 1000-offset leaf sweep never hit the entry.
- strong-hold: 2 FAIL rows, in case 8 (`resurrected`, `no-give-up`).
- no-park: 15 FAIL rows, in cases 3 and 7 (no park, so both
  `sweep-parks` rows fail; 1002 stale returns in case 3, 1060 in case
  7).
- exit: status 3, no stale context. os-thread: refused.
  os-thread-plain: refused, no hang (information).
- Values (internal, fixed): qsort 1000 elements, 8664 comparisons,
  8664 threads; the sweeps 1000 runs, 0 short, 0 stale, 0 order
  violations, 1000 parks each; a parked thread at status 16; 50
  nested levels give 51; 320 bytes of C stack per abandoned level, 0
  with `with-exit-proc`; `kc`'s chain 10013 words under a 10⁴-deep
  caller (portable 10052), the callback thread's own 1 link; K-walk
  98201 against 92853 words; K-overflow none at 1000 deep under a
  3 × 10⁴-deep caller, caught at 10⁵; errno 0 of 10⁵ wrong.

Bench, ns per call, median of 15 rounds (min to max):

| Config | internal | portable |
|---|---|---|
| unsafe-1 | 42.13 (41.89 to 42.92) | 43.39 (42.30 to 44.43) |
| unsafe-2 | 42.20 (41.77 to 43.38) | 43.23 (41.99 to 43.87) |
| plain+hooks | 49.01 (48.33 to 49.61) | 49.84 (49.52 to 50.24) |
| safe | 71.73 (70.83 to 73.60) | 71.97 (71.38 to 72.90) |
| safe+hooks | 82.38 (81.79 to 83.39) | 82.03 (81.45 to 83.20) |
| dyn-percall | 43.16 (42.91 to 43.93) | 45.01 (44.80 to 46.70) |
| dyn-cached | 45.39 (44.85 to 45.75) | 44.94 (44.65 to 45.62) |
| dyn-safe+hooks | 88.48 (88.14 to 89.44) | 89.19 (88.82 to 90.27) |
| abs-unsafe | 6.74 (6.62 to 6.89) | 6.81 (6.78 to 6.95) |
| abs-safe+hooks | 48.63 (48.22 to 49.13) | 49.02 (48.67 to 49.67) |
| abs-old | 3.83 (3.49 to 3.95) | 3.75 (3.71 to 3.97) |
| abs-vhc | 6.74 (6.66 to 6.91) | 6.84 (6.81 to 6.92) |
| cb-raw-safe | 159.57 (154.61 to 165.67) | 160.47 (155.13 to 164.14) |
| cb-raw-plain | 85.09 (80.48 to 105.81) | 84.15 (82.90 to 84.92) |
| cb-raw-mixed | 94.33 (93.52 to 96.06) | 91.84 (90.51 to 94.53) |
| cb-raw-n | 110.67 (105.65 to 115.33) | 111.00 (108.25 to 113.87) |
| cb-incall | 1275.62 (1214.34 to 1420.07) | 1324.30 (1300.81 to 1353.34) |
| cb-incall-plain | 1122.85 (1107.98 to 1159.24) | 1210.85 (1196.05 to 1243.54) |

| Q | internal | portable | How |
|---|---|---|---|
| hooks | +6.78 ns | +6.48 ns | paired |
| collect-safe | +33.25 ns | +32.06 ns | paired |
| safe+hooks/unsafe | +40.31 ns, 1.956 | +38.72 ns, 1.891 | paired |
| abs-safe+hooks/abs-unsafe | +41.89 ns, 7.21 | +42.21 ns, 7.20 | medians |
| outer | +65.24 ns | +68.63 ns | medians |
| incall | +1116 ns | +1164 ns | medians |
| incall-outer | +152.77 ns | +113.44 ns | medians |
| dyn | -2.23 ns | +0.07 ns | medians |
| vhc-old | 2.88 ns | 3.08 ns | paired |
| q2 | over | over | |

- Q2 is over by the 10 ns rule in both variants. The ratio is 1.96
  internal and 1.89 portable: under the 2× rule.
- `outer` (`cb-raw-safe - cb-raw-mixed`, no green threads, no
  collection in a run) is the cost of `__collect_safe` on the outer
  call of a round trip: +65 / +69 ns. `cb-raw-mixed` is steady in
  both variants (93.5-96.1 and 90.5-94.5 ns).
- A prototype round trip is 1276 / 1324 ns, about 1.1-1.2 µs over a
  raw callable (`incall`), with tight ranges. Each timed run has 12
  (portable 15) collections, 31-43 ms in all. Through the prototype
  the `__collect_safe` outer call costs +153 / +113 ns
  (`incall-outer`): a difference of two processes, so less clean than
  `outer`.
- `dyn`: a dynamic call with the procedure made per call costs the
  same as one cached by address (-2.2 / +0.1 ns, noise). C7: no
  cache.
- `vhc-old` with the timer armed in a green thread: 2.9 / 3.1 ns
  (`spikes/s05-errno`: 3.03).

Memory (both variants):
- bytes allocated per call: 0 for the unsafe and plain configs; 16
  with `__collect_safe`; 48 per dynamic call made per call, 80 with
  safe + hooks; 80 per safe raw round trip, 48 plain or mixed; a
  prototype round trip 1142 bytes internal, 1386 portable (1110 /
  1355 with a plain outer call).
- the lock pairs: after a minor collection the heap has grown 16
  bytes per `__collect_safe` call, 0 per plain call; a full collection
  gives it back. The calls process peaks at 183 MB RSS (10⁷ safe
  calls per run leave about 160 MB until the full collection before
  the next run); a cb-incall process at about 90 MB. Before the bench
  fixes, with every config in one process, a run reached 2.2 GB.
- retained after 10⁴ and 10⁵ round trips: 0 bytes. A freed callable
  is collected.

## Decision

Q2, asked and answered by the human on 2026-12-28: **(b)**. With one
capability a safe call is a plain foreign procedure between the two
hooks. Callables stay `__collect_safe`. M12 (`-threaded`) switches
safe calls to `__collect_safe` (D77's link-time rule). The reasons:
`__collect_safe` + hooks costs about +40 ns per call, 1.9-2.0× an
unsafe `getpid` (the full run: +40.3 / +38.7 ns, 1.956 / 1.891), and each call leaves a lock pair that only a full
collection frees. (b) passes every case. Its one risk is a callback
from a foreign OS thread (Limits), which is an error with one
capability anyway. T02's D records it.

## D entry

D305.
