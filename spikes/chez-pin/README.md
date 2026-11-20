# Chez pin spikes

Checks done when the project pins its Chez version (spec §8.8). Not part
of `make ci`. S07 adds its own sections here.

## Primitive tables (§14 item 6)

`prims-diff.ss` compares the exports of a Chez with the tables of
`checker/prims/chez.scm`. It imports only `(chezscheme)`, needs no
`build/`, and runs from the repo root. Always run it with `--script`
under `timeout`: piping forms into the REPL can loop on a broken pipe.

    timeout 300 scheme --script spikes/chez-pin/prims-diff.ss list
    timeout 300 scheme --script spikes/chez-pin/prims-diff.ss check

- `list`: one line per export, `LIB NAME KIND MASK`, tab separated and
  sorted. LIB is `(chezscheme)`, `(scheme)`, `(chezscheme csv7)`,
  `(scheme csv7)` or an `(rnrs …)` library; KIND is proc or syntax
  (`value` for a non-procedure, which does not happen today); MASK is
  `procedure-arity-mask`. Two header lines give the version and the
  `(scheme-environment)` count.
- `check`: the table names are exported, the counts of every signature
  are accepted by the arity mask, and every `r6rs:X` twin of a table name
  is in the table. It prints the number of table names and of `r6rs:`
  exports, and exits 1 on a problem. With no argument the script runs
  both modes.

To compare two Chez versions:

    timeout 300 OLD --script spikes/chez-pin/prims-diff.ss list > build/old.txt
    timeout 300 NEW --script spikes/chez-pin/prims-diff.ss list > build/new.txt
    diff build/old.txt build/new.txt

`check` reads the table with its own copy of the §2.3 grammar, so it can
drift from `(checker sigs)`. `tests/unit/prims.ss` is the real test.

### Result: Chez 10.3.0 against 10.4.1 (the pinned one)

| change | names |
|---|---|
| new, in `(chezscheme)` and `(scheme)` | `char-indic-break-property` (mask 2), `cost-center-name` (mask 2), `current-errno-source` (mask 3, a parameter) |
| removed | none |
| arity | `make-cost-center`: mask 1 to 3 (an optional name) |
| `(rnrs …)` libraries | no change; 57 `r6rs:` names in both |
| syntax keywords | no change |

1712 names in `(scheme-environment)` on 10.3.0, 1715 on 10.4.1. None of
the new names is in the tables or used, so the tables and
`tests/unit/prims.ss` are unchanged. `check` exits 0 on both versions.
(The 10.4.0 release notes do not add the `flfma` flonum procedures:
those are 10.5.0.)

## Micro-benchmarks (§8.1, §8.2, §8.5, §8.10, §12 req. 1)

`micro.ss` times small loops and measures object sizes. `micro.sh` runs
it and adds the process rows:

    timeout 600 sh spikes/chez-pin/micro.sh SCHEME [SCRATCH]

About 30 s per binary. SCRATCH defaults to `build/spikes/chez-pin`; it
gets `micro.out` (the rows of `micro.ss`) and `micro.time`
(`/usr/bin/time`). Nothing else is written: the library is compiled in
memory by `load`, no `.so`. stdout is TSV: `H key value` rows first
(chez, date, binary, cpu), then rows `tag chez value min max unit runs
note`. Exit 1 is a wrong loop result (or, on 10.3.0, a wrong size),
exit 2 a bad setup (no `--optimize-level 3`, bad `MICRO_N` /
`MICRO_RUNS`).

- `MICRO_CPU=N` runs on CPU N (`taskset -c N`). Off by default. The
  2026-11 feasibility runs were pinned to CPU 2
  (`docs/feasibility-check.md`). This machine mixes core types, and in
  the T01 review CPU 2, 10 and 20 gave loop times up to about 2× apart
  (under load). Whether the reference run pins is the human's call.
- `MICRO_N` (iterations, default 10⁸) and `MICRO_RUNS` (counted rounds,
  default 5) are for development only. The reference run uses the
  defaults.

### Rows

