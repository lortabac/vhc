# Spike S10 (part 1): resuming frozen thunks, the new cases, D109 under a switching handler

M4/S02.T01. Not in the build, not in ci. Spec §8.2, §13 S10; D57,
D109, D122; result D277. Plan: `goals/m4/plans/s02-t01-plan.md`
(vhc-dev).

## Question

1. Do the resumption cases (§13 S10's, this stage's, and the ones the
   plan and the reviews added: 16 cases, 23 with variants) work on the
   real runtime with the frozen and resumed states? Which rules hold
   (notes 3, 5, 6, 9; the run rule; the mask rule; the reordered
   update)?
2. What does the normal path of `force-thunk` cost before and after
   the patches, in S01.T05's loop and in chez-pin's (the §8.2 bound,
   4.5 → 7.8 ns)? What would a `disable-interrupts`/`enable-interrupts`
   pair around both hot windows cost (the fallback)?
3. What do a delivery and a resume cost at 10³ and 10⁵ frames, and
   what do they keep alive?
4. Does D109 hold with a timer handler that switches threads at every
   check (while two or more threads are runnable), over the entry, the
   update, the freeze and the resume?
5. Does native GHC (9.14.1, non-threaded) agree with the cases where
   it can be asked?

## Usage

```
sh spikes/s10-resume/run.sh --quick SCHEME R              # agents: seconds
sh spikes/s10-resume/run.sh SCHEME R                      # the coordinator: the full sizes
sh spikes/s10-resume/run.sh [--quick] --ghc GHC SCHEME R  # plus the native GHC checks
```

SCHEME is the Chez binary, R an absolute dir outside the repo (fresh,
or one `run.sh` used before). Everything is written under R: the
generated `config.sls`/`platform.sls` per variant, `noobj/` (an object
dir that must stay empty: the runtime is compiled in memory, no `.so`
anywhere), `out/` (each process's rows, stderr, `/usr/bin/time` line,
and the `force-thunk` forms), `ghc/` (the native builds), `s10.tsv`
(all rows, also on stdout), `table.md` (the bench table).

| Step | Quick | Full |
|---|---|---|
| Cases: 2 variants × {fixed, reread, 10 naive copies} | yes | yes |
| `entry.ss` (window, race-head, race-reread) | yes | yes |
| Stress, `stress-reread` (the clean copy) | 10⁴ chains | 10⁶ chains |
| Stress, `stress` and the 3 broken copies | 2000 chains | 10⁴ chains |
| Stress, `stress-wakeafter` (hangs by design) | 10⁴ chains, bounded at 30 s | 10⁶, 300 s |
| Bench, `force` | 3 rounds × 10⁶ forces | 15 rounds × 5·10⁶ |
| Costs, kf by `call/cc` and by `call/1cc` | 21 repetitions | 101 |
| Wait for load < 1 before the bench (`S10_LOAD_WAIT`) | 0 s | up to 1200 s |

Env: `BENCH_CPU` (pins the stress, bench and cost processes with
`taskset`), `S10_LOAD_WAIT` (seconds; polls every 30 s, then goes on
anyway; the load is logged as `H load-bench`).

`--ghc GHC` builds each `ghc/*.hs` with GHC at `-O0` and `-O1`,
non-threaded, `-outputdir R/ghc/OPT/NAME`, runs it and compares its
stdout with `ghc/expected/` (`nested` runs twice, with `CD` and `DC`).

Exit: 0 ok; 1 a check failed (a K row FAIL in fixed or reread, a naive
copy that did not fail its target or failed elsewhere, a stress copy
not as expected, a patch that did not hit once, a library with an
object file, a GHC output not as expected); 2 anything else (setup, a
timeout, a process that crashed, the guard). The no-new-files guard
(`spikes/m2-bench/common.sh`) runs on every exit path: don't run the
spike while a `make` writes into the worktree.

## Files

