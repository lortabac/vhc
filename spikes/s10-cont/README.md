# Spike S10 (part 2): `prompt#` and `control0#` on the runtime, the mask rules, the costs

M4/S05.T01. Not in the build, not in ci. Spec §13 S10; D57;
result D299. Plan: `goals/m4/plans/s05-t01-plan.md` (vhc-dev). Part 1
is `spikes/s10-resume/` (untouched: its patches no longer apply).
Runs on a5770d0 (T01's tree) only: T02 moved the records into
thread.sls, so the patches no longer load.

## Question

1. Do `prompt#`, `control0#` and the resume work on today's runtime,
   in both prims variants, for GHC's shapes (ContIO's `shift`/`reset`,
   the nondeterminism handler, 6000 frames, `k` used after the
   prompt returned), the capture failures, nested prompts resumed
   twice, a prompt inside a frozen run, the restart of D288 (10)?
2. The Chez facts: does a `call/cc` in a body run in the empty
   continuation take only the body? Is a `call/1cc` outer shot on the
   second resume?
3. Does GHC 9.14.1 agree, natively, on the six testsuite programs and
   four probes?
4. Q1: what does a mask frame cost on the normal path, before/after?
   GHC pushes one at every mask primop call (also when the mask stays)
   and under a handler entered at mask 0: `mask_`, a `bracket` shape,
   `mask_` inside `mask_`, a handler that runs.
5. What do `prompt#`, a capture, a resume cost at 10, 10³, 10⁵ frames,
   and what does a captured `k` keep alive?

## Usage

```
sh spikes/s10-cont/run.sh --quick SCHEME R              # agents and reviewers: seconds
sh spikes/s10-cont/run.sh SCHEME R                      # the coordinator: full sizes, load < 1
sh spikes/s10-cont/run.sh [--quick] --ghc GHC SCHEME R  # plus the native GHC programs
```

SCHEME is the Chez binary, R an absolute dir outside the repo. Run
with `env -u CABAL_DIR`. Everything is written under R: the generated
`config.sls`/`platform.sls` per variant (`v/`), `noobj/` (an object
dir that must stay empty), `out/` (each process's rows, stderr,
`/usr/bin/time` line), `ghc/OPT/NAME/` (the native builds),
`s10c.tsv` (all rows, also on stdout), `table.md` (the Q1 table).

| Step | Quick | Full |
|---|---|---|
| Cases: 2 variants × {fixed, mask-frames, kf1-outer, no-mask-frames} | stress 2000 | stress 10⁴ |
| Q1 bench (`bench.ss mask`), per variant | 3 rounds × 10⁵ calls | 15 rounds × 10⁶ |
| Costs (`bench.ss cost`), fixed and kf1-outer, per variant | 21 reps | 101 reps |
| Wait for load < 1 before the bench (`S10C_LOAD_WAIT`) | 0 s | up to 1200 s |

Env: `BENCH_CPU` (pins every Chez process), `S10C_LOAD_WAIT`.