| Row | Spec | Old value (10.3) | What it measures |
|---|---|---|---|
| `micro.loop-empty` | — | — | the loop below with an `eq?` test: the overhead |
| `micro.thunk-parent` | §8.2 l. 3497 (§8.1 l. 3426 relies on it) | 1.4 ns | `thunk?`, a check on the non-sealed parent type |
| `micro.thunk-sealed` | same | 1.2 ns | `thunk2?`, a sealed type |
| `micro.update-off` | §8.2 l. 3658 | 3.6 ns ("off") | a trivial thunk evaluated: no claim, no update list |
| `micro.update-claim` | same | 3.6 ns ("off") | the same with the blackhole claim, no update list |
| `micro.update-on` | same | 7.2 ns | the full §8.2 entry and update |
| `micro.update-*-gc`, `-gc-count` | — | — | GC real time per iteration (part of the row) and collections per run |
| `micro.arity-direct` | §8.5 l. 3798 | 0.25 s | 10⁸ calls of an unknown procedure |
| `micro.arity-mask` | same | 0.54 s | the same, checked with `procedure-arity-mask` |
| `micro.arity-code-mask` | same | 0.47 s | checked with `#%$code-arity-mask` of `#%$closure-code` |
| `micro.arity-record` | same | 0.82 s | a sealed record `fun` (`arity`, `proc`), arity checked |
| `size.thunk-1fv/2fv/3fv` | §8.10 l. 4153 | 32 / 32 / 48 | thunk records, 1–3 free variables |
| `size.double`, `size.just`, `size.pair` | same | 16 each | a flonum, a 1-field record, a pair |
| `size.tuple3` | same | 32 | a 3-field record |
| `size.chr-term-cell` | §12 req. 1 l. 4593 | 64 | the old YCHR list cell: a `term` record (functor, argument vector) holding `(vector H T)` |
| `compat.*` | as the `micro.*` row | as above | the same loops in top-level style (see *Reconstruction*) |
| `micro.process-wall/cpu/rss` | — | — | the whole run: wall, user + sys, max RSS (D117) |

The stage file says "§8.1 l. 3497": that line is in §8.2 (the Layout
paragraph). §8.1 l. 3426 ("`thunk?` checks the common parent record
type … inlined by Chez") relies on it.

### Method

- The `micro.*` rows are in a library, `(chez-pin micro)`, compiled at
  `optimize-level 3` (checked at start, else exit 2). In a library the
  record predicates and accessors are inlined, as §8.1 says.
- Inputs the compiler cannot know: `k = (length (command-line))`;
  inputs are built at run time into vectors; the procedure under test is
  fetched with `(vector-ref cell 0)` every iteration. A test on a
  loop-invariant record is hoisted (0.34 ns per iteration in a probe),
  so the tested object changes every iteration.
- Loop shape: `(let loop ([i 0] [acc 0]) (if (fx= i N) acc (loop (fx+ i 1) (fx+ acc BODY))))`,
  N = 10⁸ for every row.
- Every loop returns `acc`, checked against a closed form (exit 1 on a
  mismatch). So `cp0` cannot drop the loop.
- Code placement moves a sub-ns loop by up to about 0.3 ns: in the T01
  review, two identical copies of the parent loop ran at 0.70 and
  0.95 ns. So each predicate and arity loop is written three times
  (Note [Loop copies] in `micro.ss`). cp0 inlines the copies into
  `main`, so they are consecutive, separate code objects (Chez does not
  merge identical code). The row is over all copies: `runs` is 15
  (3 copies × 5 rounds).
  The update loops are long enough (3–9 ns) to have one copy.
- One warm-up round (not counted), then 5 counted rounds. Inside a
  round every copy of every row of a group runs in turn, copy-major
  (empty-a, parent-a, sealed-a, empty-b, …), so drift is spread.
  `(collect)` before each timed run. Clock:
  `(current-time 'time-monotonic)`. The row gives the median, min and
  max.
- ns rows are elapsed / N; arity rows are seconds per 10⁸ calls.
- Loop overhead is not subtracted: the old numbers look like whole
  iterations, and §8.2 calls 3.6 → 7.2 "an upper bound". GC time is in
  the update rows; the `-gc` rows say how much (`sstats-difference` of
  `(statistics)` around the run).
- The input patterns are fixed (period 2, one target procedure), so the
  branch predictor always wins. A best case.

**What is resolvable here.** A difference under about 0.3 ns between
two predicate medians is noise in this sandbox, even with the copies.
For such sub-ns gaps the minimum is the telling number. The arity rows
are steadier: single loops (round 1) moved by about 0.02 s per 10⁸,
but with the copies the minimums are steady to about 0.003 s across
runs.

Per row (body, then the check on `acc`):

- `loop-empty`: `(if (eq? (vector-ref v (fxand i 1023)) x0) 1 0)`, `x0`
  = element 0. `acc` = ⌈N / 1024⌉.
- `thunk-parent` / `thunk-sealed`: `v` has 1024 records, a `thunk2` at
  even indices and a `just` at odd ones, so the rtd test sees both a hit
  and a miss. Body `(if (P (vector-ref v (fxand i 1023))) 1 0)`, P is
  `thunk?` or `thunk2?`. `acc` = ⌈N / 2⌉.
- `update-off` / `update-claim` / `update-on`: each iteration makes
  `(make-thunk1 code i)` (`code` from a vector, `(lambda (t fv) fv)`),
  stores it in a box vector, reads it back and does
  `(if (thunk? x) (force x) x)`. `force` is fetched from a vector, so it
  is an out-of-line call into the runtime (D77). `acc` = N(N−1)/2.
  - `off`: read `code`; `#f` → `s1`; else call `(code t s1)`, then
    `s1 := v`, `code := #f`. No claim, no update list.
  - `claim`: `#f` → `s1`; `procedure?` → `code := blackhole`, call,
    `s1 := v`, `code := #f`. No update list, no state test.
  - `on`: as `force-thunk` in `spikes/feasibility/ss/rt.sls`: claim
    (`code := blackhole`), read `fv1`, `s1 := upd-head`, `upd-head := t`,
    call; then read the state, pop `upd-head`, `s1 := v`, `code := #f`,
    and test the state with `eq?` against the blackhole.
- `arity-*`: `f = (lambda (x) (fx+ x k))`, fetched every iteration.
  `direct`: `(f i)`. `mask`: `(if (fxbit-set? (procedure-arity-mask f) 1) (f i) (slow f i))`.
  `code-mask`: the same with `(#%$code-arity-mask (#%$closure-code f))`.
  `record`: `w` fetched, `(if (fx= (fun-arity w) 1) ((fun-proc w) i) (slow w i))`.
  `slow` raises an error. `acc` = N(N−1)/2 + N·k.
- `compat.*`: the same bodies with `=` and `+` (generic), and
  predicates and accessors defined at top level. One copy each.

Sizes: all static things (record types, `code`, the symbol
`prelude__.`) exist first; then `(collect (collect-maximum-generation))`,
then `(compute-size OBJ 0)` on a freshly made object with fixnum fields
(which add 0). Generation 0 counts only the fresh object. Without the
collect `compute-size` also counts the record type: a thunk reads 880
bytes. On 10.3.0 a size other than the spec's exits 1 (the spec's sizes
were measured there, so the method is broken); on another version it is
a warning on stderr and the row is kept (a finding).