| File | What |
|---|---|
| `run.sh` | The driver: generated libraries, every step, the checks, the rows |
| `load.ss` | Edits a library form as data (redefine, replace, add exports, append), one H row per patch; loads the patched runtime in memory |
| `patches.ss` | `(patch-set MODE)`: the patches per library, for every mode. The fixed set is the draft of T02 (sched, mvar, control, thread, exception) and T04 (thunk) |
| `cases.ss` | The cases. `cases.ss MODE`, one runtime per process |
| `stress.ss` | D109 under a switching handler (Method, "Stress") |
| `bench.ss` | `force`: ns per force for the copies; `cost`: delivery, resume, `call/cc`, memory |
| `rows.awk` | B rows to S and E rows and `table.md` (the S4 rule) |
| `entry.ss` | Is there a check between `force-thunk`'s read of `code` and the claim? And the race it allows, on the real runtime (Result) |
| `ghc/*.hs`, `ghc/expected/` | The native checks: `mask.hs`, `retry.hs`, `nested.hs` (the planner's), `unmask.hs`, `woken.hs` (the T01a reviewer's), `T3279.hs` (GHC's testsuite, as is) |

## Rows (`R/s10.tsv`, tab separated)

- `H key value…`: the run (commit, Chez, load, CPU) and, per process,
  the settings (level 2, no inspector information, the variant), each
  patch with its hit count (must be 1), and the object file of every
  `(vhc runtime …)` library (must be `#f`).
- `K case name ok|FAIL values…`: one check of a case (`out/cases-*.tsv`).
- `N what mode ok|FAIL detail`: the verdict of a cases run (per
  variant and mode), of `entry.ss`, of a stress copy.
- `X copy forces fires bad` (entry.ss window: head, reread), and `X
  race-COPY thunks forces run-twice wrong errors` (race-head,
  race-reread). `wrong`: forces that gave anything but the thunk's
  value, plus thunks left with a wrong value. The N entry row checks
  head's BAD = FORCES (so a Chez change that moves the check shows),
  reread's BAD 0 and race-reread's 0 0 0; race-head's counts are the
  finding, not checked (a timing race).
- `W mode key value`: a stress run (see Method, "Stress", for the keys).
- `B shape config round ns`: one timed bench run, ns per force.
- `S shape config median min max`, `E shape what effect_% noise_%
  reliable verdict role delta_ns`: `rows.awk`.
- `F copy lines`, `D copy copy same|differs`: the `force-thunk` form
  after cp0 (`out/forms/`), and the diffs.
- `C what shape depth kf reps median min max unit`: a cost. `M what
  shape depth kf value unit`: memory.
- `P tag wall_s cpu_s rss_kb`: one process (`/usr/bin/time`).
- `G name opt arg ok|FAIL`: one native GHC run.

## Method

- **Loading.** By shadowing (plan §B2). Each patched library is read
  from `vhc/runtime/`, edited as data (`load.ss`) and evaluated before
  anything imports it, in the order thread, exception, thunk, sched,
  mvar, control. The rest of the runtime then compiles from source in
  memory and binds to the copies. libdirs are
  `ROOT::R/noobj:R/v/VARIANT/build/gen` with an empty object dir;
  every `(vhc runtime …)` library must report `library-object-filename`
  `#f`. Level 2, no inspector information, as the build. One runtime
  and one mode per process. The bench's thunk copies are renamed
  (`(s10 bench after-1)`) instead, so several live in one process.
- **The patch list ↔ T02/T04** (`patches.ss`; the fixed set):
  - thread (T02): `handler-frame` gets `(mutable outer)`, uid
    `vhc:handler-frame-3`.
  - exception (T02): `raise-haskell-exception` writes the frame's mask
    (2, or 1 if saved 1) in a window before the escape (plan A6).
  - thunk (T04): records `frozen` (resume, dhead, stop, running, q,
    kind, id) and `resumed` (kf, owner, rec, outer, q); `force-thunk`
    tests the state before the update's writes (A3); `update-slow`
    re-reads the state in its own window and does the writes there,
    and wakes the waiters inside that window (see Result); `force-slow`'s
    frozen arm (resume, or wait on a running record) and resumed arm
    (wait); `resume!` (`kf` by `call/cc`); `update-resumed!`
    (re-freeze with `call/cc`, retire, `(kf v)`); `freeze-update-list!`
    with the run rule; `thunk-state` gives `frozen`/`resumed`.
  - sched (T02): `suspend!` and `block!` take `resume`; the safe points
    (i) to (iv) and the timer's marked spot (arm, deliver, enable,
    return); `deliver-pending!` (count 1: pop, `call/cc`, freeze, head
    := stop, mask from the frame, enable, escape; no frame: status 17);
    `s10-throw!` (a small throwTo: the thrower never blocks, T03's
    job).
  - mvar (T02): `block-on!` passes a retry per op.
  - control (T02/T04): the landings re-read `(current-thread)` and
    restore the frame's `outer`; `restore-mask!` to 0 is safe point
    (iii); `re-raise-update!` also handles a resumed thunk and its
    run's outer thunks, and wakes inside its window.
  - Spike only: counters, the hooks of cases 12, 13 and 15, the
    stress markers.
