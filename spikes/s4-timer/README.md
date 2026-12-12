# Spike S4: the armed timer, the stack-segment walk, collect in the handler

M4/S01.T01. Not in the build, not in ci. Spec §13 S4; D93, D125, D126,
D108; the decision rule is D267.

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
sh spikes/s4-timer/reference.sh OUT              # the human's reference run
```

SCHEME is the Chez binary (absolute). R is an absolute dir outside the
repo, fresh or one `run.sh` used before. Configs go after R (`base arm
clock link walk` by default; `base` always runs).

- `--micro` needs no `BOOT_DIR`, `TRUNK_OBJ` or `bench/a`. Agents can
  always run it.
- `--quick` builds `rewrite` with `make bench-build GROUP=a`: a check of
  the script, run by the coordinator. Not a result.
- The full run: five programs, `slow` mode, 1 warm-up and 10 rounds
  (two rotations of the 5 configs), every config. About 2.5 h, plus up
  to 20 min of waiting for the load before the rounds. Run it in the
  background under `timeout -k 10 14400`.

Env: `BOOT_DIR`, `TRUNK_OBJ` (required, except for `--micro`),
`BENCH_CPU` (pins the runs), `S2_BUILD_CPUS` (pins the build),
`BENCH_JOBS`, `S4_PROGS`, `S4_TICKS` (N, in place of the calibrated
one), `S4_CHECK_DIV` (clock, link and walk re-arm every N/div ticks,
default 10, about 2 ms), `S4_LOAD_WAIT` (seconds to wait for the load
to go under 1 before the rounds; default 1200, quick 0).
`S4_TEST_NOHOOK=1` and `S4_TEST_NOARM=1` are only to test the
took-effect check: the first runs plain exes, the second loads the hook
but never arms. Both must exit 2.

Exit: 0 ok; 1 wrong result (an output not as `expected/`, a rts_way
not vhc, a cont.ss or gc.ss check); 2 anything else (setup, build,
timeout, a config that did not take effect). The no-new-files guard
runs on every exit path.

## Files

| File | What |
|---|---|
| `run.sh` | The driver: micro, build, hook, calibration, took-effect check, rounds, stats |
| `hook.ss` | Writes the hook object (see Method, "Hook"). `S4_TIMER` picks the config at run time, so every config runs the same bytes |
| `rows.awk` | T rows to S, E and X rows, and `table.md` |
| `cont.ss` | Part 3: the walk, one-shot facts, the timer in place |
| `gc.ss` | Part 4: the handler and guardian facts |
| `reference.sh` | The human's driver (from `spikes/s07-reference.sh`): steps `setup micro timer` |

`S4_TIMER` values (`hook.ss` has the details): empty (base),
`arm:N`, `clock:N:MS`, `link:N:MS`, `walk:N:MS`, `cal:N:OUT` (calibration),
`slices:N:OUT` (ms per slice at N, deepest stack). `S4_COUNT_OUT`:
the expiries and the new slices of a run, for the took-effect check.

## Rows (`R/timer.tsv`, tab separated)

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
  colls_%`: see Method. role is `decides` for `link`, else `info`.
- `X ticks_ms min max max/min`: the tick rate's spread over the
  programs.

## Method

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
  off, and it is the same for every config. Nothing in `vhc/runtime/` sets `timer-interrupt-handler`
  or `set-timer`.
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
  rounds of G[c,i], minus 1. S[c] = max G − min G.
- **Memory.** Reported, not judged: per config against base, the
  median over rounds of the geomean RSS ratio, and of the ratio of
  summed GC time and of summed collections.
