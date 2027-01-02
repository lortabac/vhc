# Spike S4: the armed timer, the stack-segment walk, collect in the handler

M4/S01.T01, then M4/S07.T02. Not in the build, not in ci. Spec §13 S4;
D93, D125, D126, D108; the decision rule is D267.

Two lives. M4/S01 measured a hook that set its own timer, before the
runtime had one (sections "Question" to "Result", kept as history).
M4/S07 measures the shipped timer with RTS flags ("M4: the shipped
timer (S07)"). `run.sh` now has only the S07 mode. The S01 mode is at
99d9182 (`rows.awk`'s IQR at acff914).

## Question

1. What does an armed timer cost group A's five interpreters on the
   trunk (`tools/trunk-hc.sh` build), with a handler that only re-arms
   (`arm`), with one that also reads the monotonic clock and starts a
   20 ms slice (`clock`, T03's one-thread path), with one that also
   walks the stack segments below the current one, with no capture
   (`link`, D125's check), and with one that captures and walks at
   every expiry (`walk`)? Rule (D267): armed always unless `link`
   costs over 2% of group A's geometric-mean R. `link` decides;
   `arm`, `clock` and `walk` are for information.
2. What is the tick rate (nonleaf calls per ms) of each program, so N
   gives about 20 ms per slice, and how wide is its spread?
3. What does summing `$continuation-stack-clength` over the
   `$continuation-link` chain of a `call/1cc` continuation cost at
   depth 10², 10⁴, 10⁶, and does walking a one-shot continuation
   promote it or change its later invocation?
4. Does a `(collect)` inside the `collect-request-handler` run, and
   does a guardian report again an object re-registered inside the
   handler (D108)? In which order do the handler and the guardian
   see things?

## Usage

```
sh spikes/s4-timer/run.sh --micro SCHEME R       # parts 3 and 4, seconds
sh spikes/s4-timer/run.sh --quick SCHEME R       # rewrite, norm, 2 rounds
sh spikes/s4-timer/run.sh SCHEME R               # the full run
```

The M4 reference run (step `s4`) is `spikes/m4-reference.sh`.

The S01 results are D270; the S07 results are in D314. The data
of the two S01 full runs is in this dir: `sandbox.tsv`,
`sandbox-table.md`, `reference.tsv`, `reference-table.md`,
`reference-machine.txt`. The tables and the committed `.tsv` files
(their `E` rows have 10 columns, S as a range) were made with the
first `rows.awk`; the E and S in "Result" are recomputed with the IQR.
`awk -v what=rows -f rows.awk reference.tsv` still gives them: the
defaults of `base` and `decides` are the S01 ones.

SCHEME is the Chez binary (absolute). R is an absolute dir outside the
repo, fresh or one `run.sh` used before. Configs go after R (`off on
nok` by default; `off` always runs). The S01 configs (`base arm clock
link walk`) are refused.

- `--micro` needs no `BOOT_DIR`, `TRUNK_OBJ` or `bench/a`. Agents can
  always run it.
- `--quick` builds `rewrite` with `make bench-build GROUP=a`: a check of
  the script, run by the coordinator. Not a result. About 3 min.
- The full run: five programs, `slow` mode, 1 warm-up and 12 rounds
  (four rotations of the 3 configs), every config. About 1.5 h, plus
  up to 20 min of waiting for the load before the rounds. Run it in the
  background under `timeout -k 10 10800`.

Env: `BOOT_DIR`, `TRUNK_OBJ` (required, except for `--micro`),
`BENCH_CPU` (pins the runs), `S2_BUILD_CPUS` (pins the build),
`BENCH_JOBS`, `S4_PROGS`, `S4_LOAD_WAIT` (seconds to wait for the load
to go under 1 before the rounds; default 1200, quick 0). The S01 knobs
`S4_TIMER`, `S4_TICKS`, `S4_CHECK_DIV` and `S4_TEST_NOARM` are refused
when set, so an old call can't silently measure something else.

Test knobs, only to test the took-effect check. Each must exit 2,
with the program and config in the message:

- `S4_TEST_NOHOOK=1`: the count runs use the plain exe, so there is
  no count file.
- `S4_TEST_BADLIB=1`: the hook asks for `(vhc runtime schedx)`, fails
  at exit and exits 3: "hook error". It also shows the exit handler
  does not loop (the run is under `timeout`).
- `S4_TEST_WRONG=off`: off's count run gets on's flags (fails on the
  quantum, the stack limit and the expiries).
- `S4_TEST_WRONG=on`: on's count run gets off's flags (fails on the
  quantum, the band and the stack limit).
- `S4_TEST_WRONG=nok`: nok's count run gets on's flags (fails on
  stack-limit 0).

Exit: 0 ok; 1 wrong result (an output not as `expected/`, a rts_way
not vhc, a cont.ss or gc.ss check); 2 anything else (setup, build,
timeout, a config that did not take effect). The no-new-files guard
runs on every exit path.

## Files

| File | What |
|---|---|
| `run.sh` | The driver (S07 mode): micro, build, the count copies, took-effect check, rounds, stats |
| `count.ss` | Writes the count hook object (S07; see "Bytes" below) |
| `hook.ss` | S01 only (history): wrote the S01 hook object. `run.sh` no longer uses it |
| `rows.awk` | T and N rows to S, E, Q, U and X rows, and `table.md` |
| `sandbox.tsv`, `sandbox-table.md` | The S01 sandbox full run (2026-12-12, D270) |
| `reference.tsv`, `reference-table.md`, `reference-machine.txt` | The S01 human's reference run (2026-12-14, D270) |
| `reference-m4.tsv`, `reference-m4-table.md`, `reference-m4-machine.txt`, `sandbox-m4.tsv`, `sandbox-m4-table.md` | The S07 runs (2027-01-01, D314; "Result (M4)") |
| `cont.ss` | Part 3: the walk, one-shot facts, the timer in place |
| `gc.ss` | Part 4: the handler and guardian facts |
| `reference.sh` | S01 only: the human's driver (from `spikes/s07-reference.sh`). For S07 use `spikes/m4-reference.sh` (T03) |

## M4: the shipped timer (S07)

**Why.** Since M4/S01 the runtime has its own timer: `(vhc runtime
sched)` sets `timer-interrupt-handler` when it loads and `switch-in!`
arms it (Note [The timer]). So the S01 hook configs now measure
nothing they claim to. They are refused; the old code is at 99d9182.
The configs are now RTS flags on the same exe.

**The configs.** The flags go in the run's own `+RTS ... -RTS` block,
next to `-s` (group A's `args` have no RTS flags; `run.sh` checks).
Each run's `-s` file starts with its RTS args; `run.sh` checks that
they are the config's flags, so the flags reached the exe.

| config | flags | what |
|---|---|---|
| `off` | `-C1000000 -K0` | the base: a slice of 10^6 s, so no expiry in a run; no `-K` walk. The timer is still armed (see below) |
| `on` | none | the shipped defaults: 20 ms slices, `-K` at 80% of memory (capped; 4294967295 words in the smoke test). Decides D267 |
| `nok` | `-K0` | the timer as shipped, no `-K` walk. Information |

What each difference means:

- `on` − `off`: the expiry cost under option A (D270). Not the cost
  of an armed timer: `off` is armed too. `switch-in!` arms a slice of
  about 2×10^14 ticks, so every Chez event (each 1000 ticks) takes the
  armed path in both (timer, signal, keyboard, collector,
  restart-timer; Chez `s/library.ss`, `(event)`). No RTS flag turns
  the timer off with one thread.
- `nok` − `off`: each expiry without the walk: the handler, the clock
  reads (two in the expiry and two in the re-arm;
  `current-time 'time-collector-real` allocates), the rate sample,
  the allocation-limit check, `deliverable?` and `switch-due?`.
- `on` − `nok`: the `-K` walk at each expiry. The `W` rows pair the
  two in the same round. So `on`'s U row includes the `-K` share
  (see W).

The armed event path is not here. It comes from S07.T03a's `m4-micro`
(ns per Chez event with a timer set and with none) and from S01's `arm` −
`base` (reference −0.08%, sandbox +1.15%, D270). D314 adds the two
parts for D267.

**Bytes.** The warm-up and the rounds run bench-build's exe as it is
(`R/build/a/P/P`). The took-effect runs use a copy, `R/exe-count/P/P`:
the `#!` line, then `count.so`, then the rest. `count.ss` writes
`count.so` (one plain fasl object, level 2, imports only
`(chezscheme)`). At load, if `S4_COUNT_OUT` is set, it wraps
`exit-handler`; nothing else. At exit it reads `timer-counts`,
`check-expiry-count`, `scheduler-quantum`, `stack-limit-words`,
`scheduler-tick-rate` and `last-walk-hops` from `(vhc runtime sched)`
and `prims-variant` from `(vhc runtime prims)`, with `eval` in an
`environment`, and writes them to `S4_COUNT_OUT`. The libraries are
loaded by then: the runtime objects register them when they load
(Note [Executable] in `vhc/backend/link.sls`).

It writes only at an exit from a Haskell thread (a normal end,
`exitWith`, an uncaught exception). No count file after a death by a
signal (SIGINT, SIGTERM), a Chez abort (a full heap), or an exit
before `run-main-thread!` (bad RTS flags, `--info`). Those show up as
"no count file" or an unexpected exit, never as wrong numbers.

Two traps, both handled in `count.ss`:

- `--script` loads the file inside a `parameterize` of `exit-handler`
  (Chez `s/7.ss`, `$script`). The Haskell threads run in the null
  continuation, outside it, so the runtime's `exit` calls the outer
  handler. A handler set at load is never called. So the hook steps
  out to the null continuation, wraps the handler there, and jumps
  back into the load, as the scheduler does at each switch.
- An `exit` inside the wrapper would call the wrapper again and loop.
  So the wrapper first puts back the old handler. (The S01 `hook.ss`
  has the same loop, latent, in `bad`: it only runs on a write
  failure. It is frozen, so not fixed.)

**Took effect.** One run per program and config on the count copy.
Every config must write its count file and it must parse, else exit
2. MUT is from that run's `-s`. Then:

| config | quantum (ns) | stack-limit (words) | expiries | checks |
|---|---|---|---|---|
| `off` | at least 10^15 | 0 | at most 3 | 0 |
| `on` | 20000000 | above 0 | 0.5× to 2× of MUT × 50, when 10 or more are expected | reported |
| `nok` | 20000000 | 0 | the same band as `on` | 0 |

Every config must also say `prims-variant internal`. The portable
variant has no `-K` walk (`stack-walk` gives `#f`), so there `on`
would be `nok` without a sign.

Switches and walk hops are only reported: group A forks no
thread of its own. The count copy shows a few switches (anna 100,
prolog 1); not looked for.
The detail plan asked "nok: no check-only expiries". That can't tell
`nok` from `on`: the default `-K` is so big that `arm-chunk!` never
splits a slice in `on` either. So the check that tells them apart is
stack-limit 0 against above 0. `off` really has no expiry: 10^15 ns
is about 10^14 ticks or more, and nothing else in group A sets the
timer.

**Rounds.** As in S01: 1 warm-up, then 12 rounds, the order rotated
each round, so each config is first 4 times. `--quick`: 2 rounds, no
warm-up. The load wait and `BENCH_CPU` as in S01.

**Rows.** New, beside S01's S and E:

- `N prog config expiries switches checks quantum stack_limit
  tick_rate walk_hops mut prims_variant`: the count run.
- `Q prog config effect_% q1_% q3_%`: the median over rounds of the
  paired ratio t[p,c,r] / t[p,off,r], minus 1, and its quartiles.
  (Not P: P is the micro's process rows.)
- `U prog|all config delta_s q1_s q3_s expiries us_per_expiry`: the
  median over rounds of the paired delta t[p,c,r] − t[p,off,r], its
  quartiles, the count run's expiries, and µs per expiry. `all` is the
  delta of the sums over programs, and the summed expiries.
- `W prog|all delta_s q1_s q3_s effect_% q1_% q3_%`: only with both
  `on` and `nok`. The median over rounds of t[p,on,r] − t[p,nok,r]
  (same round), its quartiles, and the paired ratio minus 1 as in Q
  (n/a for `all`). The `-K` walk.
- H rows `mode-timer shipped`, `flags-CONFIG`, the test knobs, and
  one `count-PROG-CONFIG` line per count run.

`rows.awk` takes `-v base=off -v decides=on` from `run.sh`. E's role
is `decides` for `on` (not D267's `link`, which no longer exists).

**Verdict.** D267's rule and the IQR, as in S01 (see "Method"). Only
`on` counts. The walk's share is the `W` rows. It is at best a bound
here: at group A's depth the walk is 0 or 1 hops (walk-hops in the
smoke runs), a few ns per hop over about 4000 expiries, far under the
noise. That was the guess before the run; the Result refutes it.

**µs per expiry** (the 49 µs question of "Result"): U's delta over the
count run's expiries. It is bound by noise per program: on `rewrite`
about 3900 expiries against about ±0.8 s of noise is about ±200 µs. So
read it as a bound, with its q1 and q3. The micro of S07.T03a is the
precise number. `on`'s U includes the `-K` share (see W); the bare
expiry cost is `nok`'s U, or the micro's `us-per-expiry`.

**Limits.**

- `off` is not "no timer", only "no expiry". Chez counts ticks either
  way; what `off` keeps is the armed event path (see "What each
  difference means").
- The counts come from the count copy, not from the timed runs. The
  copy has about 8 KB more bytes and the same code.
- The sandbox gives only before/after numbers; the human's reference
  run decides (D267 (1)).
- Group A forks no thread of its own, so the 1000 ticks of `fork#`
  are not measured.
- Rotation: 12 rounds over 3 configs puts each config in each slot 4
  times.

### Result (M4, D314)

Data: `reference-m4.tsv` and `sandbox-m4.tsv` (the run's `timer.tsv`),
their tables `reference-m4-table.md` and `sandbox-m4-table.md`, and
`reference-m4-machine.txt`. Both runs: commit 7b7a29d (94d5df2 after
the rebase onto master, the same code), 12 rounds, from
`spikes/m4-reference.sh` (step `s4`). Reference (sandbox):

- `on` against `off`: E +0.924% (-0.006%), S 0.773% (2.729%).
  Reference reliable, sandbox unreliable (its `off` spread is 14 to
  30%, the reference's 0.9 to 3.7%). Verdict `below` in both.
- `nok` against `off`: E +0.030% (+0.447%), S 0.457% (1.248%).
- RSS of `on` -0.49% (-0.59%), GC time +0.33% (+2.14%).
- Per program, `on` against `off`, paired median: anna +0.60%
  (+0.91), infer -0.20% (-0.58), prolog +2.09% (+0.39), rewrite
  +0.80% (-0.72), veritas +1.59% (+2.47).
- Expiries (count copy), all programs: `on` 7021 (7054), `nok` 6942
  (6986), `off` 0.
- µs per expiry (U rows): `on` 186 (-159), `nok` -26 (-24). The
  `on` delta is 1.31 s (q1 to q3 0.24 to 1.70 s) over 7021 expiries.
  It includes the `-K` check's share (see the next item).
- `on` − `nok` (W rows, the `-K` check), same round: +1.41 s over the
  five programs (q1 to q3 0.96 to 2.00 s; sandbox +0.05 s). Paired:
  prolog +1.52%, rewrite +1.01%, veritas +1.23%, all with q1 above 0;
  anna and infer about 0. That is about 200 to 320 µs per expiry on
  the three. But against `off`, `on`'s cost shows only on prolog
  (+2.09%, q1 1.43%) and veritas (+1.59%, q1 0.54%). Rewrite's W
  is mostly `nok` below `off` (−0.98%, q3 −0.11%), a bias of the
  base that is not explained. The sandbox doesn't show W. `walk_hops`
  is the last walk only (0), so what inside the `-K` path costs is
  not known, and "deep stacks" is a guess.
- The micro's `expiry` rows: 0.45 (0.70) µs per expiry, with a shallow
  stack.

D267's parts: `on` 0.924% + the armed event path from
`m4-micro` (0.090%) = 1.014% (sandbox 0.157%). Under 2%. With
`m4-micro`'s `alloc` shape (upper end 0.145%) it is at most about
1.07%.

### Decision (M4, D314)

No stop-and-ask. Option A (D270) stands: one expiry per slice, armed
in every program. D274's open item is answered: the cost is not the
clock. The clock part (`nok` against `off`) is E +0.030% (+0.447%), a
delta of -0.18 s (-0.17 s): no cheaper clock. Where a cost shows
(prolog, veritas) it is the `-K` check's share. D270's 49 µs had a
similar ordering, not the same size (S01: 49 µs on rewrite over
61,894 expiries). The `fork#` 1000 ticks are not tuned (group A
never forks): a note for S08. So is the `-K` check's cost: look at
it in M5 (`on` against `off`: prolog +2.09%, veritas +1.59%).

## Rows (`R/timer.tsv`, tab separated)

S01 rows below. The S07 rows are in the section above.

- `H key value`: the run (commit, load at start, before the rounds
  and at the end, N, check ticks, configs, each took-effect count with
  the count it wanted).
- `K name value…`: cont.ss. `G name value…`: gc.ss. A check row says
  `ok` or `FAIL`, then the values it saw.
- `P tag …`: the micro scripts' process rows (wall, CPU, RSS).
- `C prog ticks_ms ticks_ms_mut slices min_ms med_ms p90_ms max_ms
  stack_words_max segs_max`: calibration (ticks per ms of wall between
  the first and the last expiry, and of that less the run's GC time)
  and the slices at N.
- `T prog config round run_minus_init init mut gc rss_kb wall cpu
  colls`: one timed run (colls from `-s`, −1 if missing).
- `S prog config median min max rss cpu spread`: per program and
  config (run_minus_init, s; spread = (max − min) / median, %).
- `E config effect_% noise_% reliable verdict role rss_% gc_%
  colls_% range_%`: see Method. role is `decides` for `link`, else
  `info`. noise_% is S, the IQR; range_% is the old S (max - min),
  kept to compare.
- `X ticks_ms min max max/min`: the tick rate's spread over the
  programs.

## Method (S01)

- **Build.** `make bench-build GROUP=a BENCH_HC=tools/trunk-hc.sh`, as
  `spikes/s2-trunk/run.sh`. Every exe must say `rts_way = vhc`.
- **Hook.** `hook.ss` writes one plain fasl object, compiled at
  optimize-level 2 (the runtime's level, D258). `run.sh` puts it in
  each exe after the `#!` line, before the runtime, as
  `spikes/s2-trunk/profile.sh` does (Note [Executable] in
  `vhc/backend/link.sls`). It imports only `(chezscheme)`, so it loads
  before the runtime. Its exit files are written by a wrapped
  `exit-handler`: the runtime ends through Chez's `exit` (see
  `spikes/s2-trunk/hook.ss`). It uses Chez internals (`#%$…`); the
  product reaches them through `(vhc runtime prims)` (spec §8.8).
  Arming before the runtime loads puts INIT in the timed span, and
  the fasls' top-level code ticks. That is harmless: INIT is taken
  off, and it is the same for every config. Nothing in `vhc/runtime/`
  sets `timer-interrupt-handler` or `set-timer`.
- **N.** One untimed `cal:100000` run per program gives ticks per ms.
  N = ticks/ms of `anna` × 20 (quick: its one program). Then one
  `slices:N` run per program gives the ms per slice at N, so the
  spread over programs shows how far a fixed N is from 20 ms.
  `clock`, `link` and `walk` re-arm every N/10 ticks and read the
  clock, as T03 maps `-C` to time.
- **The configs.** `link` is the one that decides D267: T03's
  one-thread path (the clock read at each expiry, a new slice when 20
  ms are over) plus D125's stack check as a walk from
  `$current-stack-link`, with no capture. That walk misses only the
  current segment's used part, less than one segment: cont.ss checks
  that it plus that part is the capture's walk. `walk` captures at
  each expiry, which a check does not need, and the capture is where
  the cost is (cont.ss (d)). `arm` and `clock` show the parts.
- **Took effect.** One run per config and program with
  `S4_COUNT_OUT`: the count file must exist (the hook is in). `arm`,
  `clock`, `link` and `walk` must have expiries, at a rate within
  0.5× to 2× of the run's time / ms per slice at N (× S4_CHECK_DIV
  for the last three), when 10 or more are expected. `clock`, `link`
  and `walk` need at least one new slice when the run is over 50 ms.
  `S4_TEST_NOHOOK=1` (no count file) and `S4_TEST_NOARM=1` (no expiry)
  must exit 2.
- **Load.** Before the rounds, `run.sh` waits up to `S4_LOAD_WAIT`
  seconds (default 20 min, polling every 30 s) for the 1-minute load
  to go under 1, then goes on anyway. The load is logged (H
  `load-rounds`) and the table warns when it is 1 or more.
  `reference.sh` waits the same way before its `timer` step.
- **Rounds.** Each round runs every program under every config, the
  config order rotated each round (`spikes/s2-trunk/variants.sh`); 10
  rounds over 5 configs put each config in each position twice.
  Each run is checked against `expected/`. The metric is
  `run_minus_init` (R's numerator, D256).
- **Why VHC's time is enough.** R = VHC time / GHC time per program,
  and GHC's time is the same for every config. So a change of p% in
  VHC's geometric-mean `run_minus_init` is a change of p% in the
  geometric-mean R. No GHC runs.
- **Effect and noise.** G[c,i] = geomean over programs of t[p,c,i] /
  t[p,base,i] in round i (paired: same round). E[c] = median over
  rounds of G[c,i], minus 1. S[c] = the interquartile range q3 - q1 of
  G[c,i] over rounds (linear interpolation between sorted values). The
  first version used the range, max G - min G. A single outlier run
  blew it up (prolog base, round 2 of the reference run: 23.8 s, the
  others 18.0 to 18.5), so T01b changed S to the IQR (the
  coordinator's call). `range_%` is the old S.
- **Memory.** Reported, not judged: per config against base, the
  median over rounds of the geomean RSS ratio, and of the ratio of
  summed GC time and of summed collections.
- **Reliability** (the coordinator's call, D267). `reliable` if there
  are 5 rounds or more and S ≤ 2%, S being the IQR (the range in the
  first version, which flagged both runs unreliable). The load does not
  decide it.
- **Verdict.** `below` if E + S/2 < 2%; `above` if E − S/2 > 2%;
  else `near`. Only `link`'s verdict counts. Unreliable or `near`: the
  human runs `reference.sh` on a quiet machine, and that run's verdict
  decides, even if it is itself flagged unreliable; its E and S are
  reported, and `near` or `above` on it is a stop-and-ask. `above`
  and reliable in the sandbox: the fallback (D267 (2)). Either way a
  stop-and-ask with the numbers.
- **Why the cost should be small.** Chez counts ticks at every
  nonleaf call whether a timer is set or not, with an event check
  every 1000 ticks (`s/library.ss`, `(event)`). An armed timer adds
  only the `timer → signal → keyboard → collector → restart-timer`
  chain per 1000 ticks and one handler call per expiry. The guess was
  that the 2% call would be limited by noise, not by cost. It was
  not quite so: on the reference run `rewrite` pays +3.9% for `link`
  in every round (see "Result"). The cost is the handler calls (every
  N/10 ticks), not the 1000-tick check.
- **Micro.** `cont.ss` and `gc.ss` run at `--optimize-level 2`, the
  runtime's level (D258). In `cont.ss` a "thread" runs in an empty
  continuation (`call-in-continuation` of `$null-continuation`, as
  T02 plans), recurses to depth D, captures `k` with `call/1cc` at
  the bottom and jumps out to a scheduler continuation. The scheduler
  walks `k`, collects, and resumes it. `gc.ss` (c2) runs D108's
  sequence in one handler call: collect, drain, re-register through a
  helper, then a collection of the object's generation reports it
  again. "Their generation" in D108 is the object's generation after
  the first collect, not the one just collected.

## Limits (S01)

- The sandbox is noisy: D258 saw single programs move 3-4 points
  between sessions. A 2% call there will likely come out unreliable.
- The 2% rule is on group A only (five interpreters).
- `(current-time 'time-monotonic)` allocates a time object. At about
  500 reads per second it was expected not to matter. `clock` did show
  a cost on `rewrite` (about 800 reads per second there; see "Result"),
  but one read per slice, as in D270, is about 50 per second. T03 can
  use a cheaper clock if S07 finds one.
- One N for all programs: the slice length differs per program by the
  tick-rate spread (the `C` and `X` rows).
- `walk` captures at every expiry; T03 captures only to switch. So
  `walk` is an upper bound for one thread.
- `link` runs the check every N/10 ticks (about 2 ms), more often than
  once per slice. That makes it an upper bound for option A and for
  D125's check.
- No allocation-limit check (D265) in `link` (the coordinator's call):
  it is one counter read per expiry, small next to the walk, so it
  makes `link` a little low, not high.

## Differences from GHC

- GHC's tick is a 10 ms OS timer; the scheduler switches every
  `ctxtSwitchTicks` (2 ticks, 20 ms by default, `-C`): two ticks per
  slice, one flag seen by the thread per slice. Chez's ticks are nonleaf
  calls: collections and C calls do not tick, so the 20 ms is checked
  on the monotonic clock in the handler.
- Chez checks at loop heads, so a loop that does not allocate is
  preempted. GHC needs `-fno-omit-yields` for that (T367).
- A second SIGINT kills the process by the signal, as GHC. But SIGINT
  is reset at the runtime's next safe point, not at delivery (D268).

## Quick run (sandbox quick, not a result)

The coordinator's `--quick` runs (rewrite only, 2 rounds, load about
3.6 on the first) checked the script. The second, after the fix round:
E arm -1.08, clock -1.18, link +0.69 (S 1.9), walk -1.02, all
unreliable by the rule. N was 5858520 ticks in the first run. Nothing
to learn from them; the full runs are below.

## Result

Two full runs, each 5 programs, 10 rounds, 1 warm-up, configs `base
arm clock link walk`, commit 99d9182, pinned (`BENCH_CPU=0`,
`S2_BUILD_CPUS=0-3`, `BENCH_JOBS=4`), Chez 10.4.1, trunk build.

- Sandbox: 2026-12-12, load 0.61 before the rounds (1.6 at the end).
  `sandbox.tsv`.
- Reference (the human, quiet machine, `reference.sh`): 2026-12-14,
  load 0.43 at the start, 0.61 before the rounds, 1.08 at the end.
  `reference.tsv`, `reference-machine.txt`.

**N and the slices.** N = 20 x ticks per ms of `anna`: 4078848
(sandbox), 3967987 (reference). The tick rate over the programs is 204k
to 315k per ms (sandbox) and 198k to 304k (reference): max/min 1.54 and
1.53. Ms per slice at N (median, and min to max over the slices; the max
is a slice with a collection, which does not tick):

| Program | Sandbox med (min to max) | Reference med (min to max) |
|---|---|---|
| anna | 20.2 (13.7 to 70.7) | 19.3 (13.2 to 69.4) |
| infer | 13.8 (11.1 to 59.0) | 13.6 (10.6 to 58.2) |
| prolog | 14.3 (13.4 to 56.7) | 14.3 (12.8 to 59.8) |
| rewrite | 12.7 (11.3 to 99.5) | 13.0 (10.9 to 98.0) |
| veritas | 18.9 (17.8 to 65.1) | 18.3 (17.3 to 62.4) |

**E and S per config** (E: median over rounds of the paired geomean
ratio, minus 1; S_iqr: the interquartile range of those ratios;
S_range: max - min, the first version of S). All in %. `link` decides
(D267).

| Config | Sandbox E | S_range | S_iqr | Verdict by IQR | Reference E | S_range | S_iqr | Verdict by IQR |
|---|---|---|---|---|---|---|---|---|
| arm | +1.15 | 6.01 | 1.03 | below | -0.08 | 6.53 | 1.04 | below |
| clock | -0.02 | 2.73 | 0.42 | below | +1.57 | 3.69 | 1.16 | near |
| link | +0.18 | 3.89 | 1.00 | below | +1.31 | 5.35 | 0.67 | below |
| walk | +1.84 | 1.91 | 1.01 | near | +2.58 | 5.92 | 0.97 | above |

With the range, as the rule was run: sandbox `link` unreliable and
near; reference `link` unreliable and near, so the human decided
(D270, option A). With the IQR every row is reliable and the reference
`link` would say `below`. The decision does not change. The IQR numbers
are information. The IQR is only the round-to-round noise inside one
run, and the two runs differ by more than their IQRs (`arm` +1.15 and
-0.08, `clock` -0.02 and +1.57, `link` +0.18 and +1.31). So "reliable"
here is weaker than it sounds: S07 must not trust the IQR alone, and
should also compare against these runs.

**Where the cost is** (reference run, per program: the median over
rounds of the paired ratio to base, minus 1, in %):

| Program | arm | clock | link | walk |
|---|---|---|---|---|
| anna | -0.2 | +0.1 | -0.3 | +1.5 |
| infer | +0.9 | +1.4 | +1.3 | +2.8 |
| prolog | -0.8 | +2.7 | +2.7 | +2.1 |
| rewrite | +0.5 | +4.5 | +3.9 | +7.2 |
| veritas | -0.7 | +0.4 | +0.3 | +0.4 |

`arm` is about 0 everywhere. `clock` and `link` cost about the same, so
the cost is the check rate (an expiry every N/10 ticks, about 2 ms,
with a clock read), not the arming and not the stack walk. On
`rewrite`, `clock` is above +3.2% and `link` above +1.4% in every
round. The sandbox run does not show it: there `arm` costs more than
`link` (`anna` +3.8 against +0.2, `rewrite` +3.0 against +0.8), all
drowned in noise. So the attribution to the check rate rests on the
reference run.

The cost per expiry on the reference run is large: `link` over base is
about 49 us per expiry on `rewrite` (3.05 s over 61894 expiries), about
39 us on `prolog`, 18 us on `infer` and about 0 on `anna`. The in-place
micro measures 0.3 to 2 us. The gap (10 to 25 times) is not explained,
and no config re-arms every N/10 ticks without the clock read, so the
runs cannot tell the extra expiries from the clock read. It matters for
`-C0` and for many threads, not for option A. T03 and S07 should look
(answered in the M4 Result above).

**Memory** (median over rounds; sandbox, reference): RSS `link` -0.12%,
+0.05%; `walk` +2.9%, +3.4% (the capture's segments). GC time `link`
+0.5%, -0.5%. Collections: `link` 0.00%; `walk` +0.26%, +0.33%.

**Walk at depth 10^2, 10^4, 10^6** (over the `$continuation-link`
chain; sandbox, reference): 3.1 ns, 6.9 ns, 341 ns and 3.1 ns, 6.7 ns,
365 ns, with 1, 3 and 126 segments. A walk allocates 0 bytes.
`$continuation-stack-clength` is the used stack in words: 1.01, 1.0001
and 1.000001 per one-word frame (101, 10001, 1000001 words).
`$continuation-stack-length` is the allocated segment: the sums are 485,
10529 and 1018097. A `call/1cc` capture costs 5.7 ns at depth 1000.

**The link walk.** The walk from `$current-stack-link`, plus the current
segment's clength, is the capture's walk, at every depth (999558 + 443 =
1000001 at 10^6) and in place (200 expiries, 0 mismatches). So the check
needs no capture.

**In place** (depth 10^6, N = 10^4, 2000 expiries, median of 3; ns per
expiry over base; sandbox, reference): re-arm only 254, 1895; link walk
265, 2069; capture 24785, 26826; capture and walk 27308, 30033. The
capture is the cost, not the walk. The base differs by 15% between the
two runs, so the small numbers are noise.

**One-shot continuations (cont.ss).** (a) A walk and a collect do not
promote a one-shot continuation: its top segment's length and clength
are the same before and after. (b) Resuming it gives the right result,
and it is then shot (`#<shot one-shot continuation>`). (c) A full
`call/cc` on top promotes it. (d) With the timer in place there are no
wrong results.

**gc.ss.** (a) A `(collect)` inside the `collect-request-handler` runs
(collections 1 to 2). (b) The guardian is empty at the handler's entry
and full after the handler's own collect; an explicit top-level
`(collect)` reports the object and does not call the handler. (c) The
object is in generation 1 after the handler; `(collect 0)` does not
report it again, `(collect 1)` does. (c2) D108's sequence works in one
handler call: collect, drain, re-register through a helper, then a
collect of the object's generation after the first collect reports it
again; a younger one does not. "Their generation" in D108 is that
generation, not the one just collected. An object still held in a local
is not reported. (d) The disable count in the handler is 1; a timer
expiry in the handler does not fire there, it fires after. The timer
handler itself runs with count 0 and the timer off (not measured here;
from Chez `s/library.ss`, `(event)`, about line 1216). (e) The handler is
not nested (max nesting 1, trip 8 MiB). (f) The handler's continuation
cannot be re-entered ("cannot return to the collect-request-handler"),
and no request is pending after an escape. (g) A handler that does not
collect is called again after 28, 28, 4 and 15 KiB. So the handler must
always collect, and it runs in a critical section.

**Decision.** The human chose option A (2026-12-15, D270): the timer is
armed in every program, one expiry per slice (as GHC's tick). The clock
read, the `-K` walk and the allocation check run only at that expiry,
not every N/10 ticks. T03 picks tick-count or real-time slices. S07
re-measures with the real handler. D270 has the full entry.

**GHC, for comparison** (9.14.1). An OS timer ticks every 10 ms of real
time. `handle_tick` (`rts/Timer.c`) sets a context-switch flag every
`ctxtSwitchTicks` = 2 ticks; the thread sees it at its next heap check.
`-K` is checked when the stack grows a chunk (`rts/Threads.c:553`). The
allocation limit is checked when a thread returns to the scheduler
(`rts/Schedule.c:1135`). The timer is on all the time; the threaded RTS
stops it after an idle GC. The non-threaded RTS (`doIdleGC` is false,
`rts/RtsFlags.c:181`) stops it after `idleGCDelayTime` with no
activity, without a GC (`rts/Timer.c`, the `ACTIVITY_DONE_GC` branch).
GHC takes two ticks per 20 ms slice, but the thread sees the flag once
per slice, and nothing is paid per call. Option A is the same.