- **The rules** (plan Part A):
  - Delivery: one `call/cc` per delivery; the freeze goes one *run* at
    a time. A run is a maximal sequence of thunks whose frames are in
    one Chez continuation; a resumed thunk ends the run above it. The
    top run gets the new record (continue in `K`); the resumed thunk's
    old outer thunks are moved to it and the old record is retired;
    the run below gets "force the resumed thunk, then continue in its
    forcer's `kf`" (GHC's chained `AP_STACK`). Then the mask is set
    from the frame, before the escape (A6).
  - Resume: in `force-slow`'s window, `kf` by `call/cc`, the record
    runs on me, the inner thunks get my blackhole, the forced thunk
    becomes `resumed`, then `(resume)` at count 1. Nothing is done to
    the mask or the handlers. A thread that forces a thunk of a running
    record waits on it (status 2) until its re-freeze (note 6).
  - The reordered update (A3): `force-thunk` tests the thunk's state
    before the update's writes, and `update-slow` does the writes in
    its own window. So a resumed thunk stays on the update list until
    its re-freeze is done, and a delivery anywhere in between still
    finds it. This is robustness against where Chez puts its checks,
    not a fix for a bug the spike reproduced: the T01a review found no
    check between a body's return and `update-slow`'s window (its
    probes `t12.ss`, `cal2.ss`; the T01b review's `usarm.ss` takes the
    slow arm too), and the stress counts such fires (`us-fires`,
    `gap-deliveries`: 0). Why there is none: cp0 inlines `update-slow`
    into `force-thunk` (the F rows), and Chez's
    `strip-redundant-overflow-and-trap` drops the checks dominated by
    the calling arm's own check. If `update-slow` ever stops being
    inlined, its entry check lands in the gap; `us-fires` is the
    guard. Case 12 puts a delivery there by a hook to show what the
    old order would do (`naive-shape`).
  - The mask rule (A4): the resumed region runs at the forcer's mask;
    a mask frame in the region writes its saved state onto the
    current thread; nothing is restored at the update. GHC's, checked
    natively (`ghc/mask.hs`, `ghc/unmask.hs`). §8.2's sentence is kept
    as `naive-mask`.
- **The cases** (`cases.ss`, plan §B5 and the T01a fixes): 1 to 16,
  with 5a/5b, 8 in four variants (take, block! entry under mask 2,
  read, put), 10b, 11 in three orders (CD, DC, W). Each is one or more
  `K` rows; every Haskell-side thread is forked, main waits with
  bounded yields, so a hang is a FAIL row, not a hang. Thunk bodies
  count their parts, so "no replayed work" is "every count is 1".
  Every case ends with interrupts on. Both prims variants. The cases
  also run on `reread` (the fixed set with the entry read again, see
  Result): all ok.
- **The naive copies.** Each one is the fixed set with one rule
  changed, and must fail its key rows (the symptom where it can be
  shown) and nowhere outside its allowed cases (`run.sh`,
  `naive_key`, `naive_cases`): `naive-norefreeze` (the resumed update
  just returns: t2's rest runs twice), `naive-running` (forcing ignores
  a running record), `naive-segment` (one record for the whole list:
  D runs A's code), `naive-landing` (the landings keep the thread seen
  at entry), `naive-mask` (§8.2's rule), `naive-shape` (HEAD's
  writes-then-test), `naive-order` (no mask write before the escape),
  `naive-raise` (HEAD's raise funnel), `naive-start` (no safe point
  at a thread's start), `naive-noarm` (the marked spot does not
  re-arm the timer). What `naive-running` shows, honestly: C does not
  wait (key row `4 c-waits`); no duplicated work becomes visible,
  because C's second resume fails the walk's own assertion (B had
  relinked the inner thunk) and B's update then finds C's blackhole
  (a Chez error). The duplication the stage asks for is not shown.