`--ghc GHC` builds each `ghc/*.hs` but `ContIO.hs` at `-O0` and
`-O1` (`thunk_between` at `-O0` only), non-threaded, and compares
stdout, stderr and the exit status with `ghc/expected/`.
`cont_stack_overflow` gets its `all.T` options `-ki1k -kc2k -kb256`
natively (GHC's multi-chunk path; VHC drops them, D264).

Exit: 0 ok; 1 a check failed (a K row FAIL in fixed or mask-frames, a
negative mode that did not fail its key rows or failed elsewhere, a
patch that did not hit once, an object file, a GHC output not as
expected); 2 anything else (setup, a timeout, the guard). The
no-new-files guard (`spikes/m2-bench/common.sh`) runs on every exit.

## Files

| File | What |
|---|---|
| `run.sh` | The driver: the steps, the checks, the rows |
| `load.ss` | Part 1's loader, plus `(replace-in NAME LABEL OLD NEW)`: a replace inside one define only |
| `patches.ss` | `(patch-set MODE HERE)`: the patches per library, then `cont.ss` |
| `cont.ss` | `(s10c cont)`: `prim:newPromptTag^`, `prim:prompt^`, `prim:control0^`, the resume, the splices. The draft of `(vhc runtime cont)` |
| `cases.ss` | Cases 1-8 and the stress. `cases.ss MODE ROOT HERE [STRESS]` |
| `bench.ss` | `mask`: the Q1 bench; `cost`: costs and memory |
| `rows.awk` | B rows to S and E rows and `table.md` (part 1's, this bench's configs) |
| `ghc/` | `ContIO.hs`, `cont_simple_shift.hs`, `cont_exn_masking.hs`, `cont_missing_prompt_err.hs`, `cont_nondet_handler.hs`, `cont_stack_overflow.hs`, `T23513.hs`: copied unchanged from GHC 9.14.1's `testsuite/tests/rts/continuations/` (the testsuite's license, `testsuite/LICENSE`). `mask_between.hs`, `mask_two_catch.hs`, `stm_inside.hs`, `thunk_between.hs`: the planner's probes; `handler_cap.hs`, `same_mask.hs`, `copied_prompt.hs`, `nogrow.hs`: the reviewer's (`copied_prompt` has its own `newPromptTag` that returns the new `State#`: with ContIO's, GHC -O1 CSEs the two `newPromptTag#` calls into one tag). `expected/`: GHC 9.14.1's outputs |

## Rows (`R/s10c.tsv`, tab separated)

- `H key value…`: the run (commit, Chez, load, CPU), and per process
  (in `out/`): the settings, each patch's hit count (must be 1), each
  `(vhc runtime …)` library's object file (must be `#f`).
- `K variant mode case name ok|FAIL values…`: one check of a case.
- `N variant mode ok|FAIL detail`: the verdict of one cases run.
- `B variant shape config round ns`: one timed bench run, ns per call.
- `S variant shape config median min max`, `E variant shape what
  effect_% noise_% reliable verdict role delta_ns`: `rows.awk`.
- `C variant what depth mode reps median min max unit`: a cost (clock
  overhead subtracted). `M variant what depth mode value unit`: memory.
- `P tag wall_s cpu_s rss_kb`: one process (cases, bench, cost).
- `G name opt ok|FAIL [what differs]`: one native GHC run.

## Method

- **Loading.** As part 1: each patched library is read from
  `vhc/runtime/`, edited as data and evaluated before anything imports
  it, in the order thread, exception, thunk, sched, control, stm, then
  `cont.ss`. The rest of the runtime compiles from source in memory
  and binds to the copies. libdirs `ROOT::R/noobj:R/v/VARIANT/build/gen`,
  `--libexts .sls`, level 2, no inspector information. One runtime and
  one mode per process.
- **The patches** (`patches.ss`, the `fixed` set; T02, T03, T03b):
  - thread: the `prompt-frame` record (`tag outer head hdepth mdepth
    mask trec`), `prompt-tag`, `mask-frame-tag` and `mask-frame?`, the
    metacont helpers (`metacont-depth`, `push-prompt-frame!`,
    `pop-prompt-frame!`, `cut-metacont!`, `find-prompt-frame`, each a
    window), `landing-frame!` and `pop-to-frame!` (the landings). Here
    because thunk, sched, control and stm all need them.
  - exception: the raise funnel skips mask frames.
  - thunk: `frozen` gets `frames` (the live handler frames of a run,
    T03b); `freeze-update-list!` takes them; `refreeze!` keeps the
    ones whose head is a thunk of the re-frozen run; `resume!` calls
    `resume-splice-hook` in its window (cont sets it: thunk can't
    import cont).
  - sched: `deliver-pending!` and `has-handler-frame?` skip mask frames;
    the freezes of a delivery pass `'()` frames; no
    `frame-inside-thunk?` skip; `restart-from!` records the frames
    above the atomically frame whose head differs from its head, and
    cuts the metacont.
  - control: `catch#`'s push records `(metacont-depth t)`; its landing
    pops to the escape's frame (`pop-to-frame!`). `mask-frames` only,
    as GHC (rts/Exception.cmm 161-275, 596-604): every `with-mask`
    call pushes a mask frame (handler slot `mask-frame-tag`, mask =
    the mask before), also when the mask stays; `handle` pushes one
    (mask 0) under a handler entered at mask 0. The exit pops it and
    restores the mask read from the frame. No window around the push,
    as `catch#`'s: only the thread writes its list, and a delivery
    between the read and the write escapes past it. GHC's "don't grow
    the stack" pop of a same-kind frame is not ported: a known
    difference (Differences from GHC).
  - stm: the three pushes record the depth; the three landings pop to
    their frame. A retry escapes past `catchSTM#` frames without
    popping them, so the STM landings skip those (`stm-landing-frame`).
- **`prompt#`** takes its outer with `call/cc`, pushes a prompt frame,
  runs the body with `run-in-empty-continuation`. The body's exit
  (`exit-region!`) pops the top frame and calls its outer.
- **`control0#`** finds the innermost frame with the tag. It fails
  (`NoMatchingContinuationPrompt` by name, GHC's text, nothing changed)
  with no frame, if the head moved (a thunk under evaluation between)
  or if the trec is not the one at the push (an STM level between:
  C1). Else `call/cc` (kb), keep the frames above the matching one and
  the region's handler frames, set the prompt's mask (rule 1), cut
  both lists and drop the matching frame (GHC), and call `f` in the
  frame's outer.
- **The resume** `k m`: `call/cc` (r), push an end-of-region frame
  (tag `#f`, outer r), then copies of the frames above and of the
  handler frames, re-based by counts (`hdepth`, `mdepth`, the catch
  frame's `depth`: one delta each), with the resumer's head and trec.
  Rule 2: the capture mask, only with a mask frame in the region
  (GHC's `apply_mask_frame`). Rule 3: the outermost mask frame and
  every frame below it get the resumer's mask; with no mask frame, all
  do (T23513's catch frame). Then `m` runs in kb. Copies every time.
- **Frozen runs.** `resume!`'s hook pushes on the forcer the frames of
  the record whose head is a thunk from the record's dhead down to the
  forced thunk (the part that runs again): prompt frames from the
  record's metacont, handler frames from `frames`. Masks stay (the run
  runs at the forcer's mask, D278 (5)), heads stay (the thunks are on
  the forcer's list now).
- **Negatives.** `kf1-outer`: outers by `call/1cc`. Key row
  `4:resume-2`; case 2 may fail too (`nondet` resumes a region that
  holds a prompt frame copied into the region twice). `no-mask-frames`: today's
  `with-mask`; rule 2 iff the capture mask is not the prompt's; the
  end-of-region frame's exit sets the resumer's mask (Q1 (b)). Key
  rows `5:mask-between-2`, `5:mask-between-delivery`; case 5 only
  (`handler-cap`, `same-mask`, `deliver-at-resume` fail there too).
- **Case 5** runs in `mask-frames` and `no-mask-frames` only: without
  mask frames the rules have nothing to work on (T03 adds them).
- **The stress.** Two threads at quantum 0, each N times:
  prompt, capture, resume, inside `catch#` under `unmask` in a masked
  loop; a third thread kills them in turn. Checks: N iterations each,
  no wrong value, handlers and metacont back after each.
- **The Q1 bench.** Renamed copies of `control.sls`, `before` (today's
  `with-mask` and `handle`) and `after` (the mask frames as shipped
  in `mask-frames` mode), two each, over the fixed runtime. Shapes:
  `mask` = `mask_ (return ())` at 0; `bracket` = `mask_ (catch
  (unmask (return ())) h)`; `same` = `mask_ (mask_ (return ()))` (the
  inner call keeps the mask: free today); `handler` = `catch (throw
  e) h` at 0 (the handler runs). Rounds rotate the config
  order. `rows.awk`: E = median paired ratio − 1, S its IQR, the
  margin from before-2/before-1; reliable at ≥ 5 rounds and S ≤ 2 %.
  The number for Q1 is the `after` delta in ns per call.
- **Costs.** Rep-major over depths 10, 10³, 10⁵: `prompt-empty`
  (entry + exit, per call, loop of 10⁴), `unwind-base` (d frames
  return), `capture` (`control0#`'s call to `f`'s entry, region d
  deep), `capture-under` (d frames under the prompt, body 10),
  `resume` (`k m` to `m`'s entry), `exit` (`m`'s return to the
  resumer: d frames return through Chez's reinstated stack, then the
  end frame), `resume+exit`. Memory: `alloc-capture`, `alloc-resume`
  (to `m`'s entry), `alloc-resume+exit` (through the exit: the frames
  Chez copies back), `retained` (live bytes with one `k` held, less
  after it is dropped). A mask frame and its pair are 80 bytes (the
  7-word record is rounded up to 8).
- **GHC programs, and the rule each line shows.** `cont_exn_masking`:
  line 1 rule 1, line 2 rule 2, line 3 rule 3. `T23513`: line 1 of
  each block rule 2 not applied (no mask frame in the region), line 2
  the handler, line 3 the catch frame re-based. `mask_between`: line 1
  rule 2, line 2 rule 3 (the resumer's mask). `mask_two_catch`
  (`mask_` then `uninterruptibleMask_` in a `catch`): with `pure ()`
  the lines are rule 2, the inner frame's saved mask, then the
  resumer's twice (rule 3). With a throw, the handler runs masked at
  the resumer's level, then the resumer's mask comes back (the catch
  frame below the outermost mask frame is re-based). `handler_cap`:
  the unmask frame under a handler entered at 0 is in the region
  (rules 2 and 3 again). `same_mask`: a mask call that keeps the mask
  still has a frame. `copied_prompt`: a copied prompt frame gets the
  resumer's mask. `stm_inside`: C1. `thunk_between`: the head check
  (the second line looks the same whether the thunk re-raises or the
  capture fails again).
- **More rows** (from the review): `2:nested-share` and
  `2:resume-deeper` (copies not shared, `dm` re-based),
  `4:copied-prompt` (`dh`, a copied prompt's mask), `5:handler-cap`,
  `5:same-mask`, `5:deliver-at-capture` and `5:deliver-at-resume` (a
  pending kill goes when the mask drops to 0 at capture or resume),
  `6:b-copy-depth` and `6:b-control0-fails` (the frozen splice's `dm`
  and head), `7:retry-past-catchSTM`, case 8 at `inside < 0.6 ×
  outside`; round 2: `5:prompt-above-mask` (a prompt inside the
  region's outermost mask frame keeps its mask), `5:no-grow-known-diff`.

## Limits

- One runtime per process; the stress is small (quick 2000).
- `retained` is an order of magnitude, not exact.
- The `k` passed to `f` is a Scheme procedure, not a Haskell function
  value: T02 must make it one per `(vhc runtime apply)`.
- No codegen: the cases call the primops from Scheme.
- Case 8's numbers are words of the link walk, internal only.
- By reading, not shown: the windows of the metacont helpers (no
  probe hits the gap); `refreeze!`'s filter (the resume hook filters
  by the run again, so keeping every frame shows no difference; the
  filter only frees memory).
- VHC must never merge two `newPromptTag^` calls (State# is erased).
  Today it doesn't (`read_write_effect`, no CSE pass): a T02 note.

## Differences from GHC

- The matching prompt is removed as in GHC, but the region's exit
  needs a frame to pop: one end-of-region frame per resume.
- `-K` doesn't count the frames under a prompt (case 8: the walk stops
  at `$null-continuation`). A §11 line (T04/T05).
- Mask frames are records on the handler list, not stack frames.
- GHC's mask primops pop a ret frame of the same kind on top of the
  stack instead of pushing (`Exception.cmm` 166-172): `unmask (block
  X)` in tail position leaves no mask frame in the region, so X
  resumes at the resumer's mask. VHC can't see tail position and
  keeps both frames, so rule 2 applies: at a resumer at 0 VHC runs X
  at 2, GHC at 0 (`nogrow.hs`, row `5:no-grow-known-diff` checks
  VHC's value and shows GHC's). A §11 note for T03.
- The one-shot headroom of part 1 stands (outers are `call/cc`).

## Quick run (sandbox, not a result)

`run.sh --quick --ghc`, 2026-12-26, after the review fixes: exit 0.

- N rows: fixed and mask-frames all K rows ok (63 and 79 rows), both
  variants. kf1-outer: 4 FAIL rows (`4:resume-2`, `4:inner-exits`,
  `2:nondet`, `2:no-errors`, all "attempt to invoke shot one-shot
  continuation"). no-mask-frames: 8 FAIL rows (`5:mask-between-2`
  prints `2 0 2 0`, `5:mask-between-delivery` delivered
  `inside-region`, `5:two-masks-catch`, `5:handler-cap`,
  `5:same-mask`, `5:deliver-at-resume`, `5:no-grow-known-diff`,
  `5:prompt-above-mask`).
- G rows: 27 of 27 ok.
- Q1, after vs before, ns per call (3 rounds say little; internal /
  portable): `mask_` 9.9 → 16.4 (+6.6) / +6.3; `bracket` 46 → 60
  (+13.5) / +12.5; `same` 13.3 → 30.9 (+17.5) / +17.1, two frames
  where today has none: about +11 for the inner call on top of
  `mask_`'s; `handler` 41 → 49.5 (+8.3) / +7.7.
- Costs, internal, fixed: `prompt#` 37 ns; capture 50-150 ns at every
  depth, `capture-under` 50-110 ns; resume+exit 0.65 µs at 10, 3.2 µs
  at 10³, 0.29 ms at 10⁵ (unwind alone 0.066 ms); retained 8 bytes per
  frame (0.8 MB at 10⁵); allocated: 304 bytes per capture, 464 to
  `m`'s entry; through the exit O(frames), and it varies with Chez's
  stack state: 4.6 KB at 10³ here, 400 KB at 10⁵. T03 note:
  `pop-mask-frame!` can skip `restore-mask!` when the mask doesn't
  change. Portable: `prompt#` 87 ns, the rest about the same.
  kf1-outer: no difference beyond the noise.

## Result

Coordinator's full run, 2026-12-26, d536273 plus this spike, load
0.65-0.89, pinned to one CPU (`BENCH_CPU=3`), 15 bench rounds, 101
cost reps. Exit 0.

- Cases: `fixed` and `mask-frames` all K rows ok, both variants.
  `kf1-outer` fails its 4 key rows only; `no-mask-frames` its 8 case 5
  rows only. Stress: 10⁴ iterations per thread, no wrong value.
- GHC 9.14.1: 27 of 27 (14 programs at -O0, 13 at -O1).
- Q1, ns per call (internal; portable deltas in brackets):

  | Shape | Before | After | Delta |
  |---|---|---|---|
  | `mask_` | 9.2 | 14.8 | +5.5 (+5.4) |
  | `bracket` | 43.3 | 57.1 | +13.5 (+11.7) |
  | `mask_` in `mask_` | 13.4 | 30.4 | +17 (+16) |
  | handler at 0 | 38.8 | 47.2 | +8 (+7.2) |

  Controls within 0.6 ns. Handler, internal: the `after-1` copy gave
  62 ns, `after-2` 47 ns (same code; a placement outlier); the
  portable pair agrees on 47. A mask frame is 80 bytes.
- Costs (internal; portable): `prompt#` entry+exit 35 ns (84);
  capture 50-110 ns at any depth (90-170); resume+exit 0.40 µs at 10,
  3.2 µs at 10³, 0.29 ms at 10⁵ (0.45 µs, 3.3 µs, 0.30 ms); an unwind
  alone is 0.065 ms at 10⁵. `kf1-outer` costs the same.
- Memory (internal): 304 B per capture, 464 B to `m`'s entry; through
  the exit 624 B at 10, 4.6 KB at 10³, 400 KB at 10⁵; a held `k`
  keeps 8 bytes per frame (801 KB at 10⁵). Peak RSS 48 MB per process.

## Decision

D299 (`docs/spec.md` §15) lists what is settled (1)-(8). For T02,
T03, T03b: `call/cc` outers; the matching prompt dropped at capture;
one end-of-region frame per resume; frames copied per resume and
placed by counts; landings pop to the escape's frame and cut the
metacontinuation; the trec check by `eq?`; frozen runs keep the
frames whose head is a thunk of the part that runs again.

Q1 goes to the human with the table above: (a) mask frames at every
mask primop call and under a handler entered at mask 0, about +5 to
+17 ns per call and 80 bytes, GHC's rules but for the same-kind pop
(`nogrow.hs`); (b) no frames, no cost, the hole `mask_between` shows.

## D entry

See D299 in `docs/spec.md`.