`expand/optimize` probe (one-off, not committed), the parent and sealed
loops in a `let` at `optimize-level 3`, on both versions: the output is
the same. `thunk?` becomes `(#3%record? x '#<record type chez-pin:thunk>)`,
`thunk2?` becomes `(#3%$sealed-record? x '#<record type chez-pin:thunk2>)`,
both inside the loop. In the top-level style `c-thunk?` stays a call of
the top-level variable, and `+` is `#3%+`. The review's probe
(`build/review-t01/eo2-*.out`) adds: `fun-arity` and `fun-proc` are
unchecked `$object-ref`s, the code-mask primitives are inlined, and
`procedure-arity-mask` stays a primitive call.

### Reconstruction of the old numbers

The 2026-11 scripts behind the old numbers are lost. We rebuilt the
loops from the spec's text. Sizes match exactly. With the library
style the times do not:

- parent and sealed checks: about 0.6–0.8 ns here, against 1.4 / 1.2.
  The gap between them is at the noise floor: the best copy of parent
  is about 0.1 ns over the best sealed copy on both versions (minimums
  0.63–0.65 against 0.52–0.53 ns over four runs), and the medians vary
  in sign. Not a measurable cost: the parent check stays "free in
  practice".
- `update-on`: about 8.5 ns, close to the old 7.2 but about 18% higher,
  while every other rebuilt row is faster than the old one. The old
  runs were on the same CPU model, so this is one more sign that the old
  script was different.
- arity: direct < record < code-mask < mask on both versions:
  about 0.09 / 0.11 / 0.12 / 0.19 s here (minimums over four runs
  0.091–0.093 / 0.106–0.107 / 0.120–0.121 / 0.191–0.192; the review's
  copy probe:
  0.068–0.073 / 0.078–0.095 / 0.104–0.106 / 0.170–0.204), against
  0.25 / 0.82 / 0.47 / 0.54 s in the same order. So the record wrapper
  is cheaper than both mask checks, about 15–35% over a direct call.
  The old order had it slowest. This bench measures **only the call
  path**: the wrapper also costs one more object (16+ bytes) per
  function value or PAP, its allocation, and unwrapping at Scheme
  interop. None of that is here, so this is not "the wrapper is free".

The spec's "off" (3.6 ns) has two readings:

1. no claim, no update list (`update-off`, about 3.1–3.6 ns here). Our
   first guess, because the number is close; weak evidence, since the
   other rebuilt rows do not match in absolute terms;
2. the claim and the writes, without the update list (`update-claim`,
   about 4.9–5.5 ns). §8.2 l. 3657 says the 3.6 → 7.2 cost is
   "maintaining the update list and checking the state at update", and
   `docs/feasibility-check.md` lists "update list, state test,
   blackholing" as separate costs. Both point to this reading.

The differences, which are what T07 would quote for "update list +
state test":

- reading 2: on − claim = 3.2 ns (10.3.0) and 3.6 ns (10.4.1). That
  matches the old on − off of 3.6 ns, one more point for reading 2;
- reading 1: on − off = 5.0–5.3 ns. It also includes the claim, the
  `procedure?` test and a write barrier, which the sentence does not
  put on the update list.

T07 must pick the reading that fits §8.2's sentence.

What the old scripts probably were (we are not sure): top-level code.
The `compat.*` rows test this, but they change two things at once:
predicates and accessors called out of line, **and** generic `=`/`+`
(with `fxand` kept). They reproduce the old absolute values of the
parent and sealed checks (about 1.4–1.7 ns), but not the old gap
(0.05–0.1 ns here, 0.2 old). The arity rows get the old order (direct <
code-mask < mask < record), at a quarter to a half of the old values.

The library style is what generated code looks like (§8.1: "inlined by
Chez"), so the `micro.*` rows are the ones that count. The §8.5 order
change holds on 10.3.0 too: it comes from the method, not the version.

### Sandbox numbers

2026-11-20, AMD Ryzen AI 9 HX 370 (24 threads), Linux
7.2.13-100.fc43, master 07649e2 plus this task, not pinned. Other jobs
were running (load average 4–6). Medians (min–max for the noisy rows).
Relative only (D117); the spec takes the human's reference run (T06b).

| Row | Spec (10.3) | 10.3.0 | 10.4.1 |
|---|---|---|---|
| `micro.loop-empty` | — | 0.441 ns (0.438–0.498) | 0.638 ns (0.474–0.641) |
| `micro.thunk-parent` | 1.4 ns | 0.685 ns (0.652–1.296) | 0.749 ns (0.651–0.855) |
| `micro.thunk-sealed` | 1.2 ns | 0.731 ns (0.527–0.979) | 0.576 ns (0.532–0.729) |
| `micro.update-off` | 3.6 ns | 3.595 ns | 3.157 ns |
| `micro.update-claim` | 3.6 ns | 5.446 ns | 4.877 ns |
| `micro.update-on` | 7.2 ns | 8.626 ns | 8.456 ns |
| `micro.update-off/claim/on-gc` | — | 0.059 / 0.062 / 0.064 ns | 0.040 / 0.049 / 0.059 ns |
| `micro.update-*-gc-count` | — | 381 | 381 |
| `micro.arity-direct` | 0.25 s | 0.095 s | 0.093 s |
| `micro.arity-mask` | 0.54 s | 0.195 s | 0.192 s |
| `micro.arity-code-mask` | 0.47 s | 0.122 s | 0.121 s |
| `micro.arity-record` | 0.82 s | 0.108 s | 0.107 s |
| `compat.thunk-parent` | 1.4 ns | 1.524 ns | 1.685 ns |
| `compat.thunk-sealed` | 1.2 ns | 1.443 ns | 1.578 ns |
| `compat.arity-direct` | 0.25 s | 0.116 s | 0.119 s |
| `compat.arity-mask` | 0.54 s | 0.210 s | 0.230 s |
| `compat.arity-code-mask` | 0.47 s | 0.127 s | 0.129 s |
| `compat.arity-record` | 0.82 s | 0.252 s | 0.253 s |
| `size.thunk-1fv/2fv/3fv` | 32 / 32 / 48 | 32 / 32 / 48 | 32 / 32 / 48 |
| `size.double/just/pair` | 16 / 16 / 16 | 16 / 16 / 16 | 16 / 16 / 16 |
| `size.tuple3` | 32 | 32 | 32 |
| `size.chr-term-cell` | 64 | 64 | 64 |

GC is under 1% of the update rows: the thunks die young, so the 381
minor collections per run are cheap.

The whole run: 29.8 s wall, 29.7 s user + sys, 47 MB max RSS on
10.3.0; 29.4 s, 29.4 s, 47 MB on 10.4.1.

In this run the sealed median came out above parent on 10.3.0 and below
it on 10.4.1; the minimums put parent about 0.1 ns over sealed on both.
The gap is at the noise floor on both versions, so the pin changes
nothing here.