- **Stress** (`stress.ss`, plan §B6). The fixed set with
  `window-debug?` on (`in-window?` around the hot windows), `in-tier2?`
  around the tier-2 windows (the freeze in `deliver-pending!`, a
  resume, `update-slow`'s window, the re-freeze), `in-us-entry?` from
  a body's return to `update-slow`'s window, `quick-switch-ticks` 1
  and the quantum 0. So sched's own `arm-timer!` sets `(set-timer 1)`
  while another thread is runnable: the handler runs at every check
  only while two or more threads are runnable (the checker at the end
  runs mostly alone, with the default slice). The handler counts the fire and
  the bad ones (`bad-hot`, `bad-t2`), notes a fire in the A3 gap
  (`us-fires`, and the thread for `gap-deliveries`), then calls
  sched's real `timer-expired!` (switch, and the marked spot). On a
  bad fire it only re-arms: a switch there would break the half-done
  write, so a broken copy still runs to the end and counts. Chez never
  fires with interrupts off, so a bad fire means a window let the
  count reach 0. Workload: 4 workers, a killer, a feeder. A worker
  takes a chain id, builds `t1 ⊃ t2 ⊃ t3` (bodies loop with calls; t3
  takes an MVar the feeder fills, for one chain in 3), swaps it into
  a 16-slot pool (the chain it evicts is forced to the end under
  `uninterruptibleMask_`), then, unmasked under its own `catch#`,
  forces its t1 and one random pooled thunk. The killer throws to a
  random worker that has nothing pending, until they are done (so the
  kills do not pile up). At the end a checker forces
  every pooled chain. Checks: `fires ≥ forces`, every value right,
  every body part run once (`counters-bad` 0), every chain done, no
  error, no unexpected exception, no record left running, interrupts
  on. Copies: `stress-reread` (the clean one: bad-hot 0, bad-t2 0);
  `stress` (the plan's entry: must trip bad-hot, the finding of
  `entry.ss`); broken `stress-claim` (a poll after the claim) and
  `stress-write` (a poll in the update's write arm): bad-hot > 0;
  `stress-freeze` (enable, poll, disable inside the freeze): bad-t2 >
  0; `run.sh` checks that each broken copy trips on every poll
  (bad-hot or bad-t2 = polls). `stress-wakeafter` (HEAD's order in
  `update-slow`: the waiters are woken after the enable) must not
  finish: a delivery at the wake call's check escapes before the wake,
  and the waiters block for ever (`finished #f`, `not-done > 0` at the
  bounded wait). The clean copy shows the wake path is taken
  (`updates-with-waiters > 0`). The broken copies sit on `reread`, so
  their trips are their own.
  W keys: `fires forces bad-hot bad-t2 polls us-fires us-resumed
  gap-deliveries gap-resumed updates-with-waiters waiters-woken
  (the queue's length at the wake, stale waiters too) deliveries
  run-rule-deliveries
  kills-caught resumes deliveries-KIND records-KIND wrong bad-exn errors
  not-done counters-bad running-left interrupts-on elapsed-ms`.
- **Bench** (`bench.ss force`, plan §B7). Copies of thunk, compiled in
  memory at level 2 under new names: `before-1/2` (HEAD),
  `after-1/2` (the fixed thunk patches), `reread-1/2`, `fallback-1`
  (the fixed patches with a disable/enable pair around both hot
  windows; the read is redone inside the first), and chez-pin's
  `force-on` (the bound's model: 7.8 ns on the reference machine) and
  `force-claim` (4.5 ns), verbatim, with their own records. Two loops,
  each in a library that imports the copy (so `make-thunk1` and
  `thunk?` are inlined as in generated code): shape A, S01.T05's loop
  (a fresh `thunk1` through a box, generic `+`, the force as an
  argument: the 8.2-8.4 ns figure); shape B, chez-pin's `loop-update`
  (a vector cell, `fx+`). `(collect)` before each timed run, one
  warm-up, then rounds; each round runs every config and shape once,
  the config order rotated. Stats (`rows.awk`, the S4 rule): per round
  the geomean of the two copies; E = median of the paired ratio minus
  1, S = its IQR; the control is before-2/before-1, and the margin is
  |E_ctrl| + S_ctrl/2; verdict `above` if E − S/2 > margin, `below`
  if E + S/2 < margin, else `near`; `reliable` with 5 rounds or more
  and S ≤ 2%. `after` decides; the others are for information.
- **The structural check.** Each copy's `force-thunk` after
  `expand/optimize` at level 2 (gensym numbers renamed), written to
  `out/forms/` and diffed (`D` rows). It is cp0's view of the library
  body as one `let`: exported setters are dead there, so the spike's
  hook calls fold away. Expected: before-1 = before-2, after-1 =
  after-2; before ≠ after (the moved test, and cp0 inlines
  `update-slow`, larger now, into `force-thunk`).
- **Costs and memory** (`bench.ss cost`, plan §B7). The fixed runtime
  (and `bench-kf1`: `kf` by `call/1cc`), quantum 10 s. At depth d =
  10³ and 10⁵, shape `below` (A recurses d frames, then `catch#` and
  forces `t1 ⊃ t2`; t2 self-throws) and `inside` (the recursion is in
  t2, inside the frozen region): `callcc` (one `call/cc` at depth d),
  `unwind-base` (d frames return with no delivery: the baseline),
  `delivery` (the throw to the handler: capture, freeze of 2 thunks,
  escape, landing), `after-landing` (from the handler to the end of
  A: A's frames return over the captured segments), `resume` (a new
  thread forces t1 until it has the value). Times are the monotonic
  clock minus its own cost (`C clock-overhead`). Memory: bytes
  allocated by a delivery and by a resume (median); `retained`: the
  live bytes after a full collection with one frozen pair held, less
  the same once it is dropped.
- **GHC checks** (`ghc/`). Expected outputs (`-O0` = `-O1`):
  `mask.hs` (A4's four rows), `unmask.hs` (case 6's unmask rows: "B
  caught late", E gets `(MaskedInterruptible,Unmasked)`), `retry.hs`
  (case 8: 42, 1, 1), `woken.hs` (case 14: 42, 1, 1, 1, True),
  `nested.hs` (case 11: 6, 15 and the log in both orders), `T3279.hs`
  (case 9: `2`, the testsuite's `T3279.stdout`).

## Limits

- The sandbox is noisy: quick mode (3 rounds) is never `reliable`;
  only `before`/`after` within one run mean much. The absolute 7.8 ns
  needs the human's reference run if the verdict is `near`.
- One runtime per process; the stress, bench and costs run the
  internal variant only (the cases run both).
- The spike's `s10-throw!` is not T03's `throwTo`: the thrower never
  blocks, and a masked target only gets the entry pushed.
- The stress's killer throws only to a worker with nothing pending,
  but a worker that gets a kill while masked takes it at its next
  unmask: about half the deliveries land right there
  (`deliveries-unmask`), so deep freezes and kills inside long
  resumed regions are a minority (`run-rule-deliveries` is in the
  tens).
- `fires ≥ forces` is a weak check: it only shows the timer was not
  dead.
- In the stress, deliveries land at `suspend!`'s landing and at the
  unmask, never at the timer's marked spot (`deliveries-timer` 0): a
  thread with an entry pending is switched out before its own timer
  expires. Case 10 covers the marked spot.
- Case 12 and case 13 put a delivery at an exact point with a hook
  (12: `update-slow`'s entry; 13: the `catch#` landing). Case 15 uses
  a real timer. No real check exists at case 12's point (Method,
  "the reordered update").
- `kf` by `call/1cc` is not a failure demo: in this construction the
  lower run escapes to the new forcer's `kf` at its outermost update
  and never returns into the shot frame, so both work (plan A2,
  probes `kf2.ss`, `kf3.ss`). `kf` is `call/cc` to not depend on
  Chez's segment splitting; the cost rows compare the two.
- The structural diff is cp0's view (Method), not the machine code.
- `retained` is measured in one process with a full collection: the
  number is the order of magnitude, not a precise size.
- No STM, no `prompt#`/`control0#` (part 2, S05.T01).

## Differences from GHC

- GHC gives every update frame an `AP_STACK` with its own frames and
  chains them by pointer, so a thunk frozen inside a resumed region
  needs nothing special. A Chez continuation cannot be cut at a frame:
  here one `call/cc` per delivery, a record per run, and the run below
  a resumed thunk continues as "force it, then its forcer's `kf`".
- GHC raises an async exception at the target's next safe point too,
  but blackholes lazily at each context switch (`threadPaused`); here
  thunks are claimed eagerly at entry (§8.2), which is why the read
  before the claim matters (Result).
- The mask rule is GHC's (native rows). §8.2's sentence is not.
- A thread woken by a put, then killed while runnable at mask 0, keeps
  the value (GHC's `PerformTake`; `woken.hs`, case 14). A thread taken
  off its queue by the throw retries its op at resume (`retry.hs`,
  case 8).

## Quick run (sandbox, not a result)

One `--quick` run (2026-12-15, commit a2f8723 + T01b and its review
fixes, staged), to check the scripts only; the GHC checks are from the
`--quick --ghc` run before the fixes (14 of 14 ok). The stress and the
race gave the same counts on reruns of the same code, but the waits are
bounded by real time, so small changes move them.

- Cases: every N row ok, both variants, fixed and reread; each naive
  copy fails its key rows only in its allowed cases.
- entry.ss: `head` BAD 100000 of 100000 forces, `reread` 0, both
  200001 fires (no new check). Race, HEAD's thunk: 451 of 100000
  thunks ran twice, 1502 wrong values, 0 errors; reread: 0, 0, 0.
- Stress, `stress-reread` (10⁴ chains): fires 1413240, forces 62739,
  bad-hot 0, bad-t2 0, us-fires 0, gap-deliveries 0,
  updates-with-waiters 1166 (1108 waiters), 4851 deliveries (2119 at
  `suspend!`, 2732 at an unmask, 33 under the run rule), 1440
  resumes, 234 re-freezes; wrong, errors, not-done, counters-bad,
  running-left all 0.
- `stress` (2000): bad-hot 6503. `stress-claim` 6000 = polls,
  `stress-write` 5471 = polls, `stress-freeze` bad-t2 565 = polls.
  `stress-wakeafter` (10⁴, 30 s): finished `#f`, not-done 2,
  updates-with-waiters 951, no bad fire.
- Bench (3 rounds, unreliable): ns per force, shape A before 7.71 and
  7.76, after 8.14 and 7.86, reread 7.96 and 7.95, fallback 12.70,
  force-on 7.82, force-claim 5.68; shape B before 8.75 and 8.55,
  after 8.75 and 8.75, reread 9.04 and 8.97, fallback 13.99,
  force-on 8.79, force-claim 6.06. E after +4.5% (A, above) and +0.7%
  (B, below); reread +2.9% and +3.8%; fallback +62% (+4.9 and +5.4
  ns). An earlier quick run gave after +0.4% and +1.6%: 3 rounds say
  nothing.
- Costs (kf `call/cc`): `call/cc` 70 ns at 10³, 191 ns at 10⁵;
  delivery 70-240 ns; resume 70-130 ns below the region at either
  depth, 3 µs (10³) and 0.29 ms (10⁵) inside; unwind baseline 0.6 µs
  and 59 µs. kf `call/1cc`: the same within noise. Retained: 66 KB and
  1.2 MB with the frames below the handler, 9 KB and 0.8 MB inside.

## Result

_To be filled in by the coordinator from the full run._

- Cases × variants: _todo_
- Naive copies: _todo_
- entry.ss (the read before the claim, the race and its wrong
  values): _todo_
- Stress, the clean copy at 10⁶ chains: fires, forces, bad-hot,
  bad-t2, us-fires, gap-deliveries, updates-with-waiters, deliveries
  per kind, run-rule deliveries, resumes: _todo_; the plan's copy, the
  broken copies, `stress-wakeafter`: _todo_
- Bench, both shapes: ns per config; E, S, verdict for after, reread,
  fallback, after-on: _todo_; the structural diffs: _todo_
- Costs at 10³ and 10⁵, kf `call/cc` and `call/1cc`: _todo_
- Memory: alloc per delivery and resume, retained: _todo_
- GHC: _todo_

## Decision

_The human's answers (stage question 1 and the plan §B9 batch) and
the coordinator's calls: todo._

## Draft D entry

For the coordinator. Fill in the blanks.

> | D277 | Spike S10 part 1 (M4/S02.T01; `spikes/s10-resume/`, README
> "Result"; §8.2, §13 S10; D57, D109, D122). A prototype of S02's
> delivery and resumption on the real runtime: thread, exception,
> thunk, sched, mvar and control are loaded from source in memory,
> under their own names, with the patches of `patches.ss` (the draft
> of T02 and T04). The cases (16, 23 with variants) pass in both prims
> variants; each of the 10 naive copies fails its own check. Native
> GHC 9.14.1 (non-threaded, -O0 and -O1) agrees on the 6 programs of
> `ghc/`. Settled:
> 1. A blocking primop frozen at a delivery is retried on resume
>    (`suspend!`/`block!` take `resume`; GHC's `stg_block_*`; `retry.hs`).
>    A thread woken by its op and killed while runnable keeps the
>    value (`woken.hs`). Amends D271 (5) and D272 (2).
> 2. The landings re-read `(current-thread)`; the frame's `outer` is
>    S05's (no active frame can be in an async frozen region). Amends
>    D234 (1).
> 3. The frozen state is a record per *run* of the update list (runs
>    are delimited by resumed thunks; a run below a resumed thunk `r`
>    continues as "force `r`, then `r`'s forcer's continuation", GHC's
>    `AP_STACK` chain; `nested.hs`). Forcing a thunk of a running
>    record blocks until the re-freeze. `k-forcer` is `call/cc`. The
>    update tests the state before its writes, so a thunk stays on the
>    list in the resumed state until its re-freeze is done. That is
>    robustness: no check sits there today (stress: … fires in that
>    gap), because cp0 inlines `update-slow` into `force-thunk` and
>    Chez strips the checks dominated by the calling arm's own
>    (`strip-redundant-overflow-and-trap`); the stress's `us-fires`
>    guards it. The waiters of a thunk are woken inside the update's
>    window, not after it: a delivery at the wake's call would escape
>    first and the waiters would wait for ever (`stress-wakeafter`,
>    HEAD's order: … chains left undone). Amends D57, D109 and D122.
> 4. `deliver-pending!` runs at count 1 and a resumer invokes `K` at
>    count 1; the timer's marked spot arms the timer, delivers, enables
>    and returns (note 9). Both raise funnels write the frame's mask
>    before the escape (GHC's Note [Apply the handler directly in
>    raiseAsync]).
> 5. The resumed region runs at the forcer's mask; mask frames inside
>    it write onto the forcer; nothing is restored at the update.
>    GHC's behaviour (`mask.hs`, `unmask.hs`); amends §8.2 and D57.
>    [the human's answer]
> 6. `force-thunk`'s read of `code` is before the calling arm's
>    interrupt check (Chez puts it at the arm's start, as D109 says),
>    so the claim acts on a stale read: a switch there and two threads
>    claim the same thunk. When the first one has finished, the late
>    claimer reads the value as its free variable, runs the body on it
>    and stores a wrong value over the right one: a wrong-value bug,
>    not only duplicated work (on HEAD's runtime: … of … thunks ran
>    twice, … wrong values, 0 errors). The fix reads `code` again
>    inside the calling arm, after its check; it adds no check (the
>    same fire count: the arm's check dominates and
>    `strip-redundant-overflow-and-trap` drops the rest) and costs …
>    ns. `rt-window.ss` must move its marker to the read (it starts at
>    the claim today, which is why it missed this), with HEAD's order
>    as a broken copy that must trip. M12's CAS claim makes the
>    re-read moot. Amends D109 ("from the claim" → "from the read the
>    claim depends on"). [the human's answer / the coordinator's
>    call]
>
> Numbers: ns per force, shapes A and B: before …, after …, reread …,
> fallback …, force-on …; E after … ± … (verdict …), reread … ± …,
> fallback … (+… ns). `call/cc` at a delivery … ns at 10³, … at 10⁵
> (O(1)); delivery …; resume … (below the region) and … (10⁵ frames
> inside); kf `call/1cc` …. Memory: … bytes per delivery, … per resume;
> a frozen record keeps A's whole stack, … at 10⁵ frames below the
> handler. Stress (10⁶ chains, a switch at every check while two or
> more threads are runnable): … fires, …
> forces, 0 bad hot, 0 bad tier 2, … deliveries, … resumes, every part
> run once; broken copies trip on every poll; HEAD's wake order
> loses wakeups.
> Rejected: per-thunk capture at delivery (cannot express one thunk's
> frames); the window fallback (+… ns, +…%); opus's deferral of the
> update → re-freeze gap (the reordered update needs no new safe
> point). |

**§13 S10, third column:** append

> **Part 1 done (M4/S02.T01, D277):** the resumption cases on the
> runtime (16 cases, both variants, 10 naive copies fail); normal path
> … → … ns (verdict …; the reread entry …); D109 holds under a handler
> that switches threads at every check while two or more threads are
> runnable (0 of … fires in a window),
> once the entry reads `code` again after its check; fallback +… ns.
> Part 2 (`prompt#`/`control0#`, the splice through `outer`) is S05.T01.