- **Reliability** (the coordinator's call, D267). `reliable` if there
  are 5 rounds or more and S ≤ 2%. The load does not decide it.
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
  chain per 1000 ticks and one handler call per expiry. So the 2%
  call is most likely limited by noise, not by cost.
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

## Limits

- The sandbox is noisy: D258 saw single programs move 3-4 points
  between sessions. A 2% call there will likely come out unreliable.
- The 2% rule is on group A only (five interpreters).
- `(current-time 'time-monotonic)` allocates a time object. At about
  500 reads per second it does not matter. If `clock` shows a cost,
  T03 can use a cheaper clock.
- One N for all programs: the slice length differs per program by the
  tick-rate spread (the `C` and `X` rows).
- `walk` captures at every expiry; T03 captures only to switch. So
  `walk` is an upper bound for one thread.
- `link` runs the check every N/10 ticks (about 2 ms), more often than
  once per slice. That makes it an upper bound for D125's check too.
- No allocation-limit check (D265) in `link`: it is one counter read
  per expiry, small next to the walk.

## Differences from GHC

- GHC's tick is a 10 ms OS timer; the scheduler switches every
  `ctxtSwitchTicks` (20 ms by default, `-C`). Chez's ticks are nonleaf
  calls: collections and C calls do not tick, so the 20 ms is checked
  on the monotonic clock in the handler.
- Chez checks at loop heads, so a loop that does not allocate is
  preempted. GHC needs `-fno-omit-yields` for that (T367).
- A second SIGINT kills the process by the signal, as GHC. But SIGINT
  is reset at the runtime's next safe point, not at delivery (D268).

## Quick run (sandbox quick, not a result)

The coordinator's `--quick` run, to check the script only:

- N: _todo_ (calibrated on rewrite).
- E arm/clock/link/walk: _todo_; S: _todo_; load before the rounds:
  _todo_.

## Result

_To be filled in by T01b from the full run (and the reference run if
needed)._

- N and its spread over the programs: _todo_
- ms per slice at N (min/median/p90/max) per program: _todo_
- E and S per config, reliable, verdict (`link` decides): _todo_
- RSS, GC time and collections per config: _todo_
- Walk cost per depth (ns) and segments: _todo_
- One-shot facts (a), (b), (c), (d) of cont.ss: _todo_
- The link walk check (cont.ss): _todo_
- gc.ss facts (a) to (g), (c2): _todo_
- Decision: _todo_

## Draft D entry

For the coordinator (T01b). Fill in the blanks.

> | D270 | Spike S4 (M4/S01.T01; `spikes/s4-timer/`, `timer.tsv`,
> `table.md`, README "Result"; §8.5, §8.6, §13 S4; D93, D108, D125,
> D126, D267). Method: group A's five programs built with
> `tools/trunk-hc.sh`, a hook object spliced after each exe's `#!` line
> reads `S4_TIMER`, so every config runs the same bytes; slow mode,
> 1 warm-up and 10 rounds, the config order rotated each round,
> pinned (`BENCH_CPU=…`), load before the rounds …; metric `run_minus_init`
> (a p% change of VHC's geomean is a p% change of the geomean R). (1)
> Tick rate: … ticks/ms on anna, … to … over the programs (max/min
> …); N = …; ms per slice at N: …. (2) Effect E and noise S per
> config: link (decides) … ± …, verdict …; for information arm … ±
> …, clock … ± …, walk … ± …; reliable …; RSS …, GC time …,
> collections …. [Reference run: …]. (3) Walk: depth 10² … ns, 10⁴ … ns, 10⁶ …
> ns (… segments); allocation of the walks …; `$continuation-stack-clength`
> per one-word frame … (the unit), `$continuation-stack-length` of a
> one-shot continuation … ; a walk from `$current-stack-link` plus
> the current segment's used part … the capture's walk. In place at
> depth 10⁶ with N = 10⁴: re-arm only … ns per expiry, link walk …
> ns, capture … ns, capture and walk … ns. (4)
> One-shot: after the walk and a collect `k` is … ; resuming it gives
> … and it is then …; a full `call/cc` on top … . (5) gc.ss: (a) a
> collect in the handler …; (b) the guardian at the handler's entry
> …, after its collect …; a top-level collect …; (c) an object
> re-registered through a helper that keeps no reference: a collection
> of its current generation (…) …, a younger one …; (c2) in one
> handler call, collect, drain, re-register, then a collection of the
> object's generation after the first collect (…) …, a younger one
> …; so D108's "their generation" is …; the guard (still in a local)
> …; (d) disable count in the handler …, a timer expiry in
> it …; (e) allocation past the trip in the handler …; (f) re-entering
> the handler's continuation …, the pending request after the escape
> …; (g) a handler that does not collect is called again after … KiB.
> What the handler may do (S04.T01/T02): … . (6) Decision: …
> [armed always / the fallback]. Consequences: T02/T03 (…), S02.T05
> and S02.T06 (…), S04.T02/T03 (…). [If (3) confirms it: amends D125
> and §8.5 to the `link` design: a walk from `$current-stack-link`
> plus the current segment's `$continuation-stack-clength`, no
> capture, in words.] |
